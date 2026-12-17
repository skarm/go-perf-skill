# Strings, bytes and serialization

Start with the consumer's ownership and lifetime requirements. Compare owned strings with owned strings, or writes into caller buffers with identical prefixes and capacity.

## Formatting a record

Save as `format_test.go`. Append a decimal ID and newline to an existing prefix and return the updated slice. fmt.Appendf requires Go 1.19+.

```go
package speed

import (
	"bytes"
	"fmt"
	"strconv"
	"testing"
)

func appendBefore(dst []byte, id int64) []byte {
	return fmt.Appendf(dst, "id=%d\n", id)
}

func appendAfter(dst []byte, id int64) []byte {
	dst = append(dst, "id="...)
	dst = strconv.AppendInt(dst, id, 10)
	return append(dst, '\n')
}

func TestAppendRecord(t *testing.T) {
	for _, id := range []int64{0, -1, 42, -1 << 63, 1<<63 - 1} {
		for _, capacity := range []int{1, 64} {
			dst := make([]byte, 1, capacity)
			dst[0] = '>'
			want := appendBefore([]byte(">"), id)
			if got := appendAfter(dst, id); !bytes.Equal(got, want) {
				t.Fatalf("id=%d cap=%d got %q want %q", id, capacity, got, want)
			}
		}
	}
}
```

## Ownership and representation

- Compare plain + for a few known parts and strings.Join for existing collections. For loops consider strings.Builder with a justified Grow estimate. Never copy a nonzero Builder. Do not rely on Reset retaining capacity.
- Compare append with bytes.Buffer. Bytes aliases the internal storage until the next modification, including a read, reset or reuse. Copy before returning a buffer to a pool if the result must survive. Compare bytes.Clone and strings.Clone with retaining a large backing allocation. Check the [ownership contract](correctness.md).
- Measure conversions at the actual API boundary. Some temporary conversions for map lookup disappear. Inspect the specific build with [escape analysis](allocation-guards.md). For Unicode distinguish bytes, runes and user-visible characters. Test invalid UTF-8 and empty input.
- For a shortest round-tripping float64 representation try `strconv.AppendFloat(dst, x, 'g', -1, 64)`. Preserve precision, rounding, exponent format, signed zero, NaN and infinity handling. The result may be invalid JSON.

## Serialization

Compare json.Marshal and json.Encoder at the same destination. Include writing marshaled bytes and checking write errors for streams. Include buffer ownership and copying for returned bytes. Encode adds a newline. Verify HTML escaping, number precision, nil versus empty collections, field order for byte-level contracts and failure behavior. Avoid hand-concatenating arbitrary JSON. For a single document require EOF after decoding and account for read-ahead. For large arrays compare streaming elements with decoding the whole value for peak memory and time to first result.
