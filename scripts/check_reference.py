"""Confirm representative MoonInteract scenario contracts against Pexpect."""
import json
from pathlib import Path
import re
import subprocess
import tempfile

import pexpect
from package_linux import build_binary


def replay(cli, path):
    scenario = json.loads(Path(path).read_text(encoding="utf-8"))
    captures = {}
    choices_taken = []
    outcome = "passed"
    with pexpect.spawn(
        scenario["program"], scenario["args"], encoding="utf-8", timeout=3
    ) as child:
        for index, step in enumerate(scenario["steps"], 1):
            operation = step["op"]
            if operation in ("expect", "expect_any"):
                choices = step["choices"] if operation == "expect_any" else [step]
                patterns = [
                    choice["regex"] if "regex" in choice else re.escape(choice["text"])
                    for choice in choices
                ]
                try:
                    selected = child.expect(patterns)
                except pexpect.EOF:
                    outcome = "eof"
                    break
                except pexpect.TIMEOUT:
                    outcome = "timeout"
                    break
                choices_taken.append(selected + 1)
                matched = choices[selected]
                for name, group in matched.get("capture", {}).items():
                    captures[name] = child.match.group(group)
                if "reply" in matched:
                    child.sendline(matched["reply"])
            elif operation == "send":
                child.sendline(captures[step["from"]] if "from" in step else step["text"])
            elif operation == "exit":
                child.expect(pexpect.EOF)
                child.close()
                if child.exitstatus != step["code"]:
                    outcome = "exit"
            else:
                raise AssertionError(f"Unsupported reference operation {operation}")
    result = subprocess.run([cli, "run", path, "--trace"], text=True,
                            capture_output=True, timeout=15)
    report = json.loads(result.stdout)
    assert result.returncode == (0 if outcome == "passed" else 1), report
    assert report.get("kind", "passed") == outcome, report
    assert report["ok"] == (outcome == "passed"), report
    assert [s["selected_choice"] for s in report["trace"] if "selected_choice" in s] == choices_taken
    assert len(report["trace"]) == index, report
    if outcome != "passed":
        assert report["step"] == index, report
    print(f"{path}: both reached step {index}, choices={choices_taken}, outcome={outcome}")


cli = build_binary()
for example in ("setup", "capture", "retry", "timeout"):
    replay(cli, Path("examples") / f"{example}.json")

with tempfile.TemporaryDirectory() as directory:
    for name, prompt, code in (("early-eof", "missing", 7), ("wrong-exit", "done", 0)):
        path = Path(directory) / f"{name}.json"
        path.write_text(json.dumps({
            "program": "/bin/sh", "args": ["-c", "printf done; exit 7"],
            "steps": [{"op": "expect", "text": prompt}, {"op": "exit", "code": code}],
        }), encoding="utf-8")
        replay(cli, path)
