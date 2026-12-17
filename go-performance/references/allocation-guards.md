# Guarding allocation budgets

Apply a guard to an operation with a measured allocation problem or explicit budget. Specify typical inputs, buffer size, cache state, permitted allocations and build. Avoid blanket zero-allocation requirements.

## A testing.AllocsPerRun test

Save as `guard_test.go` in a separate module with package guard and set `pkg=.` there. Adapt package and input to the real code. The buffer is already available in this warm conversion. Exclude preparation only when the operation does not pay for it.

```go
package guard

import (
	"strconv"
	"testing"
)

func TestAppendIDAllocs(t *testing.T) {
	var buf [32]byte
	var got []byte
	const budget = 0
	allocs := testing.AllocsPerRun(1000, func() {
		got = strconv.AppendInt(buf[:0], 12345, 10)
	})
	if string(got) != "12345" {
		t.Fatalf("unexpected result %q", got)
	}
	if allocs > budget {
		t.Fatalf("allocations per call: %.0f, budget: %d", allocs, budget)
	}
}
```

Run `go test -count=1 -run '^TestAppendIDAllocs$' "$pkg"` in isolation. Setting budget to 1 limits the truncated average. It cannot enforce one allocation on every call. Check correctness independently for variable outputs.

- Use a positive integer runs. AllocsPerRun calls the function once to warm up, then measures runs calls. The float64 result holds a truncated integer average. Even 999 allocations across 1,000 calls yield zero. An average of 1.9 can pass a budget of one.
- GOMAXPROCS temporarily becomes one. Avoid t.Parallel on the test and its ancestors. In Go 1.27 concurrent parallel testing can trigger a panic. Restoring the previous numeric value can disable automatic quota-based adjustments. Run separately from quota experiments.
- Process-wide counters include background work from goroutines, package initialization and TestMain. Isolate logging and servers. Keep assertions, formatting and data generation outside the interval unless they are part of the operation. Global pointer sinks may induce escapes. Preserve natural lifetimes.
- Use an optimized build without coverage, debugging or race instrumentation. Test concurrency separately.

## Rare allocations and first use

1. Exercise hits, misses, initialization, capacity growth, large keys and errors. Test valid n−1, n and n+1 boundaries. Force the intended branch even after warmup.
2. To detect a single allocation over a sequence, wrap N operations inside `testing.AllocsPerRun(1, f)`. Recreate identical starting conditions for warmup and measurement. Read the total without division by N. Measure harness overhead separately.
3. For one-time initialization start a fresh process per observation. Compare runtime.MemStats.Mallocs and TotalAlloc via runtime.ReadMemStats around one isolated call without warmup. Account for background activity and earlier initialization. Reads can stop the world, so measure latency separately.
4. For benchmark totals use testing.Benchmark result fields MemAllocs and MemBytes before division by N. Exercise parallel paths under representative load too.

## Locate the source

Compare [profile evidence](profiling.md) and [escape analysis](memory-and-gc.md). Substitute the real package and function or caller.

```sh
pkg=.  # adjust for another package
out=$(mktemp -d) || exit 1
go test -c -gcflags='-m -m' -o "$out/package.test" "$pkg" 2>"$out/escape.log"
go tool nm "$out/package.test" | grep 'TestAppendIDAllocs'
go tool objdump -S -s 'TestAppendIDAllocs' "$out/package.test"
```

Inspect inlined callers and concrete implementations behind interfaces. Calls to runtime.newobject, mallocgc, makeslice, growslice, makemap or convT variants are clues. Verify the executed branch and conditions inside the callee. Searching for CALL alone is architecture-dependent. Stack growth alone cannot prove a heap allocation. Keep inlining enabled in control builds.

## Optional static checks

- Use [checkescape](https://pkg.go.dev/gvisor.dev/gvisor/tools/checkescape) where configured. Verify version-specific support for `// +checkescape`, call traversal and exceptions. Distinguish explicit allocation from potential dynamic dispatch. Do not assume a standalone vettool. Comments require a working analyzer.
- [gcassert](https://github.com/jordanlewis/gcassert) checks compiler diagnostics such as inlining or bounds-check elimination. Verify supported directives. Diagnostic wording changes across toolchains. These checks cannot guarantee zero allocations.

Never install analyzers or add annotations by default. After changes to Go, GOARCH, tags, PGO or CGO, repeat both builds under matched conditions. Inspect inlining and escapes before changing a budget. See [MaxValue](ci-regressions.md) and [metric limits](benchmarking.md).

## State the guarantee

Limit claims to the tested inputs, branches, cache state and build. Zero allocs/op can hide rare allocations. To cover all paths inspect source and callees. For positive and negative controls compare the harness alone, harness plus operation and a known allocation with observable lifetime. Correct harness allocations before trusting the test. Subtracting truncated averages cannot recover rare events.

On a toolchain regression first test unchanged code under both compilers. Then check [four combinations](pgo.md) and record compiler diagnostics with total counters.

## Calibration

MemAllocs and MemBytes cover the measured portion of the returned benchmark run. Earlier b.N calibration runs may warm caches without contributing to the final totals. b.Loop increases the iteration count inside one invocation. Account for timer stops and resets. Measure first use in a fresh process.

## Sources

- [pkg.go.dev/gvisor.dev/gvisor/tools/checkescape](https://pkg.go.dev/gvisor.dev/gvisor/tools/checkescape)
- [github.com/jordanlewis/gcassert](https://github.com/jordanlewis/gcassert)
- [giulianopz.github.io/enforce-zero-alloc-go](https://giulianopz.github.io/enforce-zero-alloc-go)
- [pkg.go.dev/testing#AllocsPerRun](https://pkg.go.dev/testing#AllocsPerRun)
- [go.dev/src/testing/allocs.go](https://go.dev/src/testing/allocs.go)
