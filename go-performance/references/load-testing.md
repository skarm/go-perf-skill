# Application load experiments

## Confirm end-to-end effects

Define an authorized target, traffic ceiling, duration, test data, owner and stop conditions for latency, failures, queues and resource exhaustion. Avoid live side effects. Keep warmup, duration, traffic mix and load steps identical. Prefer existing scenarios. Where available use Vegeta for fixed rates, k6 for journeys or hey and bombardier for endpoint checks. Avoid extrapolating one route to mixed traffic. For CLI or batch jobs time the complete task and verify output.

Tie the symptom to a measurement, location and mechanism. Report before and after commands, test results and trade-offs. Identify the new bottleneck. If only a microbenchmark exists, limit conclusions accordingly. Preserve unrelated work and reject unsupported complexity.

## Match the arrival model

- Open arrivals follow an external schedule independent of response time. Track offered, started, admitted, dropped and completed work. Check whether slowdowns prevent the generator from maintaining the intended rate.
- Closed workloads model a bounded population waiting for responses. Match concurrency and think time. Slower responses reduce offered load and can hide queuing under fixed external traffic.
- Investigate coordinated omission by comparing intended arrivals with actual starts. Report scheduling delay, client latency and server latency with their boundaries. Avoid comparing different load models at equal nominal concurrency.

## Compare runs

1. Define the SLO, useful operation and failure policy. Freeze input distributions, route mix, payloads, dependencies, limits, retries, connection reuse and cache state.
2. Separate warmup, stable intervals, peak load and recovery. Increase load in bounded steps. Compare variants at equal offered rates and at the highest sustained rate meeting the same latency and error limits. Identify growing queues and saturation.
3. Record throughput, successful completions, errors, timeouts, cancellations, p95, p99, CPU, memory, GC, goroutines and dependency load. Align [profiles](profiling.md) and traces to the same windows. Compare fast and slow requests.
4. Compute p95, p99 and p99.9 from raw observations or mergeable histograms with compatible buckets. Never average percentiles across hosts or windows. With N observations only roughly N/1000 lie above p99.9. Report sample counts, bucket precision and uncertainty.
5. Repeat with alternating order. Review drift and variance. Count failures separately so faster rejection cannot masquerade as better latency.

## Validate the load generator

Inspect generator CPU, network, sockets, connection limits, queued starts and dropped iterations. Confirm actual RPS independently with server counters. Check clock alignment and measurement overhead. Repeat from additional generators when the client saturates. Keep client and server resource budgets separate.

## Useful work and recovery

For each step calculate 1,000 × serving CPU seconds / successful completions in the same interval. Include failed-attempt costs, background activity and changes in in-flight counts. Leave the ratio undefined at zero completions. For batches report successful items per second and partial responses.

Within agreed limits exercise cancellation, then restore normal arrivals. Measure stop latency, residual calls and CPU, outstanding operations and queue drain. Define recovery in advance using sustained p99, errors and queue levels. If recovery is incomplete, report elapsed observation time and remaining deviation.

## Window boundaries

For throughput count completions within [start, end), including work from earlier intervals. For cohort latency follow requests started in the interval through a bounded deadline. Report unresolved requests separately without assigning zero latency.

At one system boundary, initial active work plus admitted work equals all terminal outcomes plus remaining active work. Count each outcome once. Separate rejected arrivals and distinguish logical requests from attempts. Investigate discrepancies before comparing variants.

## Sources

- [grafana.com/docs/k6/latest/using-k6/scenarios/concepts/open-vs-closed](https://grafana.com/docs/k6/latest/using-k6/scenarios/concepts/open-vs-closed/)
