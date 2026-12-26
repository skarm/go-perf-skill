---
name: go-performance
description: Measure, diagnose and optimize Go (Golang) performance. Use for project-wide or per-package performance reviews, CPU hotspots, high p99, throughput regressions, RSS or GC pressure, zero allocations, goroutine leaks, contention, slow database or network calls, algorithm scaling, PGO, pprof and execution traces, benchmark design, benchstat comparisons, load tests and CI regression decisions.
---

# Go performance

Answer in the user's language. Resolve links from the document containing them and scripts from this skill directory. Run project commands from the relevant Go module. Read only the references needed for the task.

## Match the request

- **Review or explain.** Keep project files unchanged. Verify findings with available evidence and safe local experiments. For a profile, PR or pasted results, first answer what the evidence establishes. Point to the smallest check that could change the decision.
- **Optimize or fix.** Capture the baseline, implement the most promising change, test it and measure again. Preserve unrelated edits. If asked to design for a budget, prototype the critical choice at realistic scale.
- **Audit a project.** Start with the [project audit](references/project-audit.md). Track packages independently across modules. Separate direct measurements, concurrent execution and end-to-end coverage. Continue where possible if one package is blocked.
- **Compare or gate.** Inspect the [benchmark contract](references/benchmarking.md#validate-the-scenario) before interpreting deltas. For CI, verify [policy and artifacts](references/ci-regressions.md). A successful process exit by itself establishes no performance verdict.

Stay within the authorized environment and load. Prefer existing telemetry and Go tools. Keep sensitive data out of shared artifacts. Without a terminal, required service or matching build, analyze the available material, label hypotheses and give precise reproduction steps. Never present proposed checks as completed.

## Find the limiting cost

1. Define one useful operation, the primary metric, the smallest worthwhile effect if known, and what must stay within bounds. Include errors, completeness and resource limits. If no threshold exists, report measured effects without inventing a budget.
2. Trace the entry point through callers, dependencies and result consumption. Compare typical and slow inputs. Record revision and local changes, Go version, build settings, CPU and memory limits, runtime settings, input distribution, concurrency, arrival model and cache state.
3. Rank opportunities by contribution to the goal. Estimate CPU cost per operation from CPU time per call × calls per operation. For latency inspect the critical path and queueing. Never convert CPU sample share or parallel ns/op into request p99. Distinguish an observed symptom from an inferred cause.
4. Predict what should change if the hypothesis is right and what would disprove it. Collect one diagnostic at a time, separately from timing runs. Keep existing service telemetry consistent.

## Choose the next measurement

- **High latency or unknown cause.** Follow [profiles and traces](references/profiling.md). For past incidents compare matched windows in [continuous profiling](references/continuous-profiling.md). Use [GoLand](references/goland.md) if available.
- **High CPU.** Count repeated work and check [scaling](references/algorithms.md) before tuning [hot loops](references/cpu-optimization.md) or [data layout](references/data-layout.md). For stable hot paths, compiler upgrades or default.pgo see [PGO and toolchains](references/pgo.md).
- **Memory growth.** Separate allocation rate, live heap and RSS with [memory and GC](references/memory-and-gc.md). Check [copying and ownership](references/strings-and-bytes.md). For zero allocations, AllocsPerRun or MaxValue use [allocation guards](references/allocation-guards.md).
- **Waiting or saturation.** Distinguish [runnable, blocked and queued work](references/concurrency-and-scheduler.md). Split [pool waits, queries and network calls](references/io-and-database.md). For duplicate calls evaluate [caching and freshness](references/caching.md).

## Test the change and decide

1. Establish [behavior and ownership](references/correctness.md). If a benchmark is missing, adapt a [runnable example](references/benchmark-examples.md) and run it against both versions. Check output and side effects before timing. For fixed work, verify a measured count such as rows/op with `--same-work` when available.
2. Follow the [comparison protocol](references/benchmarking.md) using [the runner](scripts/compare-benchmarks.sh) or the manual procedure. Change one factor. Keep the harness and inputs fixed. For scaling, [verify parallelism](references/benchmarking.md#verify-parallelism) with one CPU setting per process. Test affected packages and callers. Exercise concurrency separately with `-race` where supported.
3. Check typical and adverse cases. For service goals verify [end-to-end impact](references/load-testing.md) at matched offered load. Limit claims from isolated benchmarks to the tested operation. Confirm the finalist independently after exploring multiple candidates.
4. Keep a change when behavior holds, the gain matters and guardrails hold. Reject a broken contract or unsupported complexity. Undo only your own rejected experiments. If results conflict, investigate noise, order and workload before deciding. If the goal remains unmet, remeasure the limiting path and try the next supported hypothesis. Stop when the goal is met or no justified experiment remains within scope.

## Report the decision first

Lead with the result, its scope and the most important limitation. For a quick diagnosis, give the observation, likely mechanism and decisive next check. For a full comparison cover the following.

- **Evidence.** Code location, useful work, before → after with units, absolute and relative change where meaningful, sample count per side, spread and uncertainty.
- **Trade-offs.** Correctness, tests, memory, errors, dependency cost and any regressions. Separate local effects from verified application impact.
- **Reproduction.** Revisions, relevant settings, commands, artifacts, outstanding gaps and what would resolve them.

Use [Go diagnostics](https://go.dev/doc/diagnostics), [testing](https://pkg.go.dev/testing) and [benchstat](https://pkg.go.dev/golang.org/x/perf/cmd/benchstat) for tool semantics. For background see [Go performance optimization by Nikita Kuchur](https://blog.jetbrains.com/go/2026/12/15/go-performance-optimization/).
