---
name: go-performance
description: Diagnose Go (Golang) performance problems and verify optimizations. Use for project-wide audits, per-package and combined workloads, latency or throughput regressions, CPU hotspots, RSS growth, GC pressure, allocation budgets, zero-alloc checks, goroutine leaks, contention, slow database or network calls, pprof and execution trace analysis, continuous profiling, PGO, algorithm scaling, and benchmark or load-test comparisons locally and in CI.
---

# Go performance

Respond in the user's language. Resolve Markdown links relative to the file containing them and `scripts/` relative to the directory containing SKILL.md. Run project commands from the relevant Go module. With only chat attachments, analyze the supplied evidence, describe missing information and give reproduction commands. Distinguish proposed experiments from completed checks. If a reference or script is missing, use the available evidence and state what remains unverified.

## Establish the baseline

For reviews and profile interpretation, report findings without editing code. For optimization requests, verify justified changes with fresh measurements. For designs with a tight budget, prototype the critical decision at realistic scale. Stay within the authorized workload and environment. Check artifacts for sensitive information before sharing.

For a whole project, individual packages across modules or combined workloads, start with the [project audit](references/project-audit.md). Establish scope before focusing on a hotspot. For public libraries, test plausible usage patterns even when the repository has no callers. Keep the shared GOMODCACHE and GOCACHE unless the experiment requires isolation.

1. Define useful work, a target and a guardrail. For example, reduce p99 at a given request rate and error budget while bounding memory. If no threshold exists, report the baseline and measured difference. Keep the simpler solution when the goal is already met.
2. Locate the critical path using metrics, logs and distributed traces. Compare slow and typical requests. Record revision, local changes, Go version, architecture, CPU and memory limits, GOMAXPROCS, GC settings, input distribution, arrival rate, concurrency and cache state. Save measurements before editing.
3. Read only the relevant references below. Prefer Go CLI and existing telemetry. Collect local profiles separately from each other and from timing runs. Keep service telemetry running and account for its overhead.
4. Tie the symptom to a measured contribution. Explain the mechanism, predict both metrics and specify what would disprove the hypothesis. Without a reproduction or convincing historical data, refine the scenario. Qualify conclusions when noise approaches the expected gain.

## Choose a diagnostic path

- Unknown cause or high latency with idle CPUs → [pprof and execution traces](references/profiling.md). For intermittent incidents compare similar traffic windows using [continuous profiling](references/continuous-profiling.md). Configure collection only when requested. [GoLand](references/goland.md) is optional.
- Cost grows with input size → [algorithms](references/algorithms.md). High CPU → [hot paths](references/cpu-optimization.md). Expensive collection scans → [data layout](references/data-layout.md). A stable hot path or an existing default.pgo → [PGO](references/pgo.md).
- Rising RSS, allocations or GC work → [memory and GC](references/memory-and-gc.md). Copying or serialization → [strings and bytes](references/strings-and-bytes.md). Zero allocations, AllocsPerRun or MaxValue → [allocation guards](references/allocation-guards.md).
- Queues, goroutines, locks or CPU quotas → [concurrency and scheduling](references/concurrency-and-scheduler.md). Measure time waiting and calls per operation for [databases and networking](references/io-and-database.md). For repeated work evaluate [caching](references/caching.md).

## Verify a change

1. Define the [behavioral contract](references/correctness.md). [Validate the benchmark](references/benchmarking.md#validate-the-scenario) before collecting baseline data. For new benchmarks adapt a [worked example](references/benchmark-examples.md). Keep useful work identical across variants.
2. Follow the [comparison protocol](references/benchmarking.md) for builds, `scripts/compare-benchmarks.sh` or manual measurement. Change one factor. Test affected packages and callers. Exercise concurrent paths separately with `-race`. Compare several candidates against a shared baseline and confirm the finalist independently.
3. Check throughput at saturation and [application impact under load](references/load-testing.md) on an approved system. Limit microbenchmark claims to the tested operation. For automation or historical investigation use [CI checks and Git bisect](references/ci-regressions.md). Preserve unrelated edits. Discard experimental complexity without demonstrated benefit and respect agreed complexity limits.

## Report

For a quick diagnosis state the observation, its limits and the next decisive measurement. For a comparison include the relevant items below and identify missing checks.

1. Goal, unit of work, budget and acceptable side effects.
2. Revisions, builds, environment, workload, commands and artifacts.
3. Bottleneck, code location, measured contribution and uncertainty.
4. Hypothesis, prediction and falsification criterion.
5. Changed factor and maintenance cost.
6. Before and after values, units, sample counts, spread and differences for equal work.
7. Guardrails including memory, latency, failures, dependency load and cancellation.
8. Correctness, compatibility and concurrency tests.
9. Confidence limits, drift, measurement overhead and representativeness.
10. Keep, reject or defer the change with reasons. Identify what would resolve uncertainty.

## Sources

- [Nikita Kuchur, Go performance optimization, JetBrains, December 15, 2026](https://blog.jetbrains.com/go/2026/12/15/go-performance-optimization/)
- [go.dev/doc/diagnostics](https://go.dev/doc/diagnostics)
- [pkg.go.dev/runtime/pprof](https://pkg.go.dev/runtime/pprof)
- [pkg.go.dev/golang.org/x/perf/cmd/benchstat](https://pkg.go.dev/golang.org/x/perf/cmd/benchstat)
- [pkg.go.dev/net/http/pprof](https://pkg.go.dev/net/http/pprof)
- [pkg.go.dev/database/sql](https://pkg.go.dev/database/sql)
