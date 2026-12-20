"""Validate real Linux PTY runs through the executable's public interface."""
import json
import os
import pathlib
import subprocess
import tempfile


def run(case, code, *flags):
    result = subprocess.run(
        ["moon", "run", "--target", "native", "cmd/main", "--", "run", str(case), *flags],
        capture_output=True, text=True, timeout=30,
    )
    if result.returncode != code:
        raise AssertionError((result.returncode, code, result.stdout, result.stderr))
    return json.loads(result.stdout)


assert run("examples/setup.json", 0) == {"ok": True, "steps": 5}
assert run("examples/retry.json", 0) == {"ok": True, "steps": 5}
assert run("examples/sqlite.json", 0) == {"ok": True, "steps": 6}
timeout = run("examples/timeout.json", 1)
assert timeout["kind"] == "timeout" and timeout["step"] == 2, timeout
assert timeout["expected"] == ["Never printed"], timeout
with tempfile.TemporaryDirectory() as directory:
    invalid = pathlib.Path(directory) / "invalid.json"
    invalid.write_text('{"program":"does-not-exist","args":[],"steps":[]}', encoding="utf-8")
    result = run(invalid, 2)
    assert result["kind"] == "configuration", result

with tempfile.TemporaryDirectory() as directory:
    root = pathlib.Path(directory)
    scenario_path = root / "case.json"
    pid_path = root / "child.pid"
    steps = [{"op": "expect", "text": "absent"}, {"op": "exit", "code": 0}]
    scenario = {
        "program": "/bin/sh",
        "args": [
            "-c", 'printf "%s" "$$" > "$1"; printf "private fixture"; IFS= read -r line',
            "fixture", str(pid_path),
        ],
        "steps": steps,
        "timeout_ms": 750,
        "step_timeout_ms": 5000,
    }
    scenario_path.write_text(json.dumps(scenario), encoding="utf-8")
    failure = run(scenario_path, 1, "--no-output-tail")
    assert failure["kind"] == "scenario_timeout", failure

    pid = int(pid_path.read_text(encoding="utf-8"))
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        pass
    else:
        raise AssertionError("The cancelled scenario left its child running")

    scenario["args"] = ["-c", "printf 'private fixture'"]
    scenario_path.write_text(json.dumps(scenario), encoding="utf-8")
    failure = run(scenario_path, 1)
    assert failure["kind"] == "eof" and failure["output_tail"] == "private fixture", failure
    failure = run(scenario_path, 1, "--no-output-tail")
    assert failure["kind"] == "eof" and failure["output_tail"] is None, failure

print("CLI scenarios, diagnostics, deadlines and PTY cleanup verified")
