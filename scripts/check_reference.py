"""Confirm representative MoonInteract scenario contracts against Pexpect."""
import json
from pathlib import Path
import re

import pexpect


def replay(path):
    scenario = json.loads(Path(path).read_text(encoding="utf-8"))
    captures = {}
    with pexpect.spawn(
        scenario["program"], scenario["args"], encoding="utf-8", timeout=3
    ) as child:
        for step in scenario["steps"]:
            operation = step["op"]
            if operation in ("expect", "expect_any"):
                choices = step["choices"] if operation == "expect_any" else [step]
                patterns = [
                    choice["regex"] if "regex" in choice else re.escape(choice["text"])
                    for choice in choices
                ]
                matched = choices[child.expect(patterns)]
                for name, group in matched.get("capture", {}).items():
                    captures[name] = child.match.group(group)
                if "reply" in matched:
                    child.sendline(matched["reply"])
            elif operation == "send":
                child.sendline(captures[step["from"]] if "from" in step else step["text"])
            elif operation == "exit":
                child.expect(pexpect.EOF)
                child.close()
                assert child.exitstatus == step["code"]
            else:
                raise AssertionError(f"Unsupported reference operation {operation}")
    print(f"Pexpect replay passed: {path}")


for example in ("examples/setup.json", "examples/capture.json"):
    replay(example)
