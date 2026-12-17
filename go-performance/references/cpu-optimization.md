# CPU hot paths

Compare flat samples in a function with cumulative samples including its callees. Follow a costly branch back to application code. When cumulative cost dominates, inspect descendants. Record CPU per useful operation, invocation frequency and input distribution. Rare expensive calls can dominate tail latency. If most time is waiting, return to [profiling](profiling.md).

## Count the work

1. Count calls, passes and bytes processed per request. Look for repeated decoding, disabled logging that still formats arguments, repeated hashing and nested searches. Check [scaling](algorithms.md) across realistic sizes.
2. Hoist loop invariants only for stable inputs. Preserve empty-input behavior, side effects, error precedence and configuration snapshots. Avoid moving a panic onto a previously safe path.
3. Try cheap rejection before expensive checks. Compare ordered, random and skewed inputs at equal hit rates. Use counters on the target processor to test branch prediction hypotheses.
4. For large scans compare [data layouts](data-layout.md). For repeated computations consider [precomputation](caching.md).

## Equivalent predicates

Save as `cpu_test.go`. Both predicates are pure. Testing status first skips substring searches for successful responses. Savings depend on error frequency and search cost.

```go
package speed

import (
	"strings"
	"testing"
)

type event struct {
	status int
	text   string
}

func countBefore(events []event) int {
	n := 0
	for _, e := range events {
		if strings.Contains(e.text, "timeout") && e.status >= 500 {
			n++
		}
	}
	return n
}

func countAfter(events []event) int {
	n := 0
	for _, e := range events {
		if e.status >= 500 && strings.Contains(e.text, "timeout") {
			n++
		}
	}
	return n
}

func TestCount(t *testing.T) {
	events := []event{{200, "timeout"}, {499, "timeout"}, {500, "timeout"}, {503, "reset"}}
	for _, fn := range []func([]event) int{countBefore, countAfter} {
		if fn(nil) != 0 || fn(events) != 1 {
			t.Fatal("wrong count")
		}
	}
}
```

## Inlining and bounds checks

Identify the caller and package from the profile. Substitute the actual package and symbol. Match build tags and PGO. Inspect the application build as well because caller context affects inlining.

```sh
pkg=./internal/parser
out=$(mktemp -d) || exit 1
go test -c -o "$out/parser.test" -gcflags='-m -m' "$pkg" 2>"$out/inline.log"
go tool compile -d=ssa/help 2>&1 | grep check_bce
go test -c -o "$out/bounds.test" -gcflags='-d=ssa/check_bce/debug=1' "$pkg" 2>"$out/bounds.log"
go tool objdump -s 'Parse' "$out/parser.test" >"$out/parse.asm"
```

SSA diagnostics vary by toolchain. Run the check_bce command only when supported. Found IsInBounds and Found IsSliceInBounds identify checks remaining at that phase. Inspect machine code at the corresponding lines, including inlined callers. An empty listing can mean the symbol disappeared.

For a fixed-width read, consider a single length guard such as `if len(p) < 4 { return 0, false }` before `binary.BigEndian.Uint32(p)` when the contract allows it. Test short and exact boundaries. Keep diagnostic flags out of [timing runs](benchmarking.md).
