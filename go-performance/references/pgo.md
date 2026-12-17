# Profile-guided optimization

Check current PGO use before comparing builds. For unrelated changes keep profile and mode identical. To test PGO hold sources fixed and change only PGO.

1. Record toolchain, build flags, GOFLAGS and CI rules. Since Go 1.21 the default -pgo=auto looks for default.pgo in each main package directory. Verify provenance and include the actual release setup as a control.
2. Choose a CPU pprof profile from a similar service revision under representative route and size distributions. Record interval, revision, coverage and sample counts. Check dominant branches. A narrow microbenchmark profile cannot establish application gains.
3. Substitute real paths for a single main package. Apply common release settings to both commands.

```sh
out=$(mktemp -d) || exit 1
main=./cmd/service
profile="$PWD/profiles/representative.pprof"
go build -pgo=off -o "$out/plain" "$main"
go build -pgo="$profile" -o "$out/guided" "$main"
go version -m "$out/plain"
go version -m "$out/guided"
wc -c "$out/plain" "$out/guided"
```

4. Run both applications through the project's load harness. compare-benchmarks.sh only accepts test binaries. Alternate order under equal workloads and include important cases outside the training window. Measure CPU per operation, p99, throughput, errors, memory and binary size. For build time use equally warm or isolated caches without clearing user caches.
5. Verify behavior and regressions. Document when changed workloads or code require a new profile. Follow retention rules. Avoid committing default.pgo or changing release settings during diagnosis.

## Separate training and evaluation

Reserve independent validation data before building. Avoid selecting a profile using final test results. Estimate the share of validation CPU in hot paths represented in training. Record how functions were matched across renames and inlining. Coverage cannot tell how many compiler optimizations were applied.

Test ordinary traffic, bursts and rare critical cases separately. Compare off and guided within each compiler. Revisit profiles after workload shifts, hot path changes or loss of benefit. Preserve profile digest, revision and compiler.

## Separate Go upgrades from code changes

When both revisions support both compilers, use one benchmark and input set.

- A uses old code and old Go.
- B uses old code and new Go.
- C uses new code and old Go.
- D uses new code and new Go.

Compare B against A and D against C for compiler effects. Compare C against A and D against B for code effects. Report interactions when effects differ. D versus A combines factors. Verify `go version -m` including automatic toolchain switching. Never lower the go directive to force compatibility. Identify unavailable combinations.

Start with fixed PGO such as off, then repeat with one compatible profile when appropriate. Inspect inlining, escapes and allocations. Verify the actual release configuration separately. Preserve module-to-replacement mappings for each point and separate dependency changes from compiler effects.

## Sources

- [go.dev/doc/pgo](https://go.dev/doc/pgo)
