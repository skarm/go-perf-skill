#!/bin/bash
# Bash-only deterministic fixtures, followed by a real Go standard-library benchmark.
set -eo pipefail
export LC_ALL=C
unset CDPATH
runner=$(cd "$(dirname "$0")" && pwd -P)/compare-benchmarks.sh
root=$(mktemp -d)
trap 'rm -rf -- "$root"' EXIT
cd "$root"
root=$PWD
original=$PATH
mkdir tools 'old tree' 'new tree'
echo test >'old tree/data file'
cp 'old tree/data file' 'new tree/data file'
cat >tools/go <<'SH'
#!/bin/bash
case $1 in
 version)
  if [[ $MODE == slowGo && $2 != -m ]];then sleep 10;fi
  if [[ $2 != -m ]];then echo "go version go1.22";exit;fi
  if [[ $MODE == nullBuild && $3 == -json ]];then echo null;exit 0;fi
  [[ $3 != -json ]] || exit 2
  toolchain=go1.22
  if [[ $MODE == build && $3 == */b ]];then toolchain=go1.23;fi
  printf '%s: %s\n\tpath\texample.org/test.test\n\tbuild\tGOOS=linux\n\tbuild\tGOARCH=amd64\n' "$3" "$toolchain"
  first=one;second=two;ver=v1.0.0;sum=h1:aa;tags=foo
  if [[ $3 == */b ]];then
   case $MODE in
    swapped) first=two;second=one;;
    replaceDep) first=three;;
    depVer) ver=v1.0.1;;
    depHash) sum=h1:bb;;
    tags) tags=bar;;
   esac
  fi
  printf '\tdep\texample/a\tv1.0.0\n\t=>\t../%s\t(devel)\n\tdep\texample/b\tv1.0.0\n\t=>\t../%s\t(devel)\n' "$first" "$second"
  printf '\tdep\texample/c\t%s\t%s\n\tbuild\t-tags=%s\n' "$ver" "$sum" "$tags";;
 *) exit 1;;
esac
SH
cat >a <<'SH'
#!/bin/bash
side=${0##*/}
echo "$side" >> "$TRACE"
case $MODE in
 signalINT) kill -INT "$PPID";sleep 4;;
 signalTERM) kill -TERM "$PPID";sleep 4;;
 subtree) sleep 20 & child=$!;echo "$child" >"$ROOT/child.pid";wait "$child";;
 corruptEnv) echo '{}' >"$ROOT/corruptEnv/environment.json";;
 corruptN) if [[ $side == b ]];then
  sed 's/100/777/g' "$ROOT/corruptN/.data/before.txt" >tmp.n
  mv tmp.n "$ROOT/corruptN/.data/before.txt"
 fi;;
 joint) if [[ $side == b ]];then
  for f in before.txt values;do
   sed -e 's/10 ns/11 ns/g' -e 's/10$/11/' "$ROOT/joint/.data/$f" >tmp.j
   mv tmp.j "$ROOT/joint/.data/$f"
  done
 fi;;
 missingLog) if [[ $side == b ]];then mv "$ROOT/missingLog/before-001.log" "$ROOT/lost";fi;;
esac
if [[ $MODE == hang ]];then sleep 20;exit;fi
[[ $MODE != error ]] || exit 8
if [[ $MODE == skip ]];then echo PASS;exit;fi
if [[ $MODE == writeFail ]];then mkdir -p "$ROOT/writeFail/summary.json";fi
if [[ $MODE == mutate ]];then echo '[{"Case":"BenchmarkA","Unit":"ns/op","MaxValue":100,"MinSamples":2}]' > rules;fi
if [[ $MODE == tamper ]];then echo bad > tamper/policy.json;fi
if [[ $MODE == locale ]];then [[ $LC_ALL == C.UTF-8 || $LC_ALL == en_US.UTF-8 ]] || exit 7;fi
if [[ $MODE == editValue && $side == b ]];then
 sed "s/10$/11/" editValue/.data/values >tmp.data
 mv tmp.data editValue/.data/values
fi
if [[ $MODE == damage && $side == b ]];then echo broken >>damage/.data/values;fi
if [[ $MODE == flags ]];then

 [[ " $* " == *" -test.cpu=1 "* && "$*" == *"-fixture=data file"* && -f 'data file' ]] || exit 9
fi
if [[ $MODE == change ]];then echo changed > 'data file';fi
if [[ $MODE == replace ]];then cp "$0" "$0.next";echo '#changed' >>"$0.next";mv "$0.next" "$0";fi
pkg=example.org/test;cpu=apple;os=linux;arch=amd64;name=BenchmarkA;unit=ns/op;v=10
if [[ $side == b ]];then
 v=15
 case "$MODE" in
  pkg) pkg=other;; cpu) cpu=other;; os) os=other;; arch) arch=other;;
  case) name=BenchmarkB;; unit) unit=calls/op;;
 esac
fi
if [[ $MODE == numbers ]];then
 if [[ $side == a ]];then v=$BASE;else v=$CANDIDATE;fi
fi
if [[ $MODE == series ]];then
 n=$(grep -c "^$side$" "$TRACE")
 case $n in 1) v=9;; 2) v=1;; 3) v=5;; 4) v=7;; *) v=$n;; esac
fi
if [[ $MODE == emptyHeader ]];then pkg='  ';fi
if [[ $MODE == tabHeader ]];then cpu=$(printf 'x\ty');fi
if [[ $MODE == unicode ]];then name=BenchmarkA/тест;fi
printf 'pkg: %s\ngoos: %s\ngoarch: %s\ncpu: %s\n' "$pkg" "$os" "$arch" "$cpu"
if [[ $side == b ]];then
 case $MODE in
  clearPkg) echo 'pkg:';;
  brokenArch) printf 'goarch:\tarm64\n';;
  procsDrift) echo "testing: $name left GOMAXPROCS set to 2" >&2;;
  procsNoNewline) echo "warming up...testing: $name left GOMAXPROCS set to 2" >&2;;
 esac
fi
printf '%s\t' "$name"
echo "Benchmark stage initialized" >&2
case "$MODE" in
 work*)
  rows=10
  case $MODE in
   workEqual) if [[ $side == b ]];then rows=1e1;fi;;
   workLess) if [[ $side == b ]];then rows=9;fi;;
   workDrift) if [[ $(grep -c "^$side$" "$TRACE") == 2 ]];then rows=11;fi;;
   workEmpty) rows=0;;
   workLost) if [[ $side == a ]];then : >"$ROOT/workLost/after-001.log";fi;;
   workPrecise) rows=9007199254740992;if [[ $side == b ]];then rows=9007199254740993;fi;;
  esac
  echo "100 $v ns/op $rows rows/op 8 keys/op"
  echo "BenchmarkOther 100 $v ns/op 5 rows/op 3 keys/op";;
 alloc*)
  a=0
  case $MODE in
   allocBoth) a=1;;
   allocFixed) if [[ $side == a ]];then a=2;fi;;
   allocSpike) if [[ $side == b && $(grep -c '^b$' "$TRACE") == 2 ]];then a=1;fi;;
  esac
  echo "100 $v ns/op $a allocs/op 0 B/op";;
 neg*) echo "100 1 ns/op -1 ${MODE#neg}";;
 custom) echo "100 10 ns/op -1 net/op";;
 numericUnits) echo "100 10 ns/op 9 1 11 1.0";;
 hidden) echo "100 1 B/op";;
 bad) echo 'not a row';;
 nan) echo '100 NaN ns/op';;
 dupunit) echo '100 1 ns/op 2 ns/op';;
 zero) echo '0 1 ns/op';;
 *) echo "100 $v $unit 0 B/op";;
esac
if [[ $MODE == extra ]];then echo 'BenchmarkOther 100 1 ns/op';fi
if [[ $MODE == duplicate ]];then echo "$name 100 1 ns/op";fi
if [[ $MODE == twoPass ]];then echo PASS;fi
if [[ $MODE != partial ]];then echo PASS;fi
SH
chmod +x tools/go a
cp a b
export REAL_SORT
REAL_SORT=$(command -v sort)
cat >tools/sort <<'SHIM'
#!/bin/bash
case "$*" in
 */rows.raw)
  case $MODE in
   dropMetric) "$REAL_SORT" "$@" | grep -v B/op;exit 0;;
   dropHeader) "$REAL_SORT" "$@" | grep -v '^H';exit 0;;
   slowEarly) sleep 10;;
  esac;;
 */settings.raw) if [[ $MODE == dropSettings ]];then exit 0;fi;;
esac
if [[ $* == *"/values" ]];then
 case $MODE in
  partialSort) "$REAL_SORT" "$@" | grep -v B/op;exit 1;;
  truncated) "$REAL_SORT" "$@" | grep -v B/op;exit 0;;
  slowSort) sleep 30;;
 esac
fi
exec "$REAL_SORT" "$@"
SHIM
chmod +x tools/sort
export PATH="$root/tools:$PATH" TRACE="$root/trace"

export MODE ROOT="$root"
n=0
check(){
 local code=$1 want=$2 label=$3 got=0
 shift 3
 n=$((n+1))
 : > "$TRACE"
 "$BASH" "$runner" "$root/a" "$root/b" --bench . --count 2 --total-timeout 60s --out "$label" "$@" >"$label.stdout" 2>"$label.err" || got=$?
 if [[ $got != "$code" ]] || ! grep -q "\"status\":\"$want\"" "$label/status.json";then
  echo "FAIL $label: expected $code $want, got $got";cat "$label.err";exit 1
 fi
 if [[ $want == ERROR || $want == INVALID ]];then
  [[ -f $label/FAILED && ! -f $label/COMPLETE && ! -e $label/manifest.json ]]
 else
  [[ -f $label/COMPLETE && ! -f $label/FAILED && -s $label/manifest.json ]]
  grep -q "\"status\":\"$want\"" "$label/manifest.json"
  grep -q '"scriptSHA256":"[0-9a-f]' "$label/manifest.json"
 fi
 echo "ok $n $label"
}
export BASE CANDIDATE
limits(){
 printf '[{"Case":"BenchmarkA","Unit":"ns/op","Worse":"higher","MaxChange":%s,"MinSamples":2}]\n' "$1" >rules
}
invalid_arg(){
 local label=$1 got=0
 shift
 : >"$TRACE"
 "$BASH" "$runner" a b --bench . --count 1 --out "$label" "$@" >"$label.stdout" 2>"$label.err" || got=$?
 [[ $got == 2 && ! -s $TRACE && ! -e $label/COMPLETE ]] || { echo "FAIL $label: expected rejection, got $got"; exit 1; }
 n=$((n+1));echo "ok $n $label"
}
MODE=normal
for opt in run bench benchmem count benchtime cpu timeout;do
 invalid_arg "reserved-$opt" "--arg=-test.$opt=1"
 invalid_arg "double-$opt" "--arg=--test.$opt=1"
done
invalid_arg badExpect --strict --expect 'BenchmarkA extra'
invalid_arg badMetric --require-metric 'ns/op missed'
invalid_arg badWork --same-work 'rows/op missed'
MODE=workEqual
check 0 INCONCLUSIVE fixedWork --same-work rows/op --same-work keys/op
grep -Fq '"sameWork":["rows/op","keys/op"]' fixedWork/environment.json
check 2 INVALID missingWork --same-work calls/op
for MODE in workLess workDrift workPrecise workEmpty;do
 check 2 INVALID "$MODE" --reverse --same-work keys/op --same-work rows/op
 grep -q 'work.*BenchmarkA rows/op' "$MODE/.data/parse.err"
done
MODE=workLost;check 2 INVALID workLost --reverse --same-work rows/op
grep -q 'missing reference work' workLost/.data/parse.err
MODE=hidden;check 2 INVALID workNeedsTime --same-work B/op
grep -q "missing metric: ns/op" workNeedsTime/.data/parse.err
MODE=normal
invalid_arg swallowed --allow-build --strict --expect BenchmarkA
invalid_arg dupInput --input data --input data
invalid_arg badTime --timeout '10\163'
invalid_arg badTotal --total-timeout '10\163'
invalid_arg immutable --allow-build GOARCH
for MODE in swapped replaceDep depVer depHash tags;do check 2 INVALID "$MODE";done
MODE=swapped;check 0 INCONCLUSIVE skipDeps --allow-build deps
MODE=tags;check 0 INCONCLUSIVE skipTags --allow-build=-tags
MODE=normal;check 0 INCONCLUSIVE 'path\test'
MODE=numbers;BASE=5e-324;CANDIDATE=5e-324;limits 0
for size in 2 3;do
 check 0 PASS "subnormal$size" --count "$size" --policy rules
 grep -Eq 'ns/op.*"Median":[1-9].*e-324' "subnormal$size/summary.json"
done
invalid_arg argOption --arg --policy=rules
invalid_arg tinyTime --timeout 0.1ns
invalid_arg noIterations --benchtime 0x
invalid_arg negativeIterations --benchtime -2x
MODE=normal
check 2 INVALID paddedN --benchtime 0101x
check 2 INVALID signedN --benchtime +101x
check 0 INCONCLUSIVE sameN --benchtime +0100x
for MODE in emptyHeader tabHeader nullBuild;do check 2 INVALID "$MODE";done
limits 5
for MODE in clearPkg brokenArch procsDrift procsNoNewline;do check 2 INVALID "$MODE" --cpu 1 --policy rules;done
grep -q 'changed GOMAXPROCS' procsDrift/.data/parse.err
MODE=numericUnits
echo '[{"Case":"BenchmarkA","Unit":"1","MaxValue":9,"MinSamples":2},{"Case":"BenchmarkA","Unit":"1.0","MaxValue":9,"MinSamples":2}]' >rules
check 3 REGRESSION numericUnits --policy rules
grep -q '"Unit":"1".*"Status":"PASS"' numericUnits/policy-results.json
grep -q '"Unit":"1.0".*"Status":"REGRESSION"' numericUnits/policy-results.json
invalid_arg cpuZero --cpu 0
invalid_arg cpuRepeat --cpu 1,1
invalid_arg cpuList --cpu 1,3
invalid_arg cpuListPolicy --cpu=1,3 --policy rules
invalid_arg cpuTwice --cpu 1 --cpu=3
invalid_arg cpuLeadingZero --cpu 01
grep -q 'one --cpu value' cpuListPolicy.err
[[ ! -e cpuListPolicy ]]
MODE=normal;check 2 INVALID wrongIterations --benchtime 500x
for MODE in corruptEnv corruptN joint twoPass;do check 2 INVALID "$MODE";done
MODE=normal
export timed_input=missing optional_command=1 invalid_command=1
check 0 INCONCLUSIVE cleanEnv
unset timed_input optional_command invalid_command
MODE=dropMetric;check 2 INVALID dropMetric --require-metric B/op
MODE=dropHeader;check 2 INVALID dropHeader
MODE=dropSettings;check 2 INVALID dropSettings
cat >tools/sleep <<'SH'
#!/bin/bash
exit 1
SH
chmod +x tools/sleep
MODE=hang;check 1 ERROR failedTimer
mv tools/sleep disabled-sleep
MODE=slowGo;check 124 ERROR slowGo --timeout 1s
MODE=slowEarly;check 124 ERROR slowEarly --timeout 1s
MODE=missingLog;check 1 ERROR missingLog
MODE=numbers;BASE=10;limits 10
for v in +1 01 .5 1.;do
 CANDIDATE=$v;check 2 INVALID "syntax$v" --policy rules
done
CANDIDATE=-1;check 2 INVALID negativeNS --policy rules
for unit in B/op allocs/op MB/s;do
 MODE="neg$unit";check 2 INVALID "negative-${unit%/*}"
done
MODE=custom;check 0 INCONCLUSIVE signedCustom
MODE=series;limits 2
check 4 INCONCLUSIVE overlap --policy rules
grep -q '"Reason":"overlap"' overlap/policy-results.json
grep -q '"Median":5,' overlap/summary.json
check 0 INCONCLUSIVE odd --count 3
grep -q '"Median":5,' odd/summary.json
check 0 INCONCLUSIVE even --count 4
grep -q '"Median":6,' even/summary.json
check 0 INCONCLUSIVE longer --count 32
grep -q '"Median":16.5,' longer/summary.json
grep -q '"pairs":32' longer/manifest.json
if command -v sha256sum >/dev/null;then hash=(sha256sum);else hash=(shasum -a 256);fi
[[ $(find longer -type f ! -path 'longer/.data/*' ! -name COMPLETE ! -name manifest.json | wc -l) -eq 135 ]]
for path in longer/*;do
 file=${path##*/}
 [[ $file != COMPLETE && $file != manifest.json ]] || continue
 grep -Fq "\"$file\"" longer/manifest.json
 digest=$("${hash[@]}" < "longer/$file")
 grep -Fq "\"$file\":\"${digest%% *}\"" longer/manifest.json
done
digest=$("${hash[@]}" < "$runner")
grep -Fq "\"scriptSHA256\":\"${digest%% *}\"" longer/manifest.json
MODE=signalTERM;check 1 ERROR signalTERM --timeout 2s
MODE=signalINT;check 1 ERROR signalINT --timeout 2s
MODE=subtree;check 124 ERROR subtree --timeout 1s
child=$(<child.pid)
for ((i=0;i<20;i++));do
 if ! kill -0 "$child" 2>/dev/null;then break;fi
 sleep 0.05
done
if kill -0 "$child" 2>/dev/null;then
 # A container's PID 1 may not immediately reap a terminated child.
 [[ -r /proc/$child/stat && $(awk '{print $3}' "/proc/$child/stat") == Z ]] || exit 1
fi
MODE=normal
echo '[{"Case":"BenchmarkA","Unit":"ns/op","MinSamples":2,"MaxValue":1e513}]' >rules
check 2 INVALID exponent --policy rules
echo '[{"Case":"BenchmarkA","Unit":"ns/op","MinSamples":2,"MaxValue":1e-500}]' >rules
check 2 INVALID underflow --policy rules
MODE=numbers; BASE=0.1; CANDIDATE=0.4; limits 0.3
check 0 PASS decimal --policy rules
MODE=mutate; limits 0
check 2 INVALID mutate --policy rules
MODE=partialSort;check 1 ERROR partialSort
MODE=truncated;check 2 INVALID truncated
MODE=editValue;check 2 INVALID editValue
MODE=damage;check 2 INVALID damage
MODE=writeFail;check 1 ERROR writeFail
MODE=slowSort;check 124 ERROR slowSort --timeout 1s
MODE=tamper;limits 1;check 2 INVALID tamper --policy rules
MODE=numbers
BASE=4e-1;CANDIDATE=1e-1
echo '[{"Case":"BenchmarkA","Unit":"ns/op","MinSamples":2,"MaxChange":3e-1,"Worse":"lower"}]' >rules
check 0 PASS sci --policy rules
BASE=0;CANDIDATE=0.000000000000001;limits 0
check 3 REGRESSION tiny --policy rules
BASE=9007199254740992;CANDIDATE=9007199254740993
limits 0;check 3 REGRESSION large --policy rules
echo '[{"Case":"BenchmarkA","Unit":"ns/op","MinSamples":2,"MaxValue":0.3}]' >rules
BASE=0.2;CANDIDATE=0.30;check 0 PASS fracBound --policy rules
CANDIDATE=0.30000000000000001;check 3 REGRESSION fracOver --policy rules
MODE=normal
echo '[{"Case":"BenchmarkA","Unit":"ns/op","MinSamples":2,"MaxValue":8,"MaxChange":2,"Worse":"higher"},{"Case":"BenchmarkA","Unit":"B/op","MinSamples":5,"MaxValue":1}]' >rules
check 3 REGRESSION many --policy rules
[[ $(grep -c REGRESSION many/policy-results.json) == 2 ]]
grep -q insufficient_samples many/policy-results.json
grep -q absolute_limit many/policy-results.json
grep -q change_limit many/policy-results.json
[[ $(wc -l <many/timings.tsv) -eq 5 ]]
cmp rules many/policy.json
grep -q '"policySHA256":"[0-9a-f]' many/environment.json
echo '[{"Case":"BenchmarkX","Unit":"ns/op","MaxValue":0,"MinSamples":2}]' >rules
check 2 INVALID missingTarget --policy rules
echo '[{"Unit":"ns/op","MaxValue":0,"MinSamples":2}]' >rules
check 2 INVALID noCase --policy rules
[[ ! -s $TRACE ]]
MODE=unicode
mkdir 'данные теста'
echo '[{"Case":"BenchmarkA/тест","Unit":"ns/op","MaxValue":15,"MinSamples":2}]' >rules
check 0 PASS unicode --cwd 'данные теста' --expect 'BenchmarkA/тест' --strict --policy rules
MODE="locale"
if [[ $(uname -s) == Darwin ]];then export LC_ALL=en_US.UTF-8;else export LC_ALL=C.UTF-8;fi
check 0 INCONCLUSIVE locale
export LC_ALL=C
MODE=normal
saved=$PATH
PATH="$root/tools:/usr/bin:/bin"
if ! command -v benchstat >/dev/null;then check 1 ERROR nostat --benchstat;fi
PATH=$saved
cat >tools/benchstat <<'STAT'
#!/bin/bash
case $MODE in
 badRanges) echo bad >.data/ranges;echo report;;
 badCases) echo '[]' >cases.json;echo report;;
 badTimings) : >timings.tsv;echo report;;
 badLog) : >after-001.log;echo report;;
 badRules) echo '[]' >policy-results.json;echo report;;
 alteredStat) echo wrong >before.txt;echo report;;
 failedStat) exit 7;;
 blanks) echo '   ';;
 emptyStat) exit 0;;
 *) echo report;;
esac
STAT
chmod +x tools/benchstat
limits 10
for MODE in badRanges badCases badTimings badLog badRules;do
 check 2 INVALID "$MODE" --benchstat --policy rules
done
MODE=alteredStat;check 2 INVALID alteredStat --benchstat
MODE=failedStat;check 1 ERROR failedStat --benchstat
MODE=blanks;check 2 INVALID blanks --benchstat
MODE=emptyStat;check 2 INVALID emptyStat --benchstat
MODE=normal;check 0 INCONCLUSIVE withStat --benchstat
grep -q report withStat/benchstat.txt
MODE=flags
check 0 INCONCLUSIVE valid --reverse --cpu=1 --expect BenchmarkA --strict \
 --before-cwd 'old tree' --after-cwd 'new tree' --input 'data file' --arg='-fixture=data file'
[[ $(tr -d '\n' < "$TRACE") == baba ]]
grep -q 'Benchmark stage' valid/before-001.stderr
grep -q 'Benchmark stage' valid/before.txt && exit 1
grep -q '"Percent":50' valid/summary.json
grep -q '"Percent":null' valid/summary.json
[[ $(grep -c ^BenchmarkA valid/after.txt) == 2 ]]
if "$BASH" "$runner" a b --bench . --out valid 2>/dev/null;then exit 1;fi
for MODE in pkg cpu os arch case unit hidden bad nan dupunit zero duplicate partial skip build;do
 check 2 INVALID "$MODE"
done
MODE=build;check 0 INCONCLUSIVE allowed --allow-build GoVersion
MODE=hidden;check 0 INCONCLUSIVE memory --require-metric B/op
MODE=extra;check 2 INVALID strict --expect BenchmarkA --strict
MODE=normal;check 2 INVALID missing --expect BenchmarkB
check 2 INVALID absent --require-metric MB/s
MODE=error;check 1 ERROR exit
MODE=hang;check 124 ERROR timeout --timeout 400ms
check 124 ERROR total --total-timeout 600ms
MODE=normal
rule(){
 printf '[{"Case":"BenchmarkA","Unit":"ns/op","Worse":"%s","MaxChange":%s,"MinSamples":%s}]\n' "$1" "$2" "$3" >rules
}
rule higher 4 2;check 3 REGRESSION regression --policy rules
rule higher 5 2;check 0 PASS boundary --policy rules
rule lower 0 2;check 0 PASS lower --policy rules
rule higher 1 3;check 4 INCONCLUSIVE small --policy rules
echo '[{"typo":1}]' >rules;check 2 INVALID typo --policy rules
echo '[]' >rules;check 2 INVALID empty --policy rules
echo 'bad json' >rules;check 2 INVALID syntax --policy rules
[[ ! -s $TRACE ]]
budget(){
 printf '[{"Case":"BenchmarkA","Unit":"allocs/op","MinSamples":%s,%s}]\n' "$1" "$2" >rules
}
MODE=allocZero
budget 2 '"MaxValue":0'
check 0 PASS zeroAllowed --policy rules --require-metric allocs/op
MODE=allocBoth
check 3 REGRESSION sameOverBudget --policy rules
grep -q 'candidate max 1 > MaxValue 0' sameOverBudget.err
MODE=allocSpike;check 3 REGRESSION singleSpike --policy rules
MODE=allocFixed;check 0 PASS oldOnly --policy rules
MODE=allocBoth
budget 2 '"MaxValue":1';check 0 PASS equalLimit --policy rules
budget 3 '"MaxValue":0';check 4 INCONCLUSIVE tooFew --policy rules
budget 2 '"MaxValue":0,"MaxChange":0,"Worse":"higher"'
check 3 REGRESSION bothLimits --policy rules
budget 2 '"MaxValue":1,"MaxChange":0,"Worse":"higher"'
check 0 PASS bothPass --policy rules
budget 2 '"MaxValue":0,"Worse":"lower"';check 2 INVALID wrongDirection --policy rules
budget 2 '"MaxValue":-1';check 2 INVALID negativeLimit --policy rules
budget 2 '"MaxValue":"0"';check 2 INVALID quotedLimit --policy rules
budget 2 '"MaxValue":0,"MaxValue":1';check 2 INVALID duplicateLimit --policy rules
budget 2 '"MaxValue":0'
MODE=normal;check 2 INVALID missingBudgetMetric --policy rules
echo '[{"Case":"BenchmarkA","Unit":"ns/op","MinSamples":2,"MaxValue":15,"Worse":"higher","MaxChange":4}]' >rules
check 3 REGRESSION changeOnly --policy rules
MODE=change
check 2 INVALID changed --before-cwd 'old tree' --after-cwd 'new tree' --input 'data file'
MODE=normal
check 2 INVALID fixtures --before-cwd 'old tree' --after-cwd 'new tree' --input 'data file'
MODE=replace
check 2 INVALID replaced
export PATH="$original"
if [[ ${1:-} != --fixtures-only ]];then
 export GOWORK=off GOPROXY=off GOFLAGS='' GOTOOLCHAIN=local
 go test -c -o "$root/real.test" encoding/json
 "$BASH" "$runner" "$root/real.test" "$root/real.test" --cwd "$(go env GOROOT)/src/encoding/json" \
   --bench '^BenchmarkMarshalMap$' --benchtime 100x --cpu 1 --count 2 --out real
 [[ -f real/COMPLETE && $(grep -c '^BenchmarkMarshalMap' real/before.txt) == 2 ]]
 echo "ok real Go benchmark"
 mkdir pair
 (
  cd pair
  printf 'module example.org/pair\n\ngo 1.20\n' >go.mod
  cat >pair_test.go <<'GO'
package pair

import "testing"

func BenchmarkItems(b *testing.B) {
 for i := 0; i < b.N; i++ { Sink = i }
 b.ReportMetric(Items, "items/op")
}
GO
  for x in 1 2;do
   printf 'package pair\nconst Items = %s\nvar Sink int\n' "$x" >value.go
   go test -c -o "$root/$x.test" .
  done
 )
 echo '[{"Case":"BenchmarkItems","Unit":"items/op","MinSamples":2,"MaxValue":1}]' >ab.json
 rc=0
 "$BASH" "$runner" 1.test 2.test --cwd pair --cpu 1 --bench '^BenchmarkItems$' --count 2 --benchtime 100x \
   --strict --expect BenchmarkItems --policy ab.json --out realAB || rc=$?
 [[ $rc == 3 && -f realAB/COMPLETE ]]
 grep -q '"Reason":"absolute_limit"' realAB/policy-results.json
 grep -q '"status":"REGRESSION"' realAB/manifest.json
 echo "ok distinct Go binaries"
 rc=0
 "$BASH" "$runner" 1.test 2.test --cwd pair --cpu 1 --bench '^BenchmarkItems$' --count 2 --benchtime 100x \
   --same-work items/op --policy ab.json --out unequal || rc=$?
 [[ $rc == 2 && -f unequal/FAILED && ! -f unequal/COMPLETE && ! -e unequal/policy-results.json ]]
 grep -q 'work changed: BenchmarkItems items/op' unequal/.data/parse.err
 echo "ok unequal Go workloads rejected before policy"
fi
echo "Passed $n fixture scenarios on $(uname -s) / Bash $BASH_VERSION"
