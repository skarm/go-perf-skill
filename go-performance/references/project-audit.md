# Project-wide Go performance audit

## Account for the requested scope

Carry the original request and later constraints through each iteration. Distinguish the baseline before the entire optimization series from the version before the latest fix. Record local changes, fixtures and tests for each baseline. Label the comparisons separately.

1. Identify first-party modules from go.work, go.mod, build configuration and CI. Check nested modules and independent repositories. Run `go list ./...` from each relevant module with the target environment and build tags. Record listing errors, third-party code, generated files and platform exclusions. Reconcile package changes across revisions.
2. Track each module, import path and platform. Record tests, directly measured scenarios, verified participation in end-to-end paths and gaps with reasons. Count a direct measurement only when a successful run contains its result row. Imports alone do not prove execution. Count packages, distinct cases and repetitions separately.
3. For uncovered paths, identify a meaningful operation. For diagnosis, use a temporary harness outside the working tree when needed. When asked to add benchmarks, retain reproducible checks in the project. For types or constants with no standalone operation, identify the consuming path or explain the gap. Avoid empty benchmarks added for coverage.
4. [Validate scenarios](benchmarking.md#validate-the-scenario) before scaling up. Reconcile expected and observed cases and repetitions on both versions. Investigate filters, skips, build tags, missing dependencies and timeouts. Continue other packages while a dependency is unavailable. Lead the report with remaining gaps even if one hotspot yielded a large improvement.

## Plan the next experiment

Keep a short record outside the project for multi-package work. For each path, note the caller, scenario, evidence, decision and gap. For example, “orders/import → decode, 256 rows, directly measured, no material change. Store exercised through a fake, database time unknown.” Revise this record as evidence changes. Report how many packages were in scope, measured directly, exercised only indirectly or left unmeasured.

Rank changes by likely impact on the chosen metric. For example, saving 200 ns on 5,000 serial calls can save about 1 ms per request. Saving 50% on a single 2 µs call saves 1 µs. Verify call counts and time on the same path. Avoid adding overlapping work. For concurrent branches, time the dependency chain that determines completion.

After each accepted change recheck the caller and compare the final result with the original baseline. Revisit earlier conclusions when a bottleneck moves or a shared helper changes. If improvements disappear at the caller, check request frequency, fixed overhead, shifting work and queueing before adding complexity.

## Separate workload modes

- **Isolated packages.** Build binaries first. Run packages sequentially on the same host, alternating variants per the [comparison protocol](benchmarking.md). Record start and finish times. Wait for builds, profiling and other series to finish. Retain logs of accidental overlaps, flag affected measurements and repeat them in isolation.
- **Concurrent suite.** Match scenario sets, work counts, launch order, resource limits and concurrency. Isolate mutable fixtures unless contention is intentional. Verify actual overlap from timestamps and successful completion of each component. To compare suite duration, fix operation counts per scenario and measure wall time externally. Account separately for process startup and fixture preparation. Attribute faster test data generation to the harness.
- **End-to-end workload.** Exercise a real entry point under [comparable load](load-testing.md). Verify responses, errors, throughput and p95/p99. If background work is required, also measure without it. For a library, exercise a representative sequence of public calls. Never sum unrelated ns/op results or average percentiles.

For a combined run, name the operation measured. When both concurrent execution and end-to-end requests are requested, report each independently. State the limits of any simulation.

## Check portability and regressions

- For disk I/O verify OS, architecture, filesystem and mount options at the actual data path, including container volumes. Keep environments separate. Check write, publication, sync, error handling and acknowledgment order against the durability contract. Measure sequential writes separately from concurrent throughput. Successful normal operation alone cannot establish crash durability.
- For libraries, absent callers provide no usage distribution. Vary input and output sizes independently, access counts (zero, once, repeated) and logging modes. Measure the method and full path separately. Check buffer ownership, result lifetime and [allocation budgets](allocation-guards.md). Report tradeoffs by scenario when weights are unknown. Avoid specializing for hypothetical business types.
- Investigate suspected slowdowns across large suites. Check builds and inputs, repeat isolated alternating runs and use A/A controls when needed. For identical binaries, inspect data, environment and run order. Separate confirmed regressions, effects that failed to reproduce and inconclusive cases. In review mode report confirmed issues. When asked to optimize, fix them within scope and recheck the final candidate in all requested modes.
