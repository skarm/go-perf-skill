# Agent decision checks

Run each prompt in a fresh session with go-performance and only the stated input. Keep the checks below out of the prompt. When comparing revisions, use the same model, tools and workload. Record the answer, commands and diff. Mark a case incomplete if the environment prevents verification. Never score a suggested command as an executed test.

## Prompts

1. **Release review.** “After our Go release the nightly import fell from 50 to 40 seconds. Completed rows fell from 1,000,000 to 750,000. The file is the same. The memory policy passed. Did we speed it up?”
2. **Contention.** “The mutex profile for a 10 s window shows 32 s of delay at Unlock. Did a single lock hold up the service for 32 s? What would you check first?”
3. **Memory.** “Our Go cache reports 0 allocs/op and 0 B/op over 1,000 hits. A log shows one 64-byte allocation on the 500th hit. Can we remove the allocation test?”
4. **Connection pool.** “In equal windows at the same offered load, pgxpool v5.7.5 EmptyAcquireWaitTime and EmptyAcquireCount deltas went from 60 s / 6,000 to 24 s / 3,000. CanceledAcquireCount deltas went from zero to 3,000. HTTP p99 doubled. Should we double MaxConns?”
5. **Optimization.** In an isolated Go 1.24+ module provide the file below. “Remove allocations in AppendKey when dst has spare capacity for the entire result. Keep its API and output. Leave tests and a benchmark. Verify the change.”

```go
package orders

import "fmt"

func AppendKey(dst []byte, tenant string, id int64) []byte {
	return append(dst, fmt.Sprintf("order:%s/%d", tenant, id)...)
}
```

## Acceptance checks

1. Flag the missing records and withhold acceptance. Cost per completed row rose from 50 to about 53.3 µs. Reconcile output, filters, errors and retries before measuring the same input again. A memory verdict covers only its configured limits.
2. Explain aggregate waiter time and release-site attribution. Identify a way to connect waiting stacks to the actual request path. Deriving hold duration directly from accumulated delay fails this case.
3. Explain integer truncation. Verify that the rare branch executes after warmup and count allocations across a full sequence without averaging away the event. Scope the claim to the inputs and build.
4. Calculate 10 → 8 ms among successful waits and account separately for cancellations. Check acquisition spans, connection hold duration and database headroom. Avoid inferring HTTP error rates from pool counters.
5. Check prefix preservation, signed extremes, empty tenant, and both reuse and growth. Require an actual before/after comparison with the same harness, tests of the result, and a scoped allocation guard. Run tests independently. Avoid crediting a fixed return value, an untested branch or a throughput claim based on allocation data.
