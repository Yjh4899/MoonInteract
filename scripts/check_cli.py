"""Validate real Linux PTY runs through the executable's public interface."""
import json
import os
import pathlib
import subprocess
import sys
import tempfile
import xml.etree.ElementTree as ET


def invoke(arguments, code, *, env=None):
    result = subprocess.run(
        ["moon", "run", "--target", "native", "cmd/main", "--", *arguments],
        capture_output=True, text=True, timeout=30, env=env,
    )
    if result.returncode != code:
        raise AssertionError((result.returncode, code, result.stdout, result.stderr))
    return json.loads(result.stdout)


def run(case, code, *flags, command="run"):
    return invoke([command, str(case), *flags], code)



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
    failure = run(scenario_path, 1, "--no-output-tail", "--trace")
    assert failure["kind"] == "scenario_timeout", failure
    assert failure["trace"] == [{"step": 1, "operation": "wait", "status": "interrupted"}], failure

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
    for typo in (
        {**config, "step_timeout": 500},
        {**config, "steps": [{"op": "expect", "text": "x", "timeout": 5}, *config["steps"]]},
        {**config, "steps": [{"op": "expect_any", "choices": [{"text": "x", "replay": "y"}]}, *config["steps"]]},
    ):
        case.write_text(json.dumps(typo), encoding="utf-8")
        assert run(case, 0, command="check")["ok"]
        assert "unknown field" in run(case, 2, "--strict", command="check")["detail"]

    config["steps"].insert(0, {"op": "expect", "regex": "["})
    case.write_text(json.dumps(config), encoding="utf-8")
    invalid_regex = run(case, 2, command="check")
    assert invalid_regex["kind"] == "configuration", invalid_regex
    assert invalid_regex["detail"].startswith("Step 1:"), invalid_regex
    assert not marker.exists(), "invalid configurations must not start the child"
    for pattern in ("^", "a*", "(x|)", "ok?"):
        config["steps"][0] = {"op": "expect_any", "choices": [{"text": "ok"}, {"regex": pattern}]}
        case.write_text(json.dumps(config), encoding="utf-8-sig")
        if pattern == "ok?":
            assert run(case, 0, command="check")["ok"]
            continue
        for command in ("check", "run"):
            failure = run(case, 2, command=command)
            assert failure["kind"] == "configuration" and "Step 1" in failure["detail"], failure
        assert not marker.exists()

with tempfile.TemporaryDirectory() as directory:
    case = pathlib.Path(directory) / "boundary.json"
    config = {
        "program": "/bin/sh", "args": ["-c", r"printf '\033[3'"], "strip_sgr": True,
        "steps": [{"op": "expect", "text": "\x1b[3", "scan_limit": 3}, {"op": "exit", "code": 0}],
    }
    for limit in (3, 4):
        config["steps"][0]["scan_limit"] = limit
        case.write_text(json.dumps(config), encoding="utf-8")
        assert run(case, 0)["ok"]
    config["steps"][0]["scan_limit"] = 3
    for command in (r"printf '\033[31mok'", r"printf '\033[3'; IFS= read -r line"):
        config["args"][1] = command
        case.write_text(json.dumps(config), encoding="utf-8")
        assert run(case, 1)["kind"] == "limit"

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

passing_paths = ["examples/setup.json", "examples/retry.json", "examples/sqlite.json"]
batch = invoke(["suite", *passing_paths], 0)
assert batch["ok"] and (batch["passed"], batch["failed"], batch["invalid"]) == (3, 0, 0)
assert [case["path"] for case in batch["cases"]] == passing_paths

mixed_paths = ["examples/timeout.json", "examples/setup.json"]
batch = invoke(["suite", "--no-output-tail", *mixed_paths], 1)
assert not batch["ok"] and (batch["passed"], batch["failed"], batch["invalid"]) == (1, 1, 0)
assert [case["exit_code"] for case in batch["cases"]] == [1, 0]
assert batch["cases"][0]["report"]["kind"] == "timeout"
assert batch["cases"][0]["report"]["output_tail"] is None
assert batch["cases"][1]["report"] == {"ok": True, "steps": 5}

with tempfile.TemporaryDirectory() as directory:
    bad = pathlib.Path(directory) / "invalid scenario.json"
    bad.write_text("not valid JSON", encoding="utf-8")
    missing = pathlib.Path(directory) / "missing scenario.json"
    paths = [str(bad), "examples/timeout.json", str(missing), "examples/retry.json"]
    batch = invoke(["suite", *paths], 2)
    assert (batch["passed"], batch["failed"], batch["invalid"]) == (1, 1, 2)
    assert [case["path"] for case in batch["cases"]] == paths
    assert [case["exit_code"] for case in batch["cases"]] == [2, 1, 2, 0]
    assert batch["cases"][0]["report"]["kind"] == "configuration"
    assert batch["cases"][2]["report"]["kind"] == "configuration"

assert invoke(["suite"], 2)["kind"] == "usage"
assert invoke(["suite", "--no-output-tail"], 2)["kind"] == "usage"
assert invoke(["suite", *(["examples/setup.json"] * 65)], 2)["kind"] == "usage"

with tempfile.TemporaryDirectory() as directory:
    root = pathlib.Path(directory)
    testcase = root / '验证 & "special" <case>' / "failure.json"
    testcase.parent.mkdir()
    output = root / "mooninteract.xml"
    missing = root / "missing.json"
    scenario = {
        "program": sys.executable,
        "args": ["-c", "print('private-diagnostic <&>\\x1b')"],
        "steps": [{"op": "expect", "text": "absent"}, {"op": "exit", "code": 0}],
    }
    testcase.write_text(json.dumps(scenario), encoding="utf-8")
    paths = [str(testcase), str(missing), "examples/setup.json"]
    report = invoke(["suite", "--junit", str(output), "--", *paths], 2)
    assert [case["exit_code"] for case in report["cases"]] == [1, 2, 0]
    suite = ET.parse(output).getroot()
    assert suite.attrib == {"name": "MoonInteract", "tests": "3", "failures": "1", "errors": "1"}
    cases = suite.findall("testcase")
    assert [case.attrib["name"] for case in cases] == paths
    failed = cases[0].find("failure")
    assert failed.attrib["type"] == "eof"
    assert json.loads(failed.text) == report["cases"][0]["report"]
    assert cases[1].find("error").attrib["type"] == "configuration"
    assert len(cases[2]) == 0
    published = output.read_bytes()
    assert b"\x1b" not in published

    without_tail = root / "no-tail.xml"
    report = invoke(["suite", "--no-output-tail", "--junit", str(without_tail), str(testcase)], 1)
    assert "private-diagnostic" not in without_tail.read_text(encoding="utf-8")
    assert report["cases"][0]["report"]["output_tail"] is None

    repeated = invoke(["suite", "--junit", str(output), "examples/setup.json"], 2)
    assert repeated["passed"] == 1 and not repeated["ok"] and "report_error" in repeated
    assert output.read_bytes() == published
    assert invoke(["suite", "--junit"], 2)["kind"] == "usage"
    assert invoke(["suite", "--junit", "--no-output-tail", "examples/setup.json"], 2)["kind"] == "usage"

assert run("examples/workdir.json", 0) == {"ok": True, "steps": 2}

with tempfile.TemporaryDirectory() as directory:
    root = pathlib.Path(directory)
    fixture = root / "input files"
    fixture.mkdir()
    (fixture / "seed.txt").write_text("fixture", encoding="utf-8")
    config_path = root / "environment.json"
    child_program = """
import os
from pathlib import Path
seed = Path('seed.txt').read_text()
mode = os.environ['MOONINTERACT_MODE']
parent_only = os.environ.get('MOONINTERACT_PARENT_ONLY', 'absent')
Path('result.txt').write_text(f'{seed}:{mode}:{parent_only}')
print('written')
"""
    parent_env = {
        **os.environ,
        "MOONINTERACT_MODE": "original",
        "MOONINTERACT_PARENT_ONLY": "inherited",
    }
    config = {
        "program": sys.executable,
        "args": ["-c", child_program],
        "cwd": "input files",
        "env": {"MOONINTERACT_MODE": "custom"},
        "inherit_env": False,
        "steps": [{"op": "expect", "text": "written"}, {"op": "exit", "code": 0}],
    }
    config_path.write_text(json.dumps(config), encoding="utf-8")
    assert invoke(["run", str(config_path)], 0, env=parent_env)["ok"]
    result = fixture / "result.txt"
    assert result.read_text() == "fixture:custom:absent"

    config.pop("inherit_env")
    relative_path = os.path.relpath(config_path, pathlib.Path.cwd())
    config_path.write_text(json.dumps(config), encoding="utf-8")
    assert invoke(["run", relative_path], 0, env=parent_env)["ok"]
    assert result.read_text() == "fixture:custom:inherited"

    for field, value in (
        ("cwd", ""),
        ("cwd", "bad\x00path"),
        ("env", {"": "empty"}),
        ("env", {"BAD=KEY": "invalid"}),
        ("env", {"BOOL": True}),
        ("env", {"VALUE": "bad\x00value"}),
        ("inherit_env", "false"),
        ("args", ["bad\x00argument"]),
        ("program", "bad\x00program"),
    ):
        invalid = {**config, field: value}
        config_path.write_text(json.dumps(invalid), encoding="utf-8")
        assert run(config_path, 2, command="check")["kind"] == "configuration"

assert run("examples/capture.json", 0) == {"ok": True, "steps": 4}
assert run("examples/capture.json", 0, command="check") == {"ok": True, "steps": 4}

with tempfile.TemporaryDirectory() as directory:
    case = pathlib.Path(directory) / "capture.json"
    config = {
        "program": "/bin/sh",
        "args": ["-c", "printf 'Task ID: 23;'"],
        "steps": [
            {"op": "expect", "regex": "Task ID: ([0-9]+);", "capture": {"job": 2}},
            {"op": "send", "from": "job"},
            {"op": "exit", "code": 0},
        ],
    }
    case.write_text(json.dumps(config), encoding="utf-8")
    report = run(case, 1, "--no-output-tail")
    assert report["kind"] == "capture" and report["step"] == 1, report
    assert "job" in report["detail"] and "23" not in report["detail"], report

    invalid_steps = [
        [{"op": "send", "from": "job"}],
        [
            {"op": "expect_any", "choices": [
                {"regex": "Task ID: ([0-9]+);", "capture": {"job": 1}},
                {"text": "ready"},
            ]},
            {"op": "send", "from": "job"},
        ],
        [{"op": "expect", "text": "ready", "capture": {"job": 1}}],
        [{"op": "expect", "regex": "(ready)", "capture": {"job": 17}}],
        [{"op": "send", "text": "literal", "from": "job"}],
    ]
    for steps in invalid_steps:
        config["steps"] = [*steps, {"op": "exit", "code": 0}]
        case.write_text(json.dumps(config), encoding="utf-8")
        report = run(case, 2, command="check")
        assert report["kind"] == "configuration", report

styled = pathlib.Path("examples/styled.json")
assert run(styled, 0) == {"ok": True, "steps": 3}
with tempfile.TemporaryDirectory() as directory:
    case = pathlib.Path(directory) / "style.json"
    config = json.loads(styled.read_text(encoding="utf-8"))
    config["strip_sgr"] = "true"
    case.write_text(json.dumps(config), encoding="utf-8")
    assert run(case, 2, command="check")["kind"] == "configuration"

    config.pop("strip_sgr")
    config["step_timeout_ms"] = 300
    case.write_text(json.dumps(config), encoding="utf-8")
    report = run(case, 1)
    assert report["kind"] == "timeout" and report["step"] == 1, report
    assert "\x1b[32m" in report["output_tail"], report

example_environment = {**os.environ, "MOONINTERACT_TEST_INPUT": "demo-fixture"}
assert invoke(["run", "examples/private-input.json"], 0, env=example_environment)["ok"]

with tempfile.TemporaryDirectory() as directory:
    root = pathlib.Path(directory)
    scenario_path = root / "private.json"
    junit_path = root / "private.xml"
    sentinel = root / "launched"
    source_name = "MOONINTERACT_PRIVATE_FIXTURE"
    sample = "fixture-value-not-for-reports"
    no_value = {name: value for name, value in os.environ.items() if name != source_name}
    config = {
        "program": "/bin/sh",
        "args": [
            "-c",
            'printf launched > "$1"; test -z "$MOONINTERACT_PRIVATE_FIXTURE" || exit 9; '
            'printf "Input? "; IFS= read -r answer; printf "echo %s" "$answer"; exit 7',
            "fixture",
            str(sentinel),
        ],
        "steps": [
            {"op": "expect", "text": "Input? "},
            {"op": "send", "from_env": source_name},
            {"op": "exit", "code": 0},
        ],
    }
    scenario_path.write_text(json.dumps(config), encoding="utf-8")
    assert invoke(["check", str(scenario_path)], 0, env=no_value)["ok"]
    missing = invoke(["run", str(scenario_path)], 2, env=no_value)
    assert missing["kind"] == "configuration" and missing["detail"].startswith("Step 2:"), missing
    assert not sentinel.exists(), "missing input must fail before process startup"
    malformed = invoke(["run", str(scenario_path)], 2, env={**no_value, source_name: sample + "\n"})
    assert malformed["kind"] == "configuration" and sample not in json.dumps(malformed)
    assert not sentinel.exists(), "invalid input must fail before process startup"
    report = invoke(
        ["suite", "--trace", "--junit", str(junit_path), str(scenario_path)], 1,
        env={**no_value, source_name: sample},
    )
    assert sentinel.exists(), "valid input must run the scenario"
    failure = report["cases"][0]["report"]
    assert failure["kind"] == "exit" and failure["detail"] == "Expected 0, got 7", failure
    assert failure["output_tail"] is None and sample not in json.dumps(report), report
    assert sample not in junit_path.read_text(encoding="utf-8")
    assert [event["status"] for event in failure["trace"]] == ["passed", "passed", "failed"]
    assert json.loads(ET.parse(junit_path).find("testcase/failure").text)["trace"] == failure["trace"]

    conflict = {**config, "env": {source_name: "conflict"}}
    scenario_path.write_text(json.dumps(conflict), encoding="utf-8")
    assert invoke(["check", str(scenario_path)], 2, env=no_value)["kind"] == "configuration"

startup = pathlib.Path("examples/noisy-startup.json")
assert run(startup, 0) == {"ok": True, "steps": 3}
with tempfile.TemporaryDirectory() as directory:
    case = pathlib.Path(directory) / "wait-options.json"
    config = json.loads(startup.read_text(encoding="utf-8"))
    config["steps"][0].pop("scan_limit")
    case.write_text(json.dumps(config), encoding="utf-8")
    limited = run(case, 1)
    assert limited["kind"] == "limit" and limited["step"] == 1, limited
    assert limited["detail"] == "Prompt scan exceeded 4096 bytes", limited

    for options in (
        {"scan_limit": 65537},
        {"scan_limit": 0},
        {"timeout_ms": 0},
        {"timeout_ms": 1.5},
        {"choices": [{"text": "Ready?", "scan_limit": 4096}]},
    ):
        config["steps"][0] = {"op": "expect_any", "choices": [{"text": "Ready?"}], **options}
        case.write_text(json.dumps(config), encoding="utf-8")
        assert run(case, 2, command="check")["detail"].startswith("Step 1:")

    config = {
        "program": sys.executable,
        "args": [
            "-u", "-c",
            "import time\nprint('ready')\nfor _ in range(80):\n print('tick')\n time.sleep(0.04)",
        ],
        "step_timeout_ms": 1500,
        "timeout_ms": 5000,
        "steps": [
            {"op": "expect", "text": "ready"},
            {"op": "expect", "text": "never printed", "timeout_ms": 200},
            {"op": "exit", "code": 0},
        ],
    }
    case.write_text(json.dumps(config), encoding="utf-8")
    deadline = run(case, 1)
    assert deadline["kind"] == "timeout" and deadline["step"] == 2, deadline
    assert deadline["detail"] == "Prompt wait exceeded 200 ms", deadline
    assert "tick" in deadline["output_tail"], deadline

with tempfile.TemporaryDirectory() as directory:
    bounded = pathlib.Path(directory) / "bounded.json"
    config = b'{"program":"/bin/true","args":[],"steps":[{"op":"exit","code":0}]}'
    capacity = 1048576
    padded = config + b" " * (capacity - len(config))
    bounded.write_bytes(padded)
    assert run(bounded, 0, command="check")["ok"]
    bounded.write_bytes(padded + b" ")
    oversized = run(bounded, 2, command="check")
    assert oversized["detail"] == "Scenario files must be at most 1048576 bytes", oversized
    bounded.write_bytes(config + b"\xff")
    malformed = run(bounded, 2, command="check")
    assert malformed["detail"] == "Scenario files must be valid UTF-8", malformed

assert run("examples/eof.json", 0) == {"ok": True, "steps": 5}
with tempfile.TemporaryDirectory() as directory:
    case = pathlib.Path(directory) / "keys.json"
    keys = ["enter", "tab", "escape", "backspace", "ctrl_c", "ctrl_d"]
    raw_child = """
import os
import tty

tty.setraw(0)
print("ready", flush=True)
data = b""
while len(data) < 6:
    data += os.read(0, 6 - len(data))
print(data.hex(), flush=True)
"""
    config = {
        "program": sys.executable,
        "args": ["-c", raw_child],
        "steps": [
            {"op": "expect", "text": "ready"},
            *({"op": "send", "key": key} for key in keys),
            {"op": "expect", "text": "0d091b7f0304"},
            {"op": "exit", "code": 0},
        ],
    }
    case.write_text(json.dumps(config), encoding="utf-8")
    assert run(case, 0) == {"ok": True, "steps": 9}

    config["steps"][1] = {"op": "send", "key": "ctrl_d", "text": "ambiguous"}
    case.write_text(json.dumps(config), encoding="utf-8")
    assert run(case, 2, command="check")["detail"].startswith("Step 2:")

resize = pathlib.Path("examples/resize.json")
assert run(resize, 0) == {"ok": True, "steps": 4}
with tempfile.TemporaryDirectory() as directory:
    case = pathlib.Path(directory) / "resize.json"
    config = json.loads(resize.read_text(encoding="utf-8"))
    config["steps"][1]["rows"] = 0
    case.write_text(json.dumps(config), encoding="utf-8")
    invalid = run(case, 2, command="check")
    assert "Step 2" in invalid["detail"] and "rows" in invalid["detail"], invalid

trace = run("examples/setup.json", 0, "--trace")["trace"]
assert [item["operation"] for item in trace] == ["wait", "send", "wait", "wait", "exit"]
assert [item["status"] for item in trace] == ["passed"] * 5
assert trace[2] == {"step": 3, "operation": "wait", "status": "passed", "selected_choice": 2}

failed = run("examples/timeout.json", 1, "--trace", "--no-output-tail")
assert [item["status"] for item in failed["trace"]] == ["passed", "failed"]
assert "selected_choice" not in failed["trace"][1]
assert failed["step"] == 2 and failed["output_tail"] is None

with tempfile.TemporaryDirectory() as directory:
    not_found = pathlib.Path(directory) / "missing.json"
    suite = invoke(["suite", "--trace", "examples/timeout.json", str(not_found), "examples/resize.json"], 2)
    assert suite["cases"][0]["report"]["trace"][1]["status"] == "failed"
    assert suite["cases"][1]["report"]["trace"] == []
    assert suite["cases"][2]["report"]["trace"][1]["operation"] == "resize"

print("CLI scenarios, step traces, terminal resize, bounded config reads and PTY cleanup verified")
