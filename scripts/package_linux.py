"""Build and verify a standalone Linux acceptance archive."""
import argparse
import json
import os
import platform
import re
import shutil
import subprocess
import tarfile
import tempfile
from pathlib import Path


ROOT = Path(__file__).resolve().parents[1]
BUNDLE = "mooninteract-linux-x86_64"


def run(arguments, *, cwd=ROOT, env=None, expected=0):
    result = subprocess.run(
        arguments, cwd=cwd, env=env, capture_output=True, encoding="utf-8", timeout=180,
    )
    if result.returncode != expected:
        raise RuntimeError(f"{arguments!r}: expected {expected}, got {result.returncode}\n"
                           f"{result.stdout}\n{result.stderr}")
    return result.stdout


def build_binary():
    output = run(["moon", "build", "--release", "--target", "native", "--output-json", "cmd/main"])
    for line in output.splitlines():
        record = json.loads(line)
        if record.get("$message_type") == "artifact" and record["package"].endswith("/cmd/main"):
            return Path(record["path"])
    raise RuntimeError("Moon did not report the native CLI executable")


def copy_licenses(bundle, moon_home):
    licenses = bundle / "licenses"
    licenses.mkdir()
    sources = {
        "moonbit-core-LICENSE": moon_home / "lib/core/LICENSE",
        "moonbit-core-NOTICE": moon_home / "lib/core/NOTICE",
        "moonbit-async-LICENSE": ROOT / ".mooncakes/moonbitlang/async/LICENSE",
        "moonbit-pty-LICENSE": ROOT / ".mooncakes/moonbit-community/pty/LICENSE",
    }
    for name, path in sources.items():
        shutil.copyfile(path, licenses / name)
    for prefix, directory in (
        ("moonbit-async", ROOT / ".mooncakes/moonbitlang/async"),
        ("moonbit-pty", ROOT / ".mooncakes/moonbit-community/pty"),
    ):
        notice = directory / "NOTICE"
        if notice.is_file():
            shutil.copyfile(notice, licenses / f"{prefix}-NOTICE")


def verify(archive, destination):
    with tarfile.open(archive, "r:gz") as package:
        package.extractall(destination, filter="data")
    bundle = destination / BUNDLE
    cli = str(bundle / "mooninteract")
    # Launch from outside the extracted package to exercise scenario-relative paths.
    setup = str(bundle / "examples/setup.json")
    empty_env = {"PATH": "", "MOONINTERACT_TEST_INPUT": "demo-fixture"}
    assert json.loads(run([cli, "check", setup], cwd=destination, env=empty_env))["ok"]
    setup_result = json.loads(run([cli, "run", setup, "--trace"], cwd=destination, env=empty_env))
    assert setup_result["ok"] and setup_result["trace"][2]["selected_choice"] == 2

    tools_dir = destination / "example-tools"
    tools_dir.mkdir()
    for utility in ("python3", "sqlite3", "sleep"):
        target = shutil.which(utility)
        if target is None:
            raise RuntimeError(f"Packaged example verification requires {utility}")
        (tools_dir / utility).symlink_to(target)
    env = {**empty_env, "PATH": str(tools_dir)}
    examples = sorted((bundle / "examples").glob("*.json"))
    passing = [str(path) for path in examples if path.name != "timeout.json"]
    report = json.loads(run([cli, "suite", *passing], cwd=destination, env=env))
    assert report["ok"] and report["passed"] == len(passing), report
    timeout_path = str(bundle / "examples/timeout.json")
    report = json.loads(run([cli, "run", timeout_path], cwd=destination, env=env, expected=1))
    assert report["kind"] == "timeout" and report["step"] == 2, report
    print(f"Packaged CLI verified {len(passing)} passing scenarios and the expected timeout")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--output", type=Path, default=ROOT / f"{BUNDLE}.tar.gz")
    parser.add_argument("--moon-home", type=Path,
                        default=Path(os.environ.get("MOON_HOME", Path.home() / ".moon")))
    args = parser.parse_args()
    if platform.system() != "Linux" or platform.machine() != "x86_64":
        parser.error("the acceptance archive is built on x86-64 Linux")
    binary = build_binary()
    output = args.output.resolve()
    if output.exists():
        parser.error(f"output already exists: {output}")
    with tempfile.TemporaryDirectory() as temporary:
        temporary = Path(temporary)
        bundle = temporary / BUNDLE
        bundle.mkdir()
        shutil.copy2(binary, bundle / "mooninteract")
        shutil.copy2(ROOT / "LICENSE", bundle / "LICENSE")
        shutil.copy2(ROOT / "docs/bundle.md", bundle / "README.md")
        shutil.copytree(ROOT / "schema", bundle / "schema")
        shutil.copytree(ROOT / "examples", bundle / "examples")
        copy_licenses(bundle, args.moon_home)
        symbols = run(["objdump", "-T", str(binary)])
        versions = re.findall(r"\bGLIBC_(\d+(?:\.\d+)+)\b", symbols)
        highest_symbol = max(versions, key=lambda value: tuple(map(int, value.split("."))), default=None)
        manifest = {
            "commit": run(["git", "rev-parse", "HEAD"]).strip(),
            "target": "linux-x86_64",
            "toolchain": run(["moon", "version", "--all"]).strip(),
            "build_platform": platform.platform(),
            "highest_glibc_symbol_version": highest_symbol,
            "source": "https://github.com/Yjh4899/MoonInteract",
        }
        (bundle / "build-info.json").write_text(json.dumps(manifest, indent=2) + "\n", encoding="utf-8")
        candidate = temporary / f"{BUNDLE}.tar.gz"
        with tarfile.open(candidate, "w:gz") as package:
            package.add(bundle, arcname=BUNDLE)
        verify(candidate, temporary / "unpacked")
        shutil.copyfile(candidate, output)
    print(output)


if __name__ == "__main__":
    main()
