"""Check the same Linux suite process across repeated success and cancellation."""
import json
from pathlib import Path
import subprocess
import tempfile

from package_linux import build_binary


probe = """
import os, sys
with open('samples', 'a') as log:
    print(os.getpid(), len(os.listdir(f'/proc/{os.getppid()}/fd')), file=log)
print('ready', flush=True)
if sys.argv[1] == 'block':
    input()
"""

cli = build_binary()
with tempfile.TemporaryDirectory() as directory:
    root = Path(directory)
    for mode in ("pass", "block"):
        steps = [{"op": "expect", "text": "ready"}]
        if mode == "block":
            steps.append({"op": "expect", "text": "unreachable", "timeout_ms": 60})
        steps.append({"op": "exit", "code": 0})
        scenario = {"program": "python3", "args": ["-c", probe, mode], "steps": steps,
                    "step_timeout_ms": 3000}
        (root / f"{mode}.json").write_text(json.dumps(scenario), encoding="utf-8")

    cases = ["pass.json", "block.json"] * 24
    result = subprocess.run([cli, "suite", *cases], cwd=root, text=True,
                            capture_output=True, timeout=60)
    assert result.returncode == 1, (result.stdout, result.stderr)
    suite = json.loads(result.stdout)
    assert (suite["passed"], suite["failed"], suite["invalid"]) == (24, 24, 0)
    for case, path in zip(suite["cases"], cases, strict=True):
        report = case["report"]
        if path == "block.json":
            assert report["kind"] == "timeout" and report["step"] == 2, report
        else:
            assert report["ok"], report

    samples = (root / "samples").read_text().splitlines()
    assert len(samples) == len(cases)
    counts = []
    for row in samples:
        pid, count = map(int, row.split())
        assert not Path(f"/proc/{pid}").exists(), pid
        counts.append(count)
    # Compare equivalent points after the runtime has initialized its watchers.
    for series in (counts[4::2], counts[5::2]):
        assert max(series) - min(series) <= 1, counts
    print(f"48 direct children gone, parent FD samples {counts}")
