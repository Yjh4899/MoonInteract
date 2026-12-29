"""Run from the extracted release directory after the documented JUnit suite."""
import json
import re
from pathlib import Path
import subprocess
import tempfile
import xml.etree.ElementTree as ET


def trace(path, expected_code):
    result = subprocess.run(
        ["./mooninteract", "run", str(path), "--trace"],
        capture_output=True, text=True, timeout=15,
    )
    print(result.stdout, flush=True)
    assert result.returncode == expected_code, (result.returncode, result.stderr)
    return json.loads(result.stdout)


build = json.loads(Path("build-info.json").read_text(encoding="utf-8"))
print(build["toolchain"], flush=True)
compiler = re.search(r"moonc v(\d+)\.(\d+)\.(\d+)(?:-rc(\d+))?", build["toolchain"])
assert compiler and tuple(map(int, compiler.groups()[:3])) >= (1, 0, 0)
if compiler.groups()[:3] == ("1", "0", "0") and compiler[4]:
    assert int(compiler[4]) >= 3

suite = ET.parse("acceptance.xml").getroot()
assert len(suite.findall(".//testcase")) == 10
assert not suite.findall(".//failure") and not suite.findall(".//error")

setup = Path("examples/setup.json")
plain = subprocess.check_output(["./mooninteract", "run", str(setup)], timeout=15)
assert json.loads(plain) == {"ok": True, "steps": 5}
result = trace(setup, 0)
assert result["ok"] and result["trace"][2]["selected_choice"] == 2

# Reuse the published interaction steps with a wizard that writes a real file.
# Keep the file assertion independent of the wizard's success message.
with tempfile.TemporaryDirectory() as directory:
    root = Path(directory).resolve()
    scenario = json.loads(setup.read_text(encoding="utf-8"))
    scenario["cwd"] = str(root)
    scenario["args"] = ["-ec", r"""
printf 'Name? '
IFS= read -r name
printf 'Template (cli/web)? '
IFS= read -r template
printf 'name=%s\ntemplate=%s\n' "$name" "$template" > project.conf
printf 'Created %s using %s\n' "$name" "$template"
"""]
    case = root / "wizard.json"
    case.write_text(json.dumps(scenario), encoding="utf-8")
    assert trace(case, 0)["ok"]
    assert (root / "project.conf").read_bytes() == b"name=demo\ntemplate=cli\n"
    print("Verified generated project.conf and wizard exit status", flush=True)

failure = trace("examples/timeout.json", 1)
assert failure["kind"] == "timeout" and failure["step"] == 2
assert failure["expected"] == ["Never printed"]
assert failure["trace"][-1] == {"step": 2, "operation": "wait", "status": "failed"}

with tempfile.TemporaryDirectory() as directory:
    case = Path(directory) / "boundary.json"
    scenario = {
        "program": "/bin/sh", "args": ["-c", "printf ok"],
        "steps": [{"op": "expect_any", "choices": [{"text": "ok"}, {"regex": "^"}]},
                  {"op": "exit", "code": 0}],
    }
    case.write_text(json.dumps(scenario), encoding="utf-8")
    checked = subprocess.run(["./mooninteract", "check", case], capture_output=True, timeout=10)
    assert checked.returncode == 2 and json.loads(checked.stdout)["kind"] == "configuration"
    assert trace(case, 2)["kind"] == "configuration"
    scenario["strip_sgr"] = True
    scenario["args"][1] = r"printf '\033[3'"
    scenario["steps"][0] = {"op": "expect", "text": "\x1b[3", "scan_limit": 3}
    case.write_text(json.dumps(scenario), encoding="utf-8")
    assert trace(case, 0)["ok"]
