# Scheduling, contention and containers

## Collect contention evidence

Compare the delta of `/sync/mutex/wait/total:seconds` per completed operation at matched load. It includes runtime locks. If it rises, localize the waits with profiles. Verify collection was enabled during the incident. Empty or sparse profiles cannot exclude contention.

- runtime.SetBlockProfileRate(rate) targets one event per rate nanoseconds of aggregate blocking. One records every supported synchronization wait. Nonpositive values disable recording.
- runtime.SetMutexProfileFraction(n) samples roughly one in n contention events for positive n. Zero disables it. A negative argument reads the previous setting without changing it.
- Identify original settings, budget the overhead and restore them after temporary collection. SetBlockProfileRate does not return the prior rate. See [test profile flags](benchmarking.md).

Block attributes synchronization waits to blocked stacks, including channels, Mutex, WaitGroup and Cond. Investigate network I/O via traces and stacks. Mutex attributes contention to release stacks. Five goroutines waiting through one 100 ms hold can contribute 500 ms of delay. Avoid adding both profiles or treating delay as lock hold time.

Run `go tool pprof -top -sample_index=delay "$prof"` and repeat with `-sample_index=contentions` on each saved profile. Separate rising event counts from longer average waits. Trace a slow operation through the suspected critical section. Test a shorter section at the same concurrency and check both throughput and tail latency.

Long-lived block and mutex profiles accumulate. Internal net/http/pprof handlers `/debug/pprof/block?seconds=30` and `/debug/pprof/mutex?seconds=30` return differences over the next 30 seconds. A completed wait can include time before the window. Use traces for chronology and [historical snapshots](continuous-profiling.md) for past events.

Look for I/O under locks. `defer mu.Unlock()` runs at function exit even inside loops. Extract a short function for the critical section where appropriate. Preserve invariants and unlock on every exit.

- Compare sync.Mutex, sync.RWMutex and immutable snapshots for read-heavy paths. Include writer progress, publication and copy costs. Use sync/atomic only when the complete invariant remains valid.
- For growing goroutine counts compare stacks before, during and after load. Check cancellation, blocked sends and receives and channel close ownership. The `goroutineleak` profile is standard in Go 1.27 and experimental with `GOEXPERIMENT=goroutineleakprofile` in Go 1.26. In Go 1.27 collection triggers GC and `debug=2` includes other goroutines too. Use the binary profile. It can miss waits on globally reachable channels. Investigate network waits separately.
- Compare bounded worker pools with per-task goroutines. Limit admission before spawning. Measure queue age, backpressure, rejected work, memory and cancellation behavior.

## Locate lost time

- Runnable but waiting for CPU. For `/sched/latencies:seconds` subtract corresponding cumulative bucket counts within one process with identical boundaries. Copy the first Counts slice before reusing samples with metrics.Read, which can overwrite the histogram in place. Check interval quantiles against trace events, CPU saturation and throttling.
- Blocked. Match stacks, wakeups and [profile windows](continuous-profiling.md). Separate waiter count from hold time. Check [GC and allocation pressure](memory-and-gc.md).
- Queued. At equal arrival rates measure admission delay, service time, failures and cancellations. Identify where waiting moves after adding limits.

## Linux CPU constraints

1. Resolve the process cgroup via /proc/self/cgroup and mount information. Inspect ancestors and effective affinity. For v2 read cpu.max, cpuset.cpus.effective and cpu.stat. A numeric quota divided by period estimates average CPU capacity. max means no local quota. For v1 inspect cpu.cfs_quota_us and cpu.cfs_period_us.
2. Compare deltas of nr_periods, nr_throttled and throttled_usec for v2 or throttled_time in nanoseconds for v1. A throttled-period fraction is different from CPU time lost. Correlate with p99 and runnable work.
3. Check runtime.GOMAXPROCS(0), module language version, GODEBUG and overrides. Go 1.25+ supports container-aware defaults and updates subject to compatibility settings. GOMAXPROCS need not equal quota. Use emulation for correctness checks only.
4. Inspect memory.current, memory.max and memory.events for pressure and OOM. Include neighboring processes and parent limits.
5. Reproduce limits on a test system. Vary workers with fixed GOMAXPROCS first. Then vary GOMAXPROCS [one value per process](benchmarking.md#verify-parallelism). The -cpu flag does not reproduce quota pauses. Explicit positive GOMAXPROCS disables automatic updates. Test dynamic behavior in the service under its normal runtime policy.

## When adding workers hurts

Compare adjacent hot counters with separate placement and worker-local aggregation for false sharing. Test sharding or lock striping under uniform and skewed keys, a single hot key and cross-shard operations. Check ordering, atomicity and deadlock risks. For starvation inspect age by class and writer progress. Place a slow job ahead of short jobs to reproduce head-of-line blocking.

For blocking syscalls and cgo correlate OS threads, traces and stacks. GOMAXPROCS does not bound blocked threads. Native work may require separate profiling.

## After cancellation

Track producers, consumers, blocked sends, queued jobs, timers and in-flight calls through completion. A select with several ready cases need not prioritize cancellation. Check admission after cancellation, release of permits and goroutine recovery over repeated cycles.

## Environment

Compare GODEBUG, GOMAXPROCS, GOGC and GOMEMLIMIT in environment.json with effective process settings. locale stores initial LC_ALL and host.LC_ALL_set distinguishes empty from unset. Check host.LANG, LC_* categories, DefaultGODEBUG, runtime calls and quota changes. Launch settings cannot prove stability throughout a run.

## Sources

- [go.dev/doc/go1.25](https://go.dev/doc/go1.25)
- [Go 1.27 goroutine leaks](https://go.dev/doc/go1.27#runtime)
- [Go profile collection](https://go.dev/src/runtime/pprof/pprof.go)
- [runtime/metrics.Read](https://pkg.go.dev/runtime/metrics#Read)
- [docs.kernel.org/admin-guide/cgroup-v2.html](https://docs.kernel.org/admin-guide/cgroup-v2.html)
