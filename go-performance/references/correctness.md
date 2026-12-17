# Verify behavior before accepting speedups

Derive the contract from callers, documentation and tests. Identify permitted differences. Avoid turning accidental map order or existing bugs into requirements.

- For pure functions run both implementations on independent copies of identical data. Check values, observable mutations and error semantics including errors.Is/As. Test nil, empty input, duplicates, boundaries, ordering and overflow.
- For independent results retain an earlier result while processing different data and confirm it stays unchanged. Check aliases into pooled storage.
- For databases, caches and external calls compare counts and ordering of side effects, transactions, partial failure, retries and expiry. Use isolated fixtures or replay. Avoid applying both implementations to live mutable data.
- Exercise cancellation before start, during admission and in flight. Join producers and consumers. Check semaphore and connection release. Prefer explicit readiness signals over sleeps.
- Run tests for the package and affected clients. The race detector only covers executed paths. Where supported exercise benchmark-only paths with -race and -bench per the [protocol](benchmarking.md). Verify execution and discard timing data.

For parsers and conversions define a property such as round-trip preservation within contract. With an existing target run `go test -run '^$' -fuzz '^FuzzParse$' -fuzztime=20s "$pkg"` using its actual name. Save minimal counterexamples. Resolve differences against the contract before measuring speed.

## Beyond ordinary responses

Compile public API consumers and verify exported types, methods, defaults, wire format, error identity and wrapping. Distinguish documented panics from errors. Never conceal a new panic with recover.

Check intermediate overflow and narrowing conversions. When reordering floating-point operations agree on absolute and relative tolerances. Handle NaN, infinities and signed zero explicitly.

Vary input order and parallelism. Check sort stability. Inject failures after partial reads or writes, during cancellation and at cleanup. Verify file handles, timers, connections, permits and goroutines return to baseline over repeated runs. Preserve deterministic output where required. Test native integer width and target GOARCH for arithmetic, alignment and unsafe assumptions. Separate cross-compilation evidence from execution.

## Performance contract

Keep [allocation guards](allocation-guards.md) separate from functional tests. Cover fast and fallback paths, ownership and result lifetime. Ensure warmup cannot bypass cache misses or slice growth. Include a known observable allocation as a positive control. Investigate compiler changes before revising thresholds.

## Buffer ownership

For zero-copy results identify the owner and invalidation event. Test repeated reads and legal mutations. After sync.Pool.Put the old owner must stop accessing the buffer and views. Copy the needed range before transfer if the result outlives ownership. Never modify storage underlying a live unsafe.String, even in a test. Wait for readers or copy before reuse. Verify owned copies survive permitted source mutation and borrowed views stay within their lifetime. Avoid assuming a pool returns the same object.

For separate source trees compare test contracts, fixtures and actual local replacements. Isolate divergences on a single input before resuming timing.

## Sources

- [go.dev/doc/articles/race_detector](https://go.dev/doc/articles/race_detector)
- [go.dev/doc/security/fuzz](https://go.dev/doc/security/fuzz/)
- [pkg.go.dev/unsafe#String](https://pkg.go.dev/unsafe#String)
