# Read Go profiles

## Latency and waiting

Compare a slow request with a typical one of the same class. Follow the dependency chain that determines completion, including queueing before the handler and response writes. With parallel calls, count overlapping time once. A busy background goroutine or a long wait in an idle listener may be unrelated to the request.

For rare spikes, GC pauses and scheduler delays collect a short execution trace across the event. Use an existing FlightRecorder on Go 1.25+ when available. For a live service use existing runtime/trace data or an authorized internal net/http/pprof endpoint such as `/debug/pprof/trace?seconds=5`. Save the binary response for go tool trace. Keep diagnostics private. Reproduce locally with [go test -trace](benchmarking.md).

Verify build identity, source revision, replacements, symbol availability, native libraries and architecture. Match each recording to its actual binary. Keep sensitive stacks, labels and paths within permitted storage.

## Choose a signal

- CPU samples running work. Increase useful work when sampling is sparse. Summed CPU time can exceed wall time.
- heap and allocs expose the same memory profile with different defaults. Select inuse_space or inuse_objects for retained allocations, alloc_space or alloc_objects for cumulative allocation work. The snapshot normally reflects the latest completed GC. Before the first GC all known allocations are reported. Recent or small allocations can be absent. Match short bursts with [runtime counters](memory-and-gc.md) and GC timing.
- goroutine captures current stacks. Compare idle, loaded and recovered states. For block and mutex inspect waiting and release stacks, counts and delay. Check [interval boundaries](continuous-profiling.md).
- Execution traces show scheduling, blocking, syscalls and GC over time. Connect cross-service waits to distributed traces. Keep [benchmark profiles](benchmarking.md) separate from control runs.

For a saved trace in a private work directory, pick the projection matching the suspected delay. Use `sched` for runnable time before dispatch, `sync` for synchronization, `net` for network blocking and `syscall` for blocking system calls.

```sh
kind=sync
go tool trace -pprof="$kind" trace.out > "$kind.pb.gz" &&
  go tool pprof -top "$kind.pb.gz"
```

Confirm the waiting stack and wakeup sequence in `go tool trace trace.out`. Check task or region annotations when available. Projections lose chronology and can miss waits still in progress at trace end. A `sched` stack can point at the goroutine that woke the delayed one. A network wait alone cannot identify the remote cause.

## From branch to source

Set bin and prof to the matching executable and profile paths. Replace Parse with a relevant symbol expression.

```sh
go tool pprof -top "$bin" "$prof"
go tool pprof -top -cum "$bin" "$prof"
go tool pprof -list='Parse' "$bin" "$prof"
go tool pprof -http=127.0.0.1:0 "$bin" "$prof"
```

- flat measures samples attributed to the location. cum includes descendants. Inspect application callers above runtime.mallocgc or other runtime frames. Avoid summing overlapping cumulative totals.
- Flame width represents sample weight. Horizontal position does not encode time. Check sample units, dropped nodes and thresholds. Compare list and weblist with actual source, inline frames and assembly.
- focus retains matching stacks and ignore removes matching stacks. hide removes matching frames from the view. Inspect unfiltered totals before narrowing the view.
- For pprof labels use `go tool pprof -tags "$prof"` and -tagfocus. Go runtime/pprof labels apply to CPU and goroutine profiles. Avoid assuming heap attribution by label. Exclude secrets, raw URLs and high-cardinality values.
- For cumulative snapshots from one process use `go tool pprof -top -base start.pb.gz end.pb.gz`. Explicitly [select the memory metric](memory-and-gc.md#compare-heap-snapshots) for heap data. For comparable independent profiles use `go tool pprof -top -diff_base before.pb.gz after.pb.gz`. Positive weight indicates growth. Match operation counts or normalize per operation explicitly. -normalize rescales totals and can conceal absolute growth. Inspect original values, sampling and symbol drift.

## Measurement overhead

Compare profiled and unprofiled runs at equal load for CPU, throughput, p99 and errors. Check whether sampling, trace buffers, symbolization or export changed the bottleneck. Use bounded windows and report uncertainty.

## Sources

- [github.com/google/pprof/blob/main/doc/README.md](https://github.com/google/pprof/blob/main/doc/README.md)
- [pkg.go.dev/runtime/pprof](https://pkg.go.dev/runtime/pprof)
- [pkg.go.dev/cmd/trace](https://pkg.go.dev/cmd/trace)
