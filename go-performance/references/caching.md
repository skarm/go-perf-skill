# Caching and precomputation

Identify repeated work, all result dependencies, freshness requirements and whether stale reads are allowed. When freshness is unknown, start with deduplication within one operation.

## Use the shortest sufficient lifetime

- Prepare fixed regular expressions, templates and lookup tables once. Validate user configuration before publishing a complete new snapshot. Include startup cost and peak memory while versions overlap.
- For repeated request-local work, build a short-lived index. Synchronize concurrent mutations. Avoid retaining request contexts globally.
- Bound shared caches by memory and cardinality. Count keys, values and metadata. TTL alone cannot cap a burst of unique keys or ensure prompt reclamation. Coalescing simultaneous misses alone provides no reuse after completion. Specify eviction, invalidation, ownership and concurrent miss behavior. Limit duplicate fills and handle cancellation without abandoning other waiters.

## Fixed regular expression

Save as `cache_test.go`. Accept exactly two uppercase ASCII letters followed by six digits. Reserve MustCompile for verified constants.

```go
package speed

import (
	"regexp"
	"testing"
)

const codePattern = "^[A-Z]{2}[0-9]{6}$"

var codeRE = regexp.MustCompile(codePattern)

func validBefore(s string) bool { return regexp.MustCompile(codePattern).MatchString(s) }
func validAfter(s string) bool  { return codeRE.MatchString(s) }

func TestCode(t *testing.T) {
	for s, want := range map[string]bool{
		"AB123456": true, "ab123456": false, "AB123456\n": false, "": false,
	} {
		if validBefore(s) != want || validAfter(s) != want {
			t.Fatal(s)
		}
	}
}
```

Concurrent matching is safe with immutable configuration. Measure process initialization separately from warm calls.

## Break-even and risks

For CPU per request let C be original cost, L lookup cost, F extra fill cost on misses and h hit fraction. Assuming misses still cost C, expected cost is L + (1 − h)(C + F). Savings require hC > L + (1 − h)F. With C = 100 µs, L = 5 µs and F = 20 µs, h must exceed 25/120, about 20.83%. Account for eviction, cleanup, locking and refresh if excluded. This model cannot predict p99.

Include tenant, permissions, parameters and data version in keys when relevant. Distinguish confirmed absence from transient failure in negative caches. Test creation after a negative hit, writes during fills, stale writes after invalidation and synchronized expiry. Use version checks where appropriate.

Compare cold and warm runs, a hot key, long-tail unique keys and mass eviction. Measure hits, source calls, miss latency, live bytes and stale responses. See [dependencies](io-and-database.md) and [load testing](load-testing.md).
