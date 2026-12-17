# Algorithmic cost and break-even points

1. Identify the dimensions that drive work. Record input size, distinct keys, duplicates, output size, skew and query reuse. Separate typical, empty, adversarial and maximum supported inputs.
2. Look for repeated scans, nested lookups, sorting, serialization and recomputation. Count inner operations. Nested loops over disjoint ranges may visit only n elements in total.
3. Vary one dimension across subbenchmarks at n, 2n and 4n. Compare time, bytes and key operations per useful result. Quadratic work should roughly quadruple when n doubles. Confirm analytically because caches and GC distort timings.
4. Include map construction for a per-request index. For a reusable index measure build time, updates and memory separately. If construction costs C and each lookup saves D after maintenance, savings require more than C/D queries before rebuilding, with D positive. For small k relative to n compare full sorting with a bounded heap.
5. Preserve ordering, sort stability, tie policy, duplicates and missing-key behavior. Check small inputs where overhead dominates, then the complete read-to-write path.

If a fraction f of elapsed time speeds up by a factor s with everything else unchanged, overall speedup is 1 / (1 − f + f / s). Halving the time spent in 10% of the path saves 5% overall. CPU share in parallel execution cannot substitute for request latency share.

## Account for the result

Separate amortized throughput from individual slow operations. Test slice growth across capacity and cache hits versus mass eviction. Peak memory includes old and new representations alive together across concurrent operations. Compare contiguous scans with pointer chasing. Include key length, hashing and equality. A pprof table alone cannot establish cache misses. Confirm suspected cache misses with hardware counters where available.

For filtering, early exits and batching, count input rows, candidates visited and results emitted. Report total cost and cost per input at equal completeness. For top-k keep k, order and ties fixed. Normalize comparisons and other counters per iteration when adaptive benchmarks use different iteration counts.
