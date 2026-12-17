# Data layout and locality

For scans with heavy indirection or rising time per element, estimate the working set and bytes actually consumed. A CPU profile alone cannot establish cache misses.

With eight-byte int64 alignment, `struct { flag bool; count int64; code bool }` takes 24 bytes and `struct { count int64; flag, code bool }` takes 16. Verify with `unsafe.Sizeof` and `unsafe.Offsetof` on the target architecture. Include instance count and allocator size classes. Check positional literals, reflection, serialization order, binary interfaces and atomic alignment before reordering.

## Array of structures versus structure of arrays

Save as `layout_test.go` for Go 1.24+. Both variants sum only X in the same order and verify against the same formula. Setup is outside the measured loops.

```go
package speed

import (
	"fmt"
	"testing"
)

type point struct{ X, Y, Z float64 }
type columns struct{ X, Y, Z []float64 }

func sumPoints(a []point) float64 {
	var v float64
	for i := range a {
		v += a[i].X
	}
	return v
}

func sumColumn(x []float64) float64 {
	var v float64
	for _, n := range x {
		v += n
	}
	return v
}

func BenchmarkLayout(b *testing.B) {
	for _, size := range []int{64, 4096, 262144} {
		b.Run(fmt.Sprintf("n=%d", size), func(b *testing.B) {
			a := make([]point, size)
			c := columns{make([]float64, size), make([]float64, size), make([]float64, size)}
			for i := range a {
				a[i] = point{float64(i), 1, 2}
				c.X[i], c.Y[i], c.Z[i] = a[i].X, a[i].Y, a[i].Z
			}
			want := float64(size) * float64(size-1) / 2
			b.Run("AoS", func(b *testing.B) {
				var got float64
				for b.Loop() {
					got = sumPoints(a)
				}
				if got != want {
					b.Fatal(got)
				}
			})
			b.Run("SoA", func(b *testing.B) {
				var got float64
				for b.Loop() {
					got = sumColumn(c.X)
				}
				if got != want {
					b.Fatal(got)
				}
			})
		})
	}
}
```

Run `go test -run '^$' -bench '^BenchmarkLayout$' -benchmem .`. Compare matching sizes. If column conversion happens per request, include conversion, peak memory while both layouts coexist and the number of scans before disposal. For persistent columns measure construction separately. Check workloads reading all fields, mutations and indexing invariants across columns.

## Other trade-offs

Compare contiguous values with pointers for copying, identity, indirection and GC scan work. Compare `[]T` and `[]*T` for allocation count and aliasing. Slice growth can leave pointers to elements of the previous backing array. unsafe.Sizeof on a slice measures its header only.

For matrices compare row and column traversal. Rows of `[][]T` may be allocated separately. For flat storage check dimension products and index arithmetic for overflow. Preserve ragged rows where required. Measure field grouping by access frequency. Verify cache line size and padding cost on the target architecture. Check [false sharing](concurrency-and-scheduler.md) before adding padding. Report [live memory](memory-and-gc.md) and end-to-end effects alongside scan time.
