# Runnable Go benchmarks

Use Go 1.24+ and the standard library. Save the example as `record_test.go` in an isolated package named speed. The [CPU](cpu-optimization.md), [layout](data-layout.md), [formatting](strings-and-bytes.md) and [caching](caching.md) examples can share this directory. Keep other package names separate.

## Sequential and parallel log processing

Each operation checks every status in one batch. The deterministic inputs vary batch size and error frequency. Adapt line lengths, key distribution and order using sanitized data.

```go
package speed

import (
	"bytes"
	"fmt"
	"strings"
	"sync/atomic"
	"testing"
)

func records(n, every int) ([]byte, int) {
	var buf strings.Builder
	want := 0
	for i := 0; i < n; i++ {
		status := 200
		if i%every == 0 {
			status = 503
			want++
		}
		fmt.Fprintf(&buf, "%d GET /v1/items/%d\n", status, i%97)
	}
	return []byte(buf.String()), want
}

func failed(data []byte) int {
	n := 0
	for len(data) > 0 {
		line, rest, _ := bytes.Cut(data, []byte("\n"))
		if bytes.HasPrefix(line, []byte("503 ")) {
			n++
		}
		data = rest
	}
	return n
}

func TestFailed(t *testing.T) {
	for s, want := range map[string]int{
		"": 0, "503 /x": 1, "200 /503 \n503 /y\n": 1, "5030 /x": 0,
	} {
		if got := failed([]byte(s)); got != want {
			t.Fatalf("%q: %d", s, got)
		}
	}
}

func BenchmarkRecords(b *testing.B) {
	for _, n := range []int{8, 256, 4096} {
		for _, every := range []int{2, 20} {
			b.Run(fmt.Sprintf("rows=%d/every=%d", n, every), func(b *testing.B) {
				data, want := records(n, every)
				b.ReportAllocs()
				b.SetBytes(int64(len(data)))
				var got int
				for b.Loop() {
					got = failed(data)
				}
				if got != want {
					b.Fatalf("got %d, want %d", got, want)
				}
				b.ReportMetric(float64(b.Elapsed().Nanoseconds())/
					(float64(b.N)*float64(n)), "ns/row")
			})
		}
	}
}

func BenchmarkRecordsParallel(b *testing.B) {
	data, want := records(256, 20)
	var incorrect atomic.Bool
	b.ReportAllocs()
	b.SetBytes(int64(len(data)))
	b.ResetTimer()
	b.RunParallel(func(pb *testing.PB) {
		for pb.Next() {
			if failed(data) != want {
				incorrect.Store(true)
			}
		}
	})
	b.StopTimer()
	if incorrect.Load() {
		b.Fatal("wrong count")
	}
}
```

## Run the examples

In a fresh directory outside the project, initialize the module once. Skip this step if go.mod exists.

```sh
go mod init example.org/speed
```

Run from the module directory. BenchmarkLayout needs layout_test.go. Check that the selected benchmarks actually appear. The final command requires race detector support and tests concurrency only.

```sh
go test -count=1 .
go test -run '^$' -bench '^BenchmarkLayout$' -benchmem -benchtime=100x .
go test -run '^$' -bench '^BenchmarkRecords$' -benchmem -count=5 .
go test -run '^$' -bench '^BenchmarkRecordsParallel$' -cpu=1,2,4 -benchmem -count=5 .
go test -race -run '^$' -bench '^BenchmarkRecordsParallel$' -benchtime=100x .
```

At n = 256 and every = 20 expect 13 responses with status 503. BenchmarkRecords reports ns/op per batch, ns/row per record and MB/s for input bytes. BenchmarkRecordsParallel checks each iteration and omits ns/row. Compare the same parallel benchmark at different CPU counts to measure scaling. Dividing the two different benchmarks would mix scaling and verification overhead.

Timed runs calibrate each case independently. The 100x setting fixes 100 iterations per case. Displayed times have limited precision.

## Common distortions

- Input generation inside the loop measures the generator. Include it only when the operation owns that work.
- Sorting a reused mutable slice can benchmark sorted input after the first iteration. Prepare independent inputs and account for resetting them.
- Equal values of every can yield different actual fractions for different n. Check want/n.
- Keep case names stable between versions. Compare different names only with an explicit mapping and the [comparison protocol](benchmarking.md).
