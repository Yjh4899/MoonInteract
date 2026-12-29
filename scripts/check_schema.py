"""Verify that example files and invalid structures agree with CLI preflight."""
import json
import pathlib
import subprocess
import tempfile

from jsonschema import Draft202012Validator


def cli_check(path, code):
    command = ["moon", "run", "--target", "native", "cmd/main", "--", "check", str(path), "--strict"]
    result = subprocess.run(command, capture_output=True, encoding="utf-8", timeout=30)
    if result.returncode != code:
        raise AssertionError((path, code, result.returncode, result.stdout, result.stderr))
    return json.loads(result.stdout)


schema = json.loads(pathlib.Path("schema/scenario.schema.json").read_text(encoding="utf-8"))
Draft202012Validator.check_schema(schema)
validator = Draft202012Validator(schema)
examples = sorted(pathlib.Path("examples").glob("*.json"))
for path in examples:
    validator.validate(json.loads(path.read_text(encoding="utf-8")))
    assert cli_check(path, 0)["ok"], path

base = {"program": "/bin/true", "args": [], "steps": [{"op": "exit", "code": 0}]}
invalid = [
    {**base, "$schema": False},
    {**base, "program": "app\x00"},
    {**base, "steps": []},
    {**base, "steps": [*base["steps"], *base["steps"]]},
    {**base, "steps": [{"op": "expect", "text": "x", "regex": "x"}, *base["steps"]]},
    {**base, "steps": [{"op": "expect", "text": "x", "scan_limit": 65537}, *base["steps"]]},
    {**base, "steps": [{"op": "expect", "text": "x", "capture": {"id": 1}}, *base["steps"]]},
    {**base, "steps": [{"op": "send", "from_env": "0BAD"}, *base["steps"]]},
    {**base, "steps": [{"op": "send", "text": "x", "from": "x"}, *base["steps"]]},
    {**base, "steps": [
        {"op": "expect_any", "choices": [{"text": "x", "timeout_ms": 50}]},
        *base["steps"],
    ]},
    {**base, "env": {"BAD=NAME": "value"}},
    {**base, "steps": [{"op": "send", "key": "ctrl_z"}, *base["steps"]]},
    {**base, "steps": [{"op": "send", "key": "enter", "text": "x"}, *base["steps"]]},
    {**base, "terminal": {"rows": 24}},
    {**base, "terminal": {"rows": 24, "cols": 65536}},
    {**base, "steps": [{"op": "resize", "rows": 0, "cols": 80}, *base["steps"]]},
    {**base, "strip_sgr": "yes"},
]

with tempfile.TemporaryDirectory() as temporary:
    candidate = pathlib.Path(temporary) / "candidate.json"
    for config in invalid:
        assert not validator.is_valid(config), config
        candidate.write_text(json.dumps(config), encoding="utf-8")
        assert cli_check(candidate, 2)["kind"] == "configuration"

    # Structural validation is deliberately independent of capture flow.
    missing_capture = {**base, "steps": [{"op": "send", "from": "id"}, *base["steps"]]}
    assert validator.is_valid(missing_capture)
    candidate.write_text(json.dumps(missing_capture), encoding="utf-8")
    assert "assigned" in cli_check(candidate, 2)["detail"]

print(f"Schema and CLI agree on {len(examples)} examples and {len(invalid)} invalid structures")
