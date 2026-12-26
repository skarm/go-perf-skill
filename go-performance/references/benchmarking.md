# Benchmarks and profiles

Start with [scenario validation](#validate-the-scenario) and a [controlled comparison](#controlled-comparison). Jump to [diagnostic runs](#choose-one-diagnostic-per-run), [manual comparison](#manual-comparison), [runner options](#options-and-inputs), [fixed work](#verify-fixed-work), [interpreting results](#interpret-and-audit-results) or [multiple implementations](#multiple-implementations) as needed.

## Validate the scenario

Before a long run, exercise each new or existing benchmark with one iteration and then several. Check three things.

- **Execution path.** Trace representative nonempty input through validation to the intended operation. Separate hits from misses and first reads from repeated reads. Check that later iterations still have data to read, inserts do not turn into duplicates and sweeps still find eligible files.
- **Expected result.** Derive expectations independently. Check SQL keys and values, HTTP status and body, read and write errors, and which files survive cleanup. A nil error, length or sink alone can hide a skipped operation. If two paths return the same value, verify dependency calls in a separate test. When uncertain, temporarily bypass the operation in a scratch copy and confirm that the check fails.
- **Measurement cost.** Run expensive assertions outside the timer or in tests on the same fixtures. Keep results observable and detect failures on every iteration. Checking the final value only covers the last iteration. For varying outputs, verify the sequence separately and guard against early returns during measurement.

If inputs, assertions, execution paths or timer boundaries change, retire earlier results for the affected cases. Rebuild both implementations with the same corrected harness and rerun affected series, including combined runs. If the original implementation is unavailable, report only the new baseline. A smoke run verifies execution. Use repeated controlled measurements for performance claims.

## Controlled comparison

Freeze the contract, inputs and benchmark code before changing the implementation. For a profile review, collect only the necessary evidence. For comparisons use representative data, exclude incidental setup and verify results. Run the blocks in one shell from the module, substituting one package and the exact benchmark. Stop on errors. Use a temporary directory that allows execution. Keep shared Go caches. If a tool is unavailable, check the selected toolchain, Go sources and build-cache access.

Bound the whole job externally, including smoke runs. The Go 1.27.5 test harness stops its test alarm before running benchmarks. A fixed iteration count cannot interrupt a blocked call.

```bash
set -e
pkg=./internal/parser
bench='^BenchmarkParse$'
out=$(mktemp -d) || exit 1
go test -c -o "$out/before.test" "$pkg"
pkgdir=$(go list -f '{{.Dir}}' "$pkg")
smoke_benchmark() {
  for limit in 1x 100x; do
    (cd "$pkgdir" && "$1" -test.run '^$' -test.bench "$bench" \
      -test.benchmem -test.benchtime "$limit" -test.cpu 1)
  done
}
smoke_benchmark "$out/before.test"
```

Check for the expected Benchmark rows. PASS alone is insufficient. Go matches slash-separated name components separately. For example `^BenchmarkRecords$/^rows=256$/^every=20$` selects a single case. Use the same target CPU setting in both smoke runs and the comparison. One CPU here is illustrative. Copy the printed name including any CPU suffix into --expect and policy Case. Omit the suffix from the filter. Use distinct profile paths for each revision.

Change one factor. Verify behavior against the baseline. Test affected packages, callers and integrations. For concurrent changes run `go test -race "$pkg"` and affected client tests with the same flag where supported. If the path only runs in a benchmark, run `go test -race -run '^$' -bench "$bench" -benchtime=100x "$pkg"` separately. Exclude these numbers from performance claims.

Build the candidate without profiling or race instrumentation.

```sh
go test -c -o "$out/after.test" "$pkg"
smoke_benchmark "$out/after.test"
```

Set skill_dir to the absolute directory containing SKILL.md, using the loaded skill's actual path. If the script is unavailable skip this block and all script commands and follow the manual procedure below.

```sh
skill_dir='/absolute/path/to/go-performance'
test -f "$skill_dir/SKILL.md" && test -r "$skill_dir/scripts/compare-benchmarks.sh" || exit 1
compare="$skill_dir/scripts/compare-benchmarks.sh"
bash "$compare" "$out/before.test" "$out/after.test" \
  --cwd "$pkgdir" --bench "$bench" --cpu 1 --strict --expect BenchmarkParse \
  --require-metric ns/op --require-metric B/op --require-metric allocs/op \
  --out "$out/comparison"
```

The [Bash runner](../scripts/compare-benchmarks.sh) needs no separate build. Go builds project test binaries and reads metadata. The runner alternates processes with external timeouts and checks comparability. Check the exit code, status.json, COMPLETE and manifest.json against the [CI rules](ci-regressions.md). Independently verify benchmark semantics, useful work, external state and effective runtime settings. Metadata and hashes cover only selected properties.

## Define the unit of work

- State whether an operation processes one item, batch or request. Include preparation the real operation pays for. Use representative sizes, hit ratios, successes and failures. Reset mutable inputs. Split cases with b.Run and keep names stable.
- On Go 1.24+ prefer the exact sequential loop `for b.Loop() { ... }`. It excludes setup and teardown and protects calls inside the loop from some compiler optimizations. Verify the result. On older versions loop over b.N after b.ResetTimer and keep the result observable. Hold loop style constant across versions.
- b.ReportAllocs enables allocation reporting. b.SetBytes takes bytes per operation. Divide total events by completed operations before b.ReportMetric for per-operation counters. With b.Loop read b.N after the loop. Preserve the standard meaning of ns/op.
- b.RunParallel divides total operations across workers using pb.Next(). Do not nest b.Loop or manipulate shared timers from workers. Avoid adding contended measurement counters. Parallel ns/op is elapsed time per aggregate operation, the inverse of throughput. Measure individual p95 and p99 separately.

## Verify parallelism

For scaling, run one CPU setting per process and use a separate result directory for each. On Go 1.27.5 a `b.Loop` benchmark run with `-cpu=1,3` can execute the first measurement with GOMAXPROCS=3 under the one-CPU label, without a warning. A single value per invocation avoided this in a local reproduction. Check the actual toolchain and workload.

Using the variables from the controlled comparison, collect a separate series for each setting. For strict checks and CI policies use the printed case name for that setting, such as `BenchmarkParse` for 1 and `BenchmarkParse-3` for 3.

```sh
for p in 1 3; do
  bash "$compare" "$out/before.test" "$out/after.test" \
    --cwd "$pkgdir" --bench "$bench" --cpu "$p" --out "$out/cpu-$p" || exit "$?"
done
```

In a diagnostic copy, read `p := runtime.GOMAXPROCS(0)` immediately before the loop and call `b.ReportMetric(float64(p), "procs")` after it. Compare each value with the requested setting. This checks a single instant. Inspect runtime overrides and initialization separately, especially when constructing worker pools before the benchmark starts.

## Choose one diagnostic per run

Use pkg, bench and out from the first block with the same build tags. Check matching benchmark rows, work and sample counts. Exclude diagnostic runs from control series.

### CPU

```sh
go test -run '^$' -bench "$bench" -benchtime=5s -o "$out/cpu.test" -cpuprofile "$out/cpu.out" "$pkg"
go tool pprof -top "$out/cpu.test" "$out/cpu.out"
go tool pprof -top -cum "$out/cpu.test" "$out/cpu.out"
```

### Allocation volume

```sh
go test -run '^$' -bench "$bench" -o "$out/mem.test" -memprofile "$out/mem.out" "$pkg"
go tool pprof -top -sample_index=alloc_space "$out/mem.test" "$out/mem.out"
```

### Execution trace

```sh
go test -run '^$' -bench "$bench" -trace "$out/trace.out" "$pkg"
go tool trace "$out/trace.out"
```

For headless scheduling analysis run `go tool trace -pprof=sched "$out/trace.out" > "$out/sched.pb.gz"` then `go tool pprof -top "$out/sched.pb.gz"`. This projection loses chronology.

For concurrent workloads substitute `-blockprofile "$out/block.out"` or `-mutexprofile "$out/mutex.out"` for the CPU profile flag. Use separate block.test and mutex.test binaries via -o and pass each matching pair to pprof. Limit traces to the necessary case and duration with -benchtime. Check disk space. Profiles can include the test harness and setup outside the timer. Short benchmarks rarely represent long-lived service state.

## Measurement protocol

For cold start use one new process per observation. Measure externally through readiness or first successful response. Benchmark timers exclude process startup. Restarting leaves the OS page cache intact. For steady state warm up each variant inside every new process and describe cache state.

Preserve order and timestamps. Look for drift, background builds, CPU frequency changes and outliers. ABAB always puts A first. Repeat BABA in a fresh directory. Adjacent runs can still be correlated. Keep all observations and avoid retrospectively dropping unfavorable samples.

### Manual comparison

From the corresponding package directories alternate the binaries under an external timeout, with identical `-test.run '^$' -test.bench "$bench" -test.benchmem` and explicit duration and CPU settings. Separate stdout and stderr. Check errors, metadata, names, units, useful work and sample counts. Never fill missing measurements with zeros. Mark incompatible historical runs separately.

For pasted results, first identify the operation, output, batch size and concurrency on both sides. For example, 12 µs for 100 records vs 8 µs for 80 works out to 120 vs 100 ns/record. Unchanged 1,600 B/op becomes 16 vs 20 B/record. These ratios describe different batches. If the same input should produce 100 records, investigate lost output first. Otherwise benchmark both sizes on both versions. Medians alone cannot establish variability.

## Bash runner

The [runner](../scripts/compare-benchmarks.sh) and [tests](../scripts/compare-benchmarks_test.sh) use Bash 3.2+ on macOS and Linux, Go for `go version -m`, standard awk, sort, cut, cmp, sed, head, tail, fractional sleep and sha256sum or shasum -a 256. benchstat is optional. Use Bash, not sh. Run only trusted go test -c binaries with build metadata and plain Go output. Require nonempty pkg, goos and goarch, clean headers and one PASS after all benchmark rows. Send diagnostics to stderr.

Use absolute paths. In a fresh shell restore skill_dir, pkg, bench and the existing out containing before.test and after.test. Use a new result directory per invocation.

```sh
compare="$skill_dir/scripts/compare-benchmarks.sh"
pkgdir=$(go list -f '{{.Dir}}' "$pkg")
bash "$compare" "$out/before.test" "$out/after.test" \
  --cwd "$pkgdir" --bench "$bench" --count 10 --benchtime 1s \
  --timeout 120s --total-timeout 30m --out "$out/paired"
```

Run `bash "$skill_dir/scripts/compare-benchmarks_test.sh"` in the foreground. It runs fixtures, a standard library A/A control and two distinct binaries in a temporary module. Use --fixtures-only without Go and /bin/bash for stock macOS. Background jobs without job control may inherit ignored SIGINT and time out in signalINT. Check SIGTERM delivery and external limits in CI.

### Options and inputs

- --out names a new directory under an existing parent. Otherwise find the temporary path on stderr. --count sets pairs. --reverse starts with the candidate. The optional --cpu accepts one positive integer without leading zeros. Lists and repeated --cpu flags exit with code 2 before benchmarks run. Use [separate invocations](#verify-parallelism) for scaling and --count for repetitions.
- For fixed iterations use a positive integer followed by x. With --benchtime 100x each row must contain 100 iterations. A leading plus and zeros are ignored when checking counts. Timed runs can have different iteration counts.
- Durations use h, m, s, ms, us or ns, for example 1m30s. The minimum accepted timeout is 1 ns. Resolution depends on sleep and scheduling. --timeout covers individual tool calls, including a binary and all its subcases, hashing, sorting, parsing, policy, summary, manifest and optional benchstat. --total-timeout covers the series after directory preparation. Shell operations and file I/O can delay signals. Apply an outer job limit including builds and contain processes that can escape the process group.
- Use --before-cwd and --after-cwd for separate trees. Repeat --input testdata/file.json for distinct regular files relative to each working directory. Only named files are compared. Binary and input hashes are checked before and after each run and after the series. Hashing can warm filesystem caches. Control other inputs and side effects separately.
- Repeat --arg=-dataset=large for custom flags. Reserve -test.* and --test.* for the runner. Pass values starting with two hyphens via equals, for example --arg=--dataset=large. A separate --arg --dataset=large is rejected. Avoid missing values, control characters and secrets. Use UTF-8. Custom TestMain output may need adaptation.
- Copy complete case names from a trial run, including underscores and CPU suffixes when printed, for example --expect BenchmarkParse-8. Repeat --expect with --strict to reject extra cases. Otherwise both sides can silently omit the same case. Explicit --require-metric options replace the default ns/op. Repeat for ns/op, B/op and allocs/op as needed.
- Package paths, platforms, headers, cases and units must match. Build checks compare Go versions, dependencies and settings except VCS fields. Allow only the intended difference using --allow-build GoVersion, --allow-build deps or a Build.Settings key such as --allow-build=-tags. Allowing deps relaxes comparison for the entire dependency set including replacements. Verify local replace targets, go.work, vendor, generated code, uncommitted changes and PGO contents independently. Matching paths can hide different contents.
- Cleared or malformed platform and package headers and Go's warning about a benchmark leaving GOMAXPROCS changed invalidate the run. Check transient changes yourself, including changes restored before return.

## Verify fixed work

Use `--same-work rows/op` for a positive, deterministic measure of completed work per operation. Repeat for additional units. Unlike `--require-metric`, this keeps the default ns/op check. Each unit must appear in every case. The runner compares each printed value to the first observation of that case across both binaries and all repetitions, including in reverse order. A missing, nonpositive or different value yields INVALID (exit 2) before policy evaluation. Check `environment.json` for `sameWork` and `.data/parse.err` for the offending row on a parse failure.

Report observed output, never a constant copied from the input size. Validate the actual values and side effects independently. Equal counts can conceal corruption and printed metrics can round. For intentionally empty cases or variable batches, verify the expected sequence in the harness and use [total useful work](#useful-work-and-measurement-overhead) instead. See the [runnable example](benchmark-examples.md#check-one-case-end-to-end).

## Interpret and audit results

Without a policy, exit 0 with INCONCLUSIVE means collection succeeded without a decision. If using a policy, verify policy.json against the agreed file. Inspect environment.json for SHA-256 hashes, flags, directories, builds and limits. Build.Raw stores text when `go version -m -json` is unavailable. On Linux the runner checks standard cgroup v2 paths. Verify [effective constraints](concurrency-and-scheduler.md) if fields are missing. Parsing uses the C locale. Children inherit the original LC_ALL state. Check host.LANG and saved LC_* categories and record project-specific settings.

Verify [CI status and manifest](ci-regressions.md), cases.json, raw logs and stderr. Each case must appear once per run in before.txt and after.txt. For every Case and Unit check Before.N and After.N in summary.json against --count. These count runs. The second benchmark column counts operations within a run. Inspect raw logs on discrepancies.

Check timings.tsv against run names, UTC timestamps, approximate process wait seconds and exit codes. Short processes may show zero. This duration includes overhead outside the timed loop. Look for drift and warmup on both sides.

Report medians, minima, maxima, median differences and percentages for positive baselines. Reject medians outside observed ranges. For statistical analysis use --benchstat when installed or `benchstat "$out/paired/before.txt" "$out/paired/after.txt"`. Check metric alignment and insufficient-sample warnings. Otherwise report differences and spread without claiming significance.

Ten pairs are a starting plan. Use A/A to estimate noise. Plan independent confirmation rather than sampling until a convenient p-value appears. Statistical significance cannot establish practical importance. Lack of significance cannot establish equality.

## Interpreting zeros

Standard allocs/op and B/op truncate totals divided by N. One 64-byte allocation across 1,000 operations can produce zero for both. Repeating the benchmark cannot recover discarded precision. Check ReportMetric overrides and operation definitions. A zero MaxValue applies to published values. Inspect policy-results.json and pair the policy with [allocation guards](allocation-guards.md).

## Useful work and measurement overhead

For a fixed batch of k items divide ns/op by k. For variable batches divide total elapsed time by completed useful items in the same interval. With zero successes the ratio is undefined. Check batch composition and errors. Use testing.Benchmark totals MemBytes and MemAllocs before division.

For Go 1.24+ prepare input before b.Loop and report the following after it, preserving ns/op.

```go
// Inside BenchmarkBatch, items counts all processed elements.
if items == 0 {
    b.Fatal("no completed items")
}
b.ReportMetric(float64(b.Elapsed().Nanoseconds())/float64(items), "ns/item")
```

Measure a control with the same data access, result handling and reset work. Check compiler elimination. If overhead approaches operation cost, increase work per iteration and check linearity. Avoid blindly subtracting medians. Frequent StopTimer and StartTimer change conditions. Show the control beside the result.

## Changing Go versions

Use the [four-way matrix](pgo.md). Keep benchmark code and loop form compatible with both compilers. Verify embedded versions. Compare code within a toolchain with no build exceptions. For compiler comparisons allow only confirmed differences. Check go.mod compatibility, GODEBUG and GOMAXPROCS defaults. Share caches unless isolation is part of the experiment.

## Multiple implementations

Choose a primary metric, smallest useful effect and guardrails before measuring. Verify A, B and C on identical inputs. Build A once as before.test and independent variants as B.test and C.test in out with the same benchmark and settings. Set bench, out, skill_dir and compare as above, and `pkgdir=$(go list -f "{{.Dir}}" "$pkg")`. Skip the after.test comparison. Use separate working directories when resources differ.

```bash
for variant in B C; do
  bash "$compare" "$out/before.test" "$out/$variant.test" \
    --cwd "$pkgdir" --bench "$bench" --cpu 1 --count 10 \
    --out "$out/A-$variant" || exit 1
done
for variant in C B; do
  bash "$compare" "$out/before.test" "$out/$variant.test" \
    --cwd "$pkgdir" --bench "$bench" --cpu 1 --count 10 --reverse \
    --out "$out/A-$variant-reverse" || exit 1
done
```

One CPU is illustrative. Use the same target parallelism throughout. Run pairs sequentially. --reverse changes execution order while A remains the baseline. Reproduce the same order manually if needed.

Check A for drift across series. Investigate order-dependent results before repeating. Report every candidate with memory, complexity and latency costs. Multiple comparisons increase the chance of a lucky result. Confirm the finalist against A on held-out data in a new series. Compare B directly with C if needed. Prefer simplicity when practical outcomes are equivalent.

## Sources

- [pkg.go.dev/testing](https://pkg.go.dev/testing)
- [Go 1.27.5 benchmark execution](https://github.com/golang/go/blob/go1.27.5/src/testing/benchmark.go)
- [Go 1.27.5 test alarm](https://github.com/golang/go/blob/go1.27.5/src/testing/testing.go)
- [pkg.go.dev/golang.org/x/perf/cmd/benchstat](https://pkg.go.dev/golang.org/x/perf/cmd/benchstat)
