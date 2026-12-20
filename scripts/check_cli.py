"""Validate real Linux PTY runs through the executable's public interface."""
import json
import pathlib
import subprocess
import tempfile


def run(case, code):
    result = subprocess.run(
        ["moon", "run", "--target", "native", "cmd/main", "--", "run", str(case)],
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

print("CLI success, timeout and invalid scenario verified")
