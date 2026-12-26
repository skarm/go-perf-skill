# Performance regression checks in CI

Use existing CI. Change release gates only when asked.

Start with [setup](#prepare-a-comparable-pair) and [job states](#job-states). See [change limits](#change-limits), [absolute limits](#absolute-maxvalue), [audit](#audit-the-verdict), [input format](#input-format), [saved series](#verify-the-saved-series) and [bisect](#git-bisect).

## Prepare a comparable pair

For branch impact compare against the merge base. For merge impact compare the target branch with a trial merge. Record both full commit IDs. Preserve local changes in separate workspaces. If the candidate adds a benchmark, port the same test to the baseline independently of the implementation. Split series when operation semantics change. Missing results cannot count as zero.

Match toolchain, tags, PGO, dependencies, CPU model, quotas, GC, warmup and offered RPS. Use one stable runner. Run untrusted branch code only in an authorized isolated environment without credentials or write access to trusted artifacts.

Use the [comparison protocol](benchmarking.md). Build a trusted baseline and candidate from recorded revisions with the same benchmark, compiler settings, fixtures and resource limits. Keep measurement jobs isolated from competing builds. Record host, CPU, runner, input hashes, warmup and workload. Use A/A to estimate noise. Select an effect size and direction per metric before collecting data. Throughput usually benefits from increases, time and allocation costs from decreases. Prefer absolute differences near zero.

Run the [runner](../scripts/compare-benchmarks.sh) with --strict and repeated --expect for the full case list. Require the relevant units. Bound the job externally. Capture the code immediately, even under errexit, using `rc=0; bash "$compare" "$@" || rc=$?` in a wrapper receiving all arguments. Keep artifacts for failures. Confirm equal useful work before attributing a regression to code.

For deterministic positive counts use [--same-work](benchmarking.md#verify-fixed-work) and check `environment.json` against the requested units. A limit on allocs/op alone can pass even if a candidate silently drops records. Verify completeness and values in tests too.

## Job states

Check status.json, exit code and completion markers together. COMPLETE permits analysis even for a regression. FAILED, interruptions, missing artifacts, unexpected codes or mismatches invalidate automated acceptance.

- ERROR, 1 or timeout 124. Inspect stderr and fix the launch, test or tool failure.
- INVALID, 2. Check inputs, metadata, case coverage and units. Early failures may leave no status file. An existing output path is rejected without replacing its files. Never read old artifacts as a fresh result.
- INCONCLUSIVE without policy, 0. Collection succeeded without a release verdict.
- INCONCLUSIVE with policy, 4. Too few observations or the change range straddles the boundary. Follow the predefined repeat policy.
- PASS with policy, 0. Only configured limits were met on the observed samples.
- REGRESSION, 3. At least one limit failed. An absolute violation can predate the change. Confirm independently with reversed order and target load.

## Change limits

Pass a JSON file using --policy with the [runner options](benchmarking.md). Replace these illustrative cases and budgets with project requirements.

```json
[
  {"Case":"BenchmarkParse-8","Unit":"ns/op","Worse":"higher","MaxChange":12,"MinSamples":10},
  {"Case":"BenchmarkParse-8","Unit":"MB/s","Worse":"lower","MaxChange":2,"MinSamples":10}
]
```

Use original units before benchstat scaling. MaxChange is an absolute difference in metric units and requires Worse. For higher, deterioration ranges from min(after) − max(before) to max(after) − min(before). For lower exchange before and after. Fail if the lower endpoint exceeds MaxChange. Pass if the upper endpoint is at most MaxChange. Otherwise the result is inconclusive.

MinSamples applies per side, minimum two. A violation takes precedence over uncertainty. This conservative range check is sensitive to sample size and outliers. It does not construct confidence intervals. Use raw series for other agreed methods. Keep rules fixed.

## Absolute MaxValue

MaxValue is a nonnegative ceiling on each candidate measurement. Once both sides meet MinSamples, any candidate observation above the ceiling fails. Equality passes. Check the original series for existing violations. Decide whether a single outlier should block release for noisy metrics.

```json
[
  {"Case":"BenchmarkParse-8","Unit":"allocs/op","MaxValue":0,"MinSamples":10},
  {"Case":"BenchmarkParse-8","Unit":"B/op","MaxValue":64,"MaxChange":8,"Worse":"higher","MinSamples":10}
]
```

Save as policy.json. Add `--policy policy.json --require-metric ns/op --require-metric allocs/op --require-metric B/op`. Required metrics apply to every case. Policy targets individual cases. Missing targets yield INVALID.

A rule can specify MaxValue alone with higher or no direction, MaxChange alone with a direction, or both with higher. For throughput decreases use MaxChange with lower. Zero ceilings apply to printed values. Add [allocation tests](allocation-guards.md) for rare events lost in integer division.

## Audit the verdict

Before measurement the runner saves policy.json, validates its structure and records policySHA256 in environment.json. Match that hash to the approved policy. Both original and copy are checked against the saved hash before and after evaluation. Changes invalidate the series. Case and metric availability are verified against actual data.

In policy-results.json expect one entry per limit. Combined rules produce two entries sharing the same one-based Rule. Verify Case, Unit, Check, Limit, Worse, Samples per side, MinSamples, BeforeMin, BeforeMax, AfterMin, AfterMax, Status and Reason.

- absolute_limit means at least one candidate exceeded MaxValue. Check BeforeMax.
- change_limit means even the most favorable observed change exceeds MaxChange.
- overlap indicates a straddling range. insufficient_samples means the limit cannot yet be assessed.
- within_limit includes equality.

Preserve every reason. Threshold checks use original decimals including scientific notation without an epsilon. Moving from 0.1 to 0.4 with MaxChange 0.3 is allowed. Floating-point summary Delta and Percent may round. Never infer the verdict from them.

## Input format

Use a nonempty JSON array of objects with unique keys. Match Case and Unit exactly including case and CPU suffix. MinSamples is an integer of at least two without fractions or exponents. Limits are unquoted nonnegative numbers. Use UTF-8 without control characters. Escaped quotes, slashes, backslashes and `\uXXXX` with valid surrogate pairs are supported.

Use JSON numbers such as 0, 0.5, 1e-3 or 2E+4. Reject +1, 01, .5, 1., NaN and Inf. Maximum numeric token length is 512 characters with exponent from −512 to 512. Overflow, nonzero values rounded to zero by awk and overflow in differences or percentages invalidate the comparison. Standard ns/op, B/op, allocs/op and MB/s must be nonnegative. Custom measurements can be signed.

## Verify the saved series

1. For manifest.json formatVersion 1 verify status, exitCode, pairs equal to --count, runs equal to twice pairs, and scriptSHA256 against the actual runner.
2. Match expected to artifacts keys and files. Verify SHA-256 of raw bytes via sha256sum or shasum -a 256, including empty stderr files. Optional policy and benchstat affect the list. Internal .data files, the manifest and completion marker are excluded.
3. Keep a trusted manifest or digest outside the writable output directory. Hashes alone cannot authenticate origin. Use trusted CI provenance.

## Git bisect

Confirm good and bad boundaries independently and check that one transition is plausible. Use a clean isolated checkout. Keep the baseline binary, fixed benchmark, inputs, policy, script and outputs outside the switching tree. Verify applicability and rebuild the candidate at each revision.

Use `git bisect start BAD GOOD` with actual revisions and `git bisect run` with a wrapper checking status, exit code and artifacts. Predefine repeats.

- Return 0 only for confirmed policy PASS.
- Return 1 for the targeted, confirmed violation absent on the good boundary.
- Return 125 for untestable revisions or persistent uncertainty after agreed retries. Skips can leave multiple possible commits.
- Return 128 to abort on infrastructure, configuration, integrity or timeout failures. Passing 124 through would incorrectly mark a revision bad.

Recheck the suspected commit and relevant parent under equal conditions. Inspect the diff and validate the mechanism. Save the bisect log, run `git bisect reset` in the isolated checkout and report any ambiguity.

## Before consuming a verdict

The runner checks hashes of ranges, normalized samples, reports and metadata around benchstat. It reconciles raw stdout with normalized names, iteration counts, units and values. Before publication it checks environment metadata, run history, case lists, recorded log hashes and generated JSON syntax.

Join policy-results.json to summary.json by Case and Unit. Match Samples to both N fields and bounds to Min and Max allowing for display rounding. Use original numbers for exact thresholds. Defer decisions on disagreement. The manifest cannot establish workload validity, truthful binary output or trust in the host.

## Sources

- [git-scm.com/docs/git-bisect](https://git-scm.com/docs/git-bisect)
