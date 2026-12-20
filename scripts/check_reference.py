"""Confirm the setup scenario's interaction contract against Pexpect."""
import json
from pathlib import Path
import re

import pexpect


scenario = json.loads(Path("examples/setup.json").read_text(encoding="utf-8"))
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
            if "reply" in matched:
                child.sendline(matched["reply"])
        elif operation == "send":
            child.sendline(step["text"])
        elif operation == "exit":
            child.expect(pexpect.EOF)
            child.close()
            assert child.exitstatus == step["code"]
        else:
            raise AssertionError(f"Unsupported reference operation {operation}")

print("Pexpect replay of setup scenario passed")
