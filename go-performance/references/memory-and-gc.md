# Memory and garbage collection

## Allocation pressure and retention

Reduce allocations when they affect the goal. Reserve zero-allocation contracts for justified paths. Compare equal traffic windows and recovery, or equivalent batch phases and sizes. Record Go version, actual GC settings, process and container limits and completed work.

- Investigate loop temporaries, string and byte conversions, interface boxing and slice growth. Set pkg to one package and out to a temporary directory. Run `go build -gcflags='-m -m' -o "$out/escape" "$pkg"` or `go test -c -gcflags='-m -m' -o "$out/escape.test" "$pkg"` for benchmark code. Match build flags, tags and PGO. Inspect closure captures, returned local pointers, long-lived references and interface calls in their inlining context. Verify actual allocations.
- For known n compare `make([]T, 0, n)` for append with `make([]T, n)` for indexing. The latter already has length n. When reusing buffers check aliases and oversized backing storage. Compare B/op and allocs/op alongside live memory and latency.

## Distinguish four conditions

1. **Short-lived allocations.** Divide changes in `/gc/heap/allocs:bytes` by elapsed time and operations separately. Compare alloc_space and alloc_objects with CPU and GC frequency. With stable live heap investigate temporary values and copying.
2. **Growing live heap.** Compare `/gc/heap/live:bytes`, inuse_space and inuse_objects across completed cycles. Check for a plateau after warmup and load removal. Locate owners such as caches, queues, goroutines and subslices. Profiles show allocation sites. Avoid forcing GC on a live service for routine measurement.
3. **GC CPU or tail latency.** Compare the rate of `/gc/cycles/total:gc-cycles`, `/gc/heap/goal:bytes`, `/gc/scan/heap:bytes` and changes in `/cpu/classes/gc/mark/assist:cpu-seconds`. Assists charge GC work to allocating goroutines. Inspect execution traces for assists, pauses and scheduling. Compare scannable data and pointer density at equal heap sizes.
4. **RSS growth with stable live heap.** Check stacks, free pages, runtime memory and OS accounting. Go's memory-limit accounting approximates `/memory/classes/total:bytes` minus `/memory/classes/heap/released:bytes`. RSS has different coverage. Check cgo, separate mmap regions, other processes and file cache within the cgroup. One snapshot cannot establish a leak.

Discover available names and types with runtime/metrics.All. Compare cumulative counters by deltas within one process lifetime and gauges by level. Divide the delta of `/cpu/classes/gc/total:cpu-seconds` by a positive delta of `/cpu/classes/total:cpu-seconds` to estimate GC share of runtime capacity. The denominator includes idle capacity. Report actual process CPU separately.

## Compare heap snapshots

Use two binary heap profiles from the same process, with identical sampling settings and completed GC cycles between captures. Check the original profiles before subtraction. An endpoint or backend that already reports interval deltas needs no further subtraction.

```sh
go tool pprof -top -sample_index=alloc_space -base start.pb.gz end.pb.gz
go tool pprof -top -sample_index=inuse_space -base start.pb.gz end.pb.gz
```

The first estimates bytes allocated during the interval. The second estimates the signed change in live bytes by allocation site. Read signed values directly. A large positive allocation delta can coexist with a shrinking live set. Cross-check runtime counters and GC timing.

To test retention, repeat the same burst with a fixed set of keys. Compare live bytes after queues drain and GC completes each time. If the floor keeps rising, track entry counts and object lifetimes. In a controlled run bound or release the suspected owner's references and check whether growth stops without losing work.

## Isolate tuning experiments

- GOGC controls target growth with roots included. Raising it usually trades memory for fewer collections. Lowering it can increase collector CPU. Check effective `/gc/gogc:percent` and `/gc/gomemlimit:bytes`.
- GOMEMLIMIT is a soft runtime memory limit. Reserve observed headroom for peaks and external allocations. Near the live set, GC may run nearly continuously and exceed the limit. OOM is still possible.
- Change one parameter under fixed load. Compare steady state, bursts and recovery for throughput, p99 latency, GC CPU, live heap, RSS and failures. Predefine rollback conditions and avoid speculative production settings.

## Retention and reuse

- A small slice can retain an entire array. Limiting capacity cannot release it. Copy the needed bytes or use strings.Clone for long-lived substrings when savings justify copying.
- After manual deletion from a pointer slice, clear obsolete tail entries before shortening if you own the storage. Standard slices.Delete clears its obsolete tail since Go 1.22. Use the returned slice. Account for shared references and write costs. Pointer-free elements need no clearing for GC reachability.
- A smaller unsafe.Sizeof does not ensure less scanning. Measure pointer-bearing data, live object count, locality, indirection and GC CPU after equal warmup.
- Use sync.Pool for disposable temporaries. Any item can disappear. Reject oversized buffers, clear references and sensitive state as appropriate and reset before reuse. Reset may retain capacity. After Put stop accessing all aliases. Compare cold, warm and concurrent operation through multiple collections.

## Confirm the result

Check the same inputs and build, including retained memory after load, CPU, throughput and latency. Moving allocations into longer-lived storage can increase peak memory. For critical paths combine testing.AllocsPerRun and CI MaxValue with [allocation guards](allocation-guards.md).

## Counting and fragmentation

The tiny allocator packs small pointer-free objects into blocks. Check `/gc/heap/tiny/allocs:objects` and `/gc/heap/allocs:objects` for the target runtime. Packed object counts and block counts differ. Avoid converting the former into bytes by multiplying by block size.

Compare runtime.MemStats at similar GC phases during load and recovery. HeapAlloc includes uncollected garbage. HeapInuse − HeapAlloc bounds space in active spans unused by objects. Some is reusable by the same size class. HeapIdle − HeapReleased estimates idle span memory still reserved after peaks. Compare it with RSS, live data and returned memory.

For small objects compare Mallocs and Frees deltas by MemStats.BySize. Inspect `/gc/heap/allocs-by-size:bytes` for the overall distribution. Check actual size-class boundaries before predicting savings. At peak record concurrent operations, queue depth, retained buffers and simultaneous old and new representations.

## Sources

- [go.dev/doc/gc-guide](https://go.dev/doc/gc-guide)
- [pkg.go.dev/runtime/metrics](https://pkg.go.dev/runtime/metrics)
- [pkg.go.dev/runtime/debug#SetMemoryLimit](https://pkg.go.dev/runtime/debug#SetMemoryLimit)
- [pkg.go.dev/runtime#MemStats](https://pkg.go.dev/runtime#MemStats)
