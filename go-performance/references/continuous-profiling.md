# Continuous profiling in Go

## Investigate a regression

Use historical data for past or intermittent events. A one-off profile often suffices for reproducible problems. Use existing tools. No profiling backend is required.

1. Locate onset relative to deployments, configuration, workload, traffic shifts and dependency incidents. Check time zones, rollouts and restarts.
2. Choose matched windows and replicas. Compare route mix, payloads, concurrency, error rates, warmup, CPU quota and GC settings. Separate revisions in a mixed deployment.
3. Verify profile type, units, sampling frequency and coverage. Compare CPU per completion, allocations per operation and retained memory at similar GC phases. Inspect absolute totals and changes in distribution.
4. Trace expensive stacks to source for each revision. Check correlated traces, metrics and logs. A change in share can be caused by another branch getting cheaper.
5. Save identifiers, filters, windows, build identity and conditions in approved storage. If history is missing, describe the gap and plan a bounded reproduction.

## Interval semantics

Determine whether the backend returns interval profiles or cumulative snapshots. Avoid differencing a delta twice. For compatible cumulative block or mutex snapshots of one process use `go tool pprof -top -base start.pb.gz end.pb.gz`. Reject windows spanning resets.

Events are registered on completion. A wait beginning five seconds before the first snapshot and ending one second later can contribute all six seconds. Unfinished waits can be absent. Inspect stacks for ongoing stalls and execution traces for ordering. Avoid adding block and mutex delay as independent costs.

## When collection is requested

- Use the existing platform and budget. Grafana Pyroscope with pyroscope-go and Datadog Continuous Profiler are optional examples. Avoid installing a stack for routine analysis.
- Pilot one relevant profile type on a small replica group. Avoid conflicting CPU profilers. Compare CPU, p99, errors, memory and export cost against controls. Set stop and rollback criteria.
- Label service, environment, version and region. Exclude user identifiers, raw URLs and request parameters. Set access, retention, storage cost and deletion rules.
- Verify time and build lookup, symbolization and baseline comparisons before expansion. Keep representative CPU profiles for [PGO](pgo.md) only if suitable and permitted.

## Check denominators

Divide sampled CPU time by completions on the same instances and interval. Never use global traffic for a partial fleet. Match profile weights and units across sampling periods. Raw counts without known periods cannot establish CPU time. Check dropped data, missing replicas and selection bias. Account for background work.

For example, a branch uses 20 CPU seconds over 10,000 completions, then 12 seconds over 4,000. Its cost rises from 2 to 3 CPU ms per completion. Verify that comparable work reached it. Look for changes in calls per request, traffic mix and retries before attributing the increase to slower code.

Compare route classes separately and weight both windows by a common traffic mix when averaging costs. Use raw observations or compatible histograms for percentiles. Avoid attributing process averages to a single endpoint. Match Go version, PGO and resource limits. After mass cancellation report cost per success, unfinished work and recovery separately.

## Historical validation

Repeat a matched comparison on independent windows or with a [load experiment](load-testing.md). If both revisions ran together, compare equivalent replicas in the same time window and check for routing bias. Verify that the suspected cost moves with the revision across rollouts.
