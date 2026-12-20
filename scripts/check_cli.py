"""Validate real Linux PTY runs through the executable's public interface."""
import json
import os
import pathlib
import subprocess
import sys
import tempfile


def run(case, code, *flags, command="run"):
    result = subprocess.run(
        ["moon", "run", "--target", "native", "cmd/main", "--", command, str(case), *flags],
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

with tempfile.TemporaryDirectory() as directory:
    root = pathlib.Path(directory)
    case = root / "check.json"
    marker = root / "launched"
    config = {
        "program": "/bin/sh",
        "args": ["-c", 'printf launched > "$1"', "fixture", str(marker)],
        "steps": [{"op": "exit", "code": 0}],
    }
    case.write_text(json.dumps(config), encoding="utf-8")
    assert run(case, 0, command="check") == {"ok": True, "steps": 1}
    assert not marker.exists(), "check must not start the child"

    config["steps"].insert(0, {"op": "expect", "regex": "["})
    case.write_text(json.dumps(config), encoding="utf-8")
    invalid_regex = run(case, 2, command="check")
    assert invalid_regex["kind"] == "configuration", invalid_regex
    assert invalid_regex["detail"].startswith("Step 1:"), invalid_regex
    assert not marker.exists(), "invalid configurations must not start the child"

with tempfile.TemporaryDirectory() as directory:
    case = pathlib.Path(directory) / "finish.json"
    # More output than a PTY can buffer. The producer must be drained before
    # wait can return. No shell pipes or external utilities are needed.
    scenario = {
        "program": sys.executable,
        "args": [
            "-c", "import sys; print('ready'); print('x' * 262144); print('completed'); sys.exit(7)"
        ],
        "timeout_ms": 4000,
        "steps": [{"op": "expect", "text": "ready"}, {"op": "exit", "code": 7}],
    }
    case.write_text(json.dumps(scenario), encoding="utf-8")
    assert run(case, 0) == {"ok": True, "steps": 2}

    scenario["steps"][-1]["code"] = 0
    case.write_text(json.dumps(scenario), encoding="utf-8")
    mismatch = run(case, 1)
    assert mismatch["kind"] == "exit" and mismatch["step"] == 2, mismatch
    assert mismatch["detail"] == "Expected 0, got 7", mismatch
    assert len(mismatch["output_tail"]) == 512, mismatch
    assert mismatch["output_tail"].endswith("completed\r\n"), mismatch

    scenario["steps"][-1]["output_limit"] = 1024
    case.write_text(json.dumps(scenario), encoding="utf-8")
    overflow = run(case, 1)
    assert overflow["kind"] == "exit_output_limit" and overflow["step"] == 2, overflow
    assert len(overflow["output_tail"]) == 512, overflow
    assert run(case, 1, "--no-output-tail")["output_tail"] is None

    scenario["steps"][-1]["output_limit"] = -1
    case.write_text(json.dumps(scenario), encoding="utf-8")
    invalid = run(case, 2, command="check")
    assert invalid["detail"].startswith("Step 2:"), invalid

print("CLI scenarios, validation, diagnostics, deadlines, exit draining and PTY cleanup verified")
