#!/bin/bash
# Compile and exercise the examples the agent actually reads. Requires Go 1.24+.
set -euo pipefail
unset CDPATH
export GOWORK=off GOPROXY=off GOTOOLCHAIN=local GOFLAGS=''
skill_dir=$(cd "$(dirname "$0")/../go-performance" && pwd -P)
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
cd "$tmp"
mkdir tmp
export TMPDIR="$PWD/tmp"
mkdir speed guard
printf 'module example.org/examples\n\ngo 1.24\n' >go.mod

extract() {
  awk -v fence="\`\`\`$2" '
    $0 == fence { inside=1; next }
    inside && $0 == "```" { done=1; exit }
    inside { print }
    END { if (!done) exit 1 }
  ' "$skill_dir/references/$1.md" >"$3"
}

extract benchmark-examples go speed/record_test.go
extract data-layout go speed/layout_test.go
extract cpu-optimization go speed/cpu_test.go
extract caching go speed/cache_test.go
extract strings-and-bytes go speed/format_test.go
extract allocation-guards go guard/guard_test.go
go test -count=1 ./...
cd speed
for n in 1 5; do
  go test -run '^$' -bench . -cpu 1 -benchtime="${n}x" . > runs.txt
  awk -v n="$n" '
    /^BenchmarkRecords\// && $2==n { records++ }
    /^BenchmarkRecordsParallel[[:space:]]/ && $2==n { parallel++ }
    /^BenchmarkLayout\// && $2==n { layout++ }
    END { exit !(records==6 && parallel==1 && layout==6) }
  ' runs.txt || { cat runs.txt; exit 1; }
done

# Run the documented strict comparison and assert its actual outcome.
extract benchmark-examples bash check.sh
export skill_dir
bash check.sh > comparison.txt
grep -Fq 'matches/op n=2 median [min,max]: 13 [13,13] -> 13 [13,13]' comparison.txt
grep -Fq '"status":"INCONCLUSIVE"' comparison.txt

# A bad middle iteration must fail even when the last result would be fine.
awk '
  /^func failed\(/ { print "var calls int" }
  { print }
  /^func failed\(/ { print "calls++; if calls == 2 { return -1 }" }
' record_test.go > broken.go.tmp
mv broken.go.tmp record_test.go
if go test -run '^$' -bench '^BenchmarkRecords$/^rows=256$/^every=20$' -benchtime=3x . > broken.txt 2>&1; then
  echo 'Expected an invalid intermediate result to fail' >&2
  exit 1
fi
grep -Fq 'got -1, want 13' broken.txt || { cat broken.txt; exit 1; }
echo 'Passed Go examples, A/A comparison and intermediate failure check'
