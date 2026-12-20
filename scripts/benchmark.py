"""Run the same deterministic matcher workloads in a release build."""
import argparse
import json
import os
import platform
import statistics
import subprocess
import time
from pathlib import Path


WORKLOADS = (
    "exact_incremental",
    "exact_rescan_reference",
    "regex_rescan_capture",
    "sgr_stream",
)


def run_command(arguments):
    result = subprocess.run(arguments, capture_output=True, encoding="utf-8", timeout=120)
    if result.returncode:
        raise RuntimeError(f"{arguments[0]} failed: {result.stderr}\n{result.stdout}")
    return result.stdout


def benchmark_command(target):
    output = run_command(["moon", "build", "--target", target, "--release", "--output-json", "cmd/bench"])
    for line in output.splitlines():
        record = json.loads(line)
        if record.get("$message_type") == "artifact" and record["package"].endswith("/cmd/bench"):
            artifact = record["path"]
            return ["node", artifact] if target == "js" else [artifact]
    raise RuntimeError("Moon did not report a benchmark executable")


def sample(command, name):
    start = time.perf_counter_ns()
    output = run_command([*command, name])
    elapsed = time.perf_counter_ns() - start
    result = json.loads(output)
    if result["name"] != name or result["iterations"] < 1 or result["input_bytes"] < 1:
        raise ValueError(f"Unexpected result for {name}")
    return result, elapsed


def cpu_model():
    path = Path("/proc/cpuinfo")
    if path.exists():
        for line in path.read_text().splitlines():
            if line.startswith("model name"):
                return line.split(":", 1)[1].strip()
    return platform.processor() or None


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--target", choices=("native", "js"), default="native")
    parser.add_argument("--output", type=Path)
    args = parser.parse_args()
    command = benchmark_command(args.target)
    workload_info = {}
    observations = {name: [] for name in WORKLOADS}
    for name in WORKLOADS:
        workload_info[name], _ = sample(command, name)
    for trial in range(5):
        # Rotate order to reduce the effect of any one workload always running first.
        for name in WORKLOADS[trial % len(WORKLOADS):] + WORKLOADS[:trial % len(WORKLOADS)]:
            observed, elapsed = sample(command, name)
            if observed != workload_info[name]:
                raise ValueError(f"Workload changed across samples: {name}")
            observations[name].append(elapsed)
    results = []
    for name in WORKLOADS:
        info = workload_info[name]
        median = statistics.median(observations[name])
        results.append({
            **info,
            "samples_ns": observations[name],
            "median_batch_ms": round(median / 1_000_000, 3),
            "median_ms_per_iteration": round(median / info["iterations"] / 1_000_000, 3),
        })
    report = {
        "schema_version": 1,
        "target": args.target,
        "profile": "release",
        "platform": platform.platform(),
        "cpu_model": cpu_model(),
        "logical_cpus": os.cpu_count(),
        "toolchain": run_command(["moon", "version", "--all"]).strip(),
        "commit": run_command(["git", "rev-parse", "HEAD"]).strip(),
        "includes_process_startup": True,
        "results": results,
    }
    output = json.dumps(report, ensure_ascii=False, indent=2) + "\n"
    if args.output:
        args.output.write_text(output, encoding="utf-8")
    print(output, end="")


if __name__ == "__main__":
    main()
