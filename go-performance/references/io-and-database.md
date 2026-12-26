# Database and network performance

## Separate sources of delay

For slow and typical requests separate acquisition, time holding a connection, server execution, transfer and decoding. Check which intervals overlap. If pool waits grow while server execution stays flat, inspect long holds, slow result consumers and connection creation before raising limits.

## database/sql

- Reuse `*sql.DB` as a pool. Budget SetMaxOpenConns across peak replica count, other clients and server reserves. Open connections are unlimited by default. A larger pool can overload the server.
- SetMaxIdleConns caps idle connections. Go 1.27 database/sql defaults to at most two idle connections per pool, subject to a positive open limit. Verify settings and measure reconnect cost versus idle resource use between bursts.
- SetConnMaxLifetime limits connection reuse. Align it with proxy and server rotation. Pass deadlines to QueryContext and ExecContext. Check driver support, client return and actual server cancellation. Some drivers wait for completion despite deadlines.
- Change one setting at a time. Compare throughput, p99 latency, errors, wait counters, connection churn and server saturation.
- Compare DB.Stats() deltas for WaitCount and WaitDuration with InUse, Idle and OpenConnections. ΔWaitDuration / ΔWaitCount approximates mean wait under stable traffic with positive ΔWaitCount. Starts and completions may cross window boundaries. For cost per operation divide by operations. These are aggregate pool statistics.
- Check long transactions, Rows.Close on all paths, Rows.Err after iteration and Conn.Close. A transaction holding a connection while requesting another from DB can deadlock a saturated pool. Time acquisition, return from QueryContext, iteration and Scan separately. DB.Conn can isolate acquisition in a controlled probe but changes connection ownership.

## Native pgxpool v5

Take two `pool.Stat()` snapshots on the same pool. Divide only by positive counts. ΔAcquireDuration / ΔAcquireCount gives the mean duration of successful acquisitions. In v5.7.3+ ΔEmptyAcquireWaitTime / ΔEmptyAcquireCount gives the mean wait among successes that needed a release or a new connection. Check ΔCanceledAcquireCount separately. Successful waits can look shorter as more callers time out.

Compare AcquiredConns, IdleConns and ConstructingConns with MaxConns throughout the burst. Use acquisition spans for tails, then track the hold through rows closure, batch closure or transaction completion. Verify that acquired connections are released on early exits.

## Query work

1. Count physical queries per logical request as result size grows to expose N+1 patterns. Compare batching, joins and prefetching while checking duplicate rows, consistency, ordering, parameter limits, traffic and memory.
2. Inspect representative plans for selectivity, estimated versus actual rows, repeated scans, sorts and temporary storage. A small table scan can be optimal. Include index maintenance on writes. EXPLAIN ANALYZE may execute statements and functions. Use safe plans or isolated data.
3. Check server lock waits and transaction duration. Avoid unnecessary remote calls inside a transaction. Verify rollback and cleanup on errors.

## HTTP dependencies

- Reuse http.Client and Transport. Count new and reused connections. Close response bodies on every path. For normal HTTP/1.x reuse read bounded expected bodies to EOF before closing. Avoid draining unlimited bodies simply to retain a connection. HTTP/2 multiplexes streams. Check stream availability and body read duration.
- Instrument a test request with net/http/httptrace. Record GetConn to GotConn, DNSStart/Done, ConnectStart/Done, TLSHandshakeStart/Done, WroteRequest, GotFirstResponseByte and body completion. Acquisition can include DNS and TLS. Reuse may skip those phases. Synchronize event storage because callbacks can overlap, repeat or run after return. Time to first byte includes transit and remote work.
- Before adjusting MaxConnsPerHost, MaxIdleConnsPerHost, IdleConnTimeout and ResponseHeaderTimeout, inspect queueing, bursts, connection churn and total deadlines. Header timeout does not bound body reads.
- For expensive JSON, compression or copying match CPU profiles to payload sizes. Measure bandwidth, decoding, memory, errors and latency together.
- On synchronized cache expiry count concurrent fills per key. Evaluate singleflight semantics, shared errors, freshness, cancellation and ownership. Repeat the [load test](load-testing.md) to find any shifted bottleneck.

## Cancellation and retries

On a test system delay a dependency and cancel requests while queued, executing and reading. Measure client return, server work after cancellation, connection release, queue recovery and remaining CPU.

Count physical calls and queries/request per logical operation including retries. Check idempotency, deadlines, capped backoff, jitter and amplification during failures. Use the same cohort for logical requests and late attempts crossing window boundaries. Report responses arriving after cancellation and verify resource recovery.

## Sources

- [pkg.go.dev/database/sql](https://pkg.go.dev/database/sql)
- [pgxpool.Stat](https://pkg.go.dev/github.com/jackc/pgx/v5/pgxpool#Stat)
- [pkg.go.dev/net/http](https://pkg.go.dev/net/http)
- [pkg.go.dev/net/http/httptrace](https://pkg.go.dev/net/http/httptrace)
