# Runtime evidence — public sample

This branch adds a standalone Lune harness for the public Luau modules. It does not require, expose or validate the private Guardian implementation.

## Reproduce

Install Lune v0.10.4 and Python 3. From the repository root:

```sh
lune run scripts/runtime-evidence.luau
python3 scripts/render-evidence.py
```

The existing five spec files are executed through a minimal test DSL and an adapter that emulates Roblox's module-path resolution. Their source and the five implementation modules are loaded from disk, not reimplemented. Two additional integration cases exercise denied requests during a diagnostic exception and bounded sanitized rejection records. The runner requires 19 registered cases and zero failures.

CI records the exact checked-out commit, runner hardware/runtime, test log, JSON, CSV and HTML report. A real Chrome screenshot of the generated report is saved to the workflow artifact. This is a screenshot of observed test results, **not a Roblox Studio gameplay capture**. A failed run must not be represented as successful.

## Benchmark methodology

Three workloads: accepted request, denied request, and denied request with bounded diagnostics. Each has 10,000 warmup operations and 30 measured batches of 2,000 sequential calls. Percentiles describe batch-average microseconds per operation, not individual request latency. Assertions are included. Throughput is calculated using measured batch time. The custom Luau environment disables native codegen. No network, concurrency, production latency, flamegraph, memory measurement, or full-game performance is claimed. Shared CI hardware adds variability.

## Evidence status

The workflow and harness are implementation artifacts. Execution is verified only by a completed run and its actual logs/artifacts. The Studio evidence, video capture, individual-request latency, profiler output, and private framework runtime validation remain separate work.

No secrets, production detector thresholds, private operational policies, or player data are required.
