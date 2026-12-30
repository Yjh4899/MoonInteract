"""Regenerate the four public recordings on Linux with util-linux script and sqlite3."""
import json
from pathlib import Path
import shlex
import subprocess
import sys
import tempfile


def run(cli, path, expected):
    result = subprocess.run([cli, "run", path, "--trace"], capture_output=True, timeout=10)
    if result.returncode != expected:
        raise RuntimeError((path, result.stdout, result.stderr))
    return json.loads(result.stdout)


def capture(cli, path):
    scenario = json.loads(path.read_text(encoding="utf-8"))
    expected = int(path.name == "timeout.json")
    report = run(cli, path, expected)
    with tempfile.TemporaryDirectory() as directory:
        output = Path(directory) / "terminal"
        case = Path(directory) / "record.json"
        child = shlex.join([scenario["program"], *scenario["args"]])
        # Record only these public fixtures. Synthetic PTY echo is enabled for replies.
        wrapped = dict(scenario, program="/bin/sh", args=[
            "-c", 'script -qef -E always -c "$1" /dev/null | tee "$2"',
            "capture", child, str(output),
        ])
        case.write_text(json.dumps(wrapped), encoding="utf-8")
        if run(cli, case, expected)["trace"] != report["trace"]:
            raise RuntimeError(f"Recording changed the interaction path for {path}")
        transcript = output.read_bytes().decode("utf-8").replace("\r", "")
    return {"scenario": scenario, "report": report, "output": transcript}


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1]
    cli = Path(sys.argv[1]).resolve()
    records = {name: capture(cli, root / "examples" / f"{name}.json")
               for name in ("setup", "sqlite", "retry", "timeout")}
    data = json.dumps(records, indent=2, ensure_ascii=False)
    (root / "docs/records.js").write_text(f"const recordings = {data};\n", encoding="utf-8")
