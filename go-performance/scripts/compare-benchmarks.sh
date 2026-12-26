#!/bin/bash
# Bash 3.2+, standard Unix utilities, Go for binary metadata only.
# Embedded awk programs passed to timed use literal field references.
# shellcheck disable=SC2016
set -eo pipefail
umask 077
saved_lc_set=${LC_ALL+x}; saved_lc=${LC_ALL-}
export LC_ALL=C
unset CDPATH timed_input optional_command invalid_command
usage() {
 cat <<'HELP'
compare-benchmarks.sh BEFORE.test AFTER.test --bench REGEXP [options]
 --count 10 --benchtime 1s --reverse
 --cpu N (one positive integer, run each CPU setting separately)
 --cwd DIR or --before-cwd DIR --after-cwd DIR
 --timeout 120s --total-timeout 30m --out NEW_DIR
 --expect NAME (repeatable) --strict (exact names)
 --require-metric UNIT (repeatable, replaces default ns/op)
 --same-work UNIT (repeatable, positive fixed work per case, e.g. rows/op)
 --arg=-key=value --input RELATIVE_FILE --allow-build KEY (repeatable)
 --policy RULES.json --benchstat
 Completed comparisons include manifest.json (formatVersion 1).
 Policy: Case, Unit, MinSamples and MaxValue (candidate ceiling)
 and/or MaxChange (requires Worse=higher or lower).
HELP
}
die(){ printf '%s\n' "$*" >&2; exit 2; }
count=10; benchtime=1s; limit=120s; total=30m; common=.; left=; right=; out=
bench=; cpu=; policy=; reverse=0; strict=0; stat=0
bins=(); expect=(); metrics=(); inputs=(); allow=(); args=(); same_work=()
while (($#)); do
 opt=$1; shift
 case "$opt" in
 -h|--help) usage; exit 0;;
 --strict) strict=1; continue;;
 --reverse) reverse=1; continue;;
 --benchstat) stat=1; continue;;
 --*=*) val=${opt#*=}; opt=${opt%%=*};;
 --*) (($#)) || die "missing value: $opt"; [[ $1 != --* ]] || die "missing value: $opt"; val=$1; shift;;
 -*) die "unknown option: $opt";;
 *) bins+=("$opt"); continue;;
 esac
 [[ -n $val && $val != *[[:cntrl:]]* ]] || die "invalid value: $opt"
 case $opt in
 --bench) bench=$val;; --count) count=$val;;
 --cpu)
  [[ -z $cpu && $val =~ ^[1-9][0-9]*$ ]] ||
   die "use one --cpu value (positive integer without leading zeros) per invocation to avoid mislabeled b.Loop results"
  cpu=$val;;
 --benchtime) benchtime=$val;; --timeout) limit=$val;; --total-timeout) total=$val;;
 --cwd) common=$val;; --before-cwd) left=$val;; --after-cwd) right=$val;;
 --policy) policy=$val;; --out) out=$val;;
 --expect) [[ $val == Benchmark* && $val != *[[:space:]]* ]] || die "expected a full benchmark name"; expect+=("$val");;
 --require-metric) [[ $val != *[[:space:]]* ]] || die "invalid metric unit"; metrics+=("$val");;
 --same-work) [[ $val != *[[:space:]]* ]] || die "invalid work unit"; same_work+=("$val");;
 --input) [[ $val != /* && /$val/ != */../* ]] || die "expected a local file"; for input in "${inputs[@]}";do [[ $input != "$val" ]] || die "duplicate input";done
  inputs+=("$val");;
 --allow-build) [[ $val != GOOS && $val != GOARCH && $val != Path ]] || die "immutable platform or path"; allow+=("$val");;
 --arg) val=${val/#--/-}
  [[ $val =~ ^-[a-zA-Z0-9_][a-zA-Z0-9_.-]*= && $val != -test.* ]] || die "use --arg=-key=value"; args+=("$val");;
 *) die "unknown option: $opt";;
 esac
done
[[ ${#bins[@]} == 2 && -n $bench && $count =~ ^[1-9][0-9]{0,8}$ ]] || die "expected two binaries, --bench and positive count; see --help"
(( !strict || ${#expect[@]} )) || die "--strict requires --expect"
(( ${#metrics[@]} )) || metrics=(ns/op)
seconds(){
 [[ $1 =~ ^[0-9.hmusn]+$ ]] || return 2
 awk -v s="$1" 'BEGIN{
  while(match(s,/^([0-9]+([.][0-9]*)?|[.][0-9]+)(ns|us|ms|s|m|h)/)){
    t=substr(s,1,RLENGTH);s=substr(s,RLENGTH+1);u=t;sub(/^[0-9.]+/,"",u)
    n+=t*(u=="h"?3600:u=="m"?60:u=="s"?1:u=="ms"?0.001:u=="us"?0.000001:0.000000001)
  }
  if(s!=""||n<0.000000001||n>9223372036)exit 2
  printf "%.9f",n
 }'
}
per=$(seconds "$limit") || die "invalid timeout"
budget=$(seconds "$total") || die "invalid total timeout"
fixed=
if [[ $benchtime == *x ]];then
 [[ $benchtime =~ ^[+]?0*([1-9][0-9]*)x$ ]] || die "invalid iteration count"
 fixed=${BASH_REMATCH[1]}
fi
dirs=("${left:-$common}" "${right:-$common}")
for i in 0 1; do
 [[ ${bins[i]} = /* ]] || bins[i]=$PWD/${bins[i]}
 [[ -f ${bins[i]} && -x ${bins[i]} ]] || die "missing executable: ${bins[i]}"
 dirs[i]=$(cd -- "${dirs[i]}" && pwd -P) || die "invalid cwd"
done
if [[ -n $out ]]; then mkdir -- "$out" || die "cannot create new output directory"; else out=$(mktemp -d); fi
out=$(cd -- "$out" && pwd -P)
echo "Results: $out" >&2
cd_start=$PWD
work=$out/.data

mkdir "$work"
names=(before after)
json=$(cat <<'AWK'
function q(v,  i,c,s){
 s="\""
 for(i=1;i<=length(v);i++){
  c=substr(v,i,1)
  if(c=="\""||c=="\\")s=s "\\"
  if(c in ctl)s=s ctl[c];else s=s c
 }
 return s "\""
}
BEGIN{for(zi=1;zi<32;zi++)ctl[sprintf("%c",zi)]=sprintf("\\u%04x",zi)}
AWK
)
quote(){ printf '%s\n' "$1" | awk "$json"'
 {v=v (NR>1?"\n":"") $0} END{print q(v)}'; }
array_json(){
 printf '['
 local sep="" x
 for x in "$@"; do printf '%s%s' "$sep" "$(quote "$x")";sep=,;done
 printf ']'
}
# Compare a-b with c by adding signed decimal digits, without an epsilon.
# Policy decisions use the original tokens, never the rounded display statistics.
decimal=$(cat <<'AWK'
function addDigits(x,sign,  dot,ep,p,i,n,k){
 x=x ""
 if(substr(x,1,1)=="-"){sign=-sign;x=substr(x,2)}
 sub(/^[+]/,"",x)
 ep=match(x,/[eE]/);p=0
 if(ep){p=substr(x,ep+1)+0;x=substr(x,1,ep-1)}
 dot=index(x,".")
 if(dot){p-=length(x)-dot;sub(/[.]/,"",x)}
 for(i=length(x);i>0;i--){
  n=substr(x,i,1)+0
  if(n){
   k=p+length(x)-i
   if(k<low)low=k
   if(k>high)high=k
   digits[k]+=sign*n
  }
 }
}
function exceeds(a,b,c,  k,v,carry,rem){
 for(k in digits)delete digits[k]
 low=10000;high=-10000
 addDigits(a,1);addDigits(b,-1);addDigits(c,-1)
 for(k=low;k<=high;k++){
  v=digits[k]+carry
  carry=int(v/10)
  if(v<10*carry)carry--
  if(v!=10*carry)rem=1
 }
 return carry>0||(carry==0&&rem)
}
function supported(x,   e,m){
 m=x "";e=match(m,/[eE]/)
 if(length(m)>512 || (e && (substr(m,e+1)+0>512 || substr(m,e+1)+0< -512)))return 0
 if(tolower(sprintf("%g",x+0))~/inf|nan/)return 0
 if(e)m=substr(m,1,e-1)
 return !(x+0==0 && m~/[1-9]/)
}
AWK
)

# With job control each background job has its own process group, even without a TTY.
set +m
active=; timer=; overall=; finished=0; ongoing=
timing_rows=()
kill_group(){
 [[ -n $1 ]] || return 0
 kill -KILL -- "-$1" 2>/dev/null || kill -KILL "$1" 2>/dev/null || :
}
stop_job(){
 [[ -n $1 ]] || return 0
 kill_group "$1"
 wait "$1" 2>/dev/null || :
}
finish(){
 local status=$1 code=$2 detail=$3 marker=FAILED
 stop_job "$active"; active=
 stop_job "$timer"; timer=
 if [[ -n $ongoing ]];then end_run "$code";fi
 [[ $status == INVALID || $status == ERROR ]] || marker=COMPLETE
 printf '{"status":"%s","detail":%s}\n' "$status" "$(quote "$detail")" > "$out/status.json"
 if [[ $marker == COMPLETE ]];then
  publish_manifest "$status" "$code"
 fi
 stop_job "$overall"; overall=
 printf '%s\n' "$detail" > "$out/$marker"
 printf '%s: %s\n' "$status" "$detail" >&2
 finished=1
 exit "$code"
}
# shellcheck disable=SC2329 # EXIT trap
cleanup(){
 local code=$?
 trap - EXIT INT TERM USR1 USR2
 stop_job "$active";stop_job "$timer";stop_job "$overall"
 if (( !finished ));then
  printf '{"status":"ERROR","detail":"command failed"}\n' >"$out/status.json"
  echo "Command failed ($code)" >"$out/FAILED";exit 1
 fi
}
trap cleanup EXIT
# Never enter another wait from a signal trap while Bash is already waiting.
# Stop every group first, including the overall watchdog.
# shellcheck disable=SC2329
interrupt(){
 trap '' INT TERM USR1 USR2
 kill_group "$overall"; kill_group "$timer"; kill_group "$active"
 overall=; timer=; active=
 if [[ -f $work/timer.failed ]];then finish ERROR 1 "watchdog failed";fi
 finish ERROR "$1" "$2"
}
trap 'interrupt 124 "total timeout"' USR1
trap 'interrupt 124 "process timeout"' USR2
trap 'interrupt 1 "interrupted"' INT TERM
watchdog(){
 local rc=0
 sleep "$1" || rc=$?
 # Cancellation may kill sleep before its supervising shell on macOS.
 if ((rc>=128));then return 0;fi
 if ((rc));then echo error >"$work/timer.failed";fi
 kill -"$2" "$$"
}
set -m
watchdog "$budget" USR1 & overall=$!
set +m
end_run(){
 local end elapsed
 end=$(date -u '+%Y-%m-%dT%H:%M:%SZ')
 elapsed=$(( $(date +%s) - started ))
 if [[ -s $work/duration ]];then
  read -r elapsed < "$work/duration" || :
 fi
 local row
 printf -v row '%s\t%s\t%s\t%s\t%s' "$ongoing" "$startUTC" "$end" "$elapsed" "$1"
 timing_rows+=("$row")
 printf '%s\n' "$row" >> "$out/timings.tsv"
 ongoing=
}
printf 'run\tstart_utc\tend_utc\telapsed_seconds\texit\n' > "$out/timings.tsv"
timed(){
 local dir=$1 stdout=$2 stderr=$3 rc=0
 shift 3
 set -m
 (cd -- "$dir" || exit 1
  if [[ -n $ongoing ]];then
   if [[ $saved_lc_set == x ]];then export LC_ALL="$saved_lc";else unset LC_ALL;fi
  fi
  exec "$@") <"${timed_input:-/dev/null}" >"$stdout" 2>"$stderr" & active=$!
 watchdog "$per" USR2 & timer=$!
 set +m
 if [[ -n $ongoing ]];then
  local TIMEFORMAT="%3R"
  { time wait "$active" 2>/dev/null; } 2>"$work/duration" || rc=$?
 else
  wait "$active" || rc=$?
 fi
 active=
 stop_job "$timer"; timer=
 if [[ -n $ongoing ]];then end_run "$rc";fi
 if ((rc!=0));then
  if ((rc==126 || rc==127 || rc>=128));then finish ERROR 1 "exit $rc; see $stderr";fi
  if [[ ${optional_command:-0} == 1 ]];then return 1;fi
  if [[ ${invalid_command:-0} == 1 ]];then finish INVALID 2 "invalid input; see $stderr";fi
  finish ERROR 1 "exit $rc; see $stderr"
 fi
}
flags=("-test.run=^$" "-test.bench=$bench" -test.benchmem -test.count=1 "-test.benchtime=$benchtime")
[[ -z $cpu ]] || flags+=("-test.cpu=$cpu")
flags+=("${args[@]}")
for m in "${metrics[@]}";do printf 'metric\t%s\n' "$m";done > "$work/checks"
for m in "${expect[@]}";do printf 'expect\t%s\n' "$m";done >> "$work/checks"
for m in "${same_work[@]}";do printf 'work\t%s\n' "$m";done >> "$work/checks"
for m in "${allow[@]}";do printf '%s\n' "$m";done > "$work/allow"
if command -v sha256sum >/dev/null;then hash=(sha256sum);else hash=(shasum -a 256);fi
digest(){
 [[ -f $1 ]] || finish INVALID 2 "not a regular file: $1"
 timed_input=$1 timed "$cd_start" "$work/hash" "$work/hash.err" "${hash[@]}"
 local h rest
 read -r h rest <"$work/hash"
 [[ $h =~ ^[0-9a-f]{64}$ && -n $rest ]] || finish ERROR 1 "invalid SHA-256 output"
 printf '%s\n' "$h"
}
# Record only public results. COMPLETE is written last and is the commit marker.
script=$0
[[ $script == /* ]] || script=$cd_start/$script
digest "$script" >"$work/script.sha"
hash_files(){
 local offset
 : >"$work/hashes"
 for ((offset=0;offset<${#files[@]};offset+=128));do
  timed "$out" "$work/batch" "$work/batch.err" "${hash[@]}" "${files[@]:offset:128}"
  cat "$work/batch" >>"$work/hashes"
 done
}
# Parse the generated JSON grammar without jq. Each file must contain one value.
validate_json(){
 invalid_command=1 timed "$cd_start" /dev/null "$work/json-check.err" awk '
 function fail(){print "invalid JSON: " file > "/dev/stderr";exit 2}
 function space(){sub(/^[ \t\r\n]+/,"",s)}
 function take(c){space();if(substr(s,1,1)!=c)return 0;s=substr(s,2);return 1}
 function stringToken(){
  space()
  if(!match(s,/^"([^"\\[:cntrl:]]|\\(["\\\/bfnrt]|u[0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f][0-9A-Fa-f]))*"/))fail()
  token=substr(s,1,RLENGTH);s=substr(s,RLENGTH+1)
 }
 function value(depth,   obj,last,id,key){
  if(depth>64)fail()
  space()
  if(substr(s,1,1)=="\""){stringToken();return}
  if(match(s,/^(true|false|null|-?(0|[1-9][0-9]*)([.][0-9]+)?([eE][+-]?[0-9]+)?)/)){s=substr(s,RLENGTH+1);return}
  obj=take("{");if(!obj&&!take("["))fail()
  last=obj?"}":"]";id=++serial
  if(take(last))return
  do{
   if(obj){stringToken();key=id SUBSEP token;if(seen[key]++)fail();if(!take(":"))fail()}
   value(depth+1)
  }while(take(","))
  if(!take(last))fail()
 }
 BEGIN{
  for(i=1;i<ARGC;i++){
   file=ARGV[i];s=""
   while((readrc=getline line <file)>0)s=s line "\n"
   if(readrc<0)fail()
   close(file);value(0);space();if(length(s))fail()
  }
  exit
 }' "$@"
}
publish_manifest(){
 local state=$1 rc=$2 file i label name
 local -a files
 files=(environment.json cases.json before.txt after.txt timings.tsv summary.json status.json)
 if [[ -n $policy ]];then files+=(policy.json policy-results.json);fi
 if ((stat));then files+=(benchstat.txt benchstat.stderr);fi
 for ((i=1;i<=count;i++));do
  for label in before after;do
   printf -v name '%s-%03d' "$label" "$i"
   files+=("$name.log" "$name.stderr")
  done
 done
 digest "$script" >"$work/script.final"
 cmp -s "$work/script.sha" "$work/script.final" || finish INVALID 2 "runner changed"
 for file in "${files[@]}";do
  [[ -f $out/$file && ! -L $out/$file ]] || finish ERROR 1 "missing artifact: $file"
 done
 [[ ! -e $out/manifest.json && ! -e $out/COMPLETE && ! -e $out/FAILED ]] || finish ERROR 1 "unexpected result marker"
 printf '%s\n' "${files[@]}" >"$work/planned"
 digest "$out/environment.json" >"$work/current-env.sha"
 cmp -s "$work/environment.sha" "$work/current-env.sha" || finish INVALID 2 "changed environment"
 cmp -s "$work/cases.json" "$out/cases.json" || finish INVALID 2 "changed case list"
 hash_files
 grep -E ' (before|after)-[0-9]+[.](log|stderr)$' "$work/hashes" >"$work/actual-logs"
 checked_sort "$work/logs" "$work/initial-logs"
 checked_sort "$work/actual-logs" "$work/final-logs"
 cmp -s "$work/initial-logs" "$work/final-logs" || finish INVALID 2 "changed run logs"
 timed "$cd_start" "$work/manifest.tmp" "$work/manifest.err" awk -v state="$state" -v rc="$rc" \
  -v script="$(<"$work/script.sha")" -v count="$count" '
  FILENAME==ARGV[1]{planned[++n]=$0;next}
  {if(NF!=2 || $2!=planned[FNR] || length($1)!=64 || $1~/[^0-9a-f]/)exit 1
   hashes[++m]=$1}
  END{
   if(n!=m || !n)exit 1
   printf "{\"formatVersion\":1,\"scriptSHA256\":\"%s\",\"status\":\"%s\",\"exitCode\":%d,\"pairs\":%d,\"runs\":%d,",script,state,rc,count,count*2
   printf "\"expected\":["
   for(i=1;i<=n;i++)printf "%s\"%s\"",(i>1)?",":"",planned[i]
   printf "],\"artifacts\":{"
   for(i=1;i<=n;i++)printf "%s\"%s\":\"%s\"",(i>1)?",":"",planned[i],hashes[i]
   print "}}"
  }' "$work/planned" "$work/hashes"
 [[ -s $work/manifest.tmp ]] || finish ERROR 1 "empty manifest"
 validate_json "$out/environment.json" "$out/summary.json" "$out/cases.json" "$out/status.json" "$work/manifest.tmp"
 if [[ -n $policy ]];then validate_json "$out/policy-results.json";fi
 mv "$work/manifest.tmp" "$out/manifest.json"
}
snapshot(){
 local idx=$1 f
 digest "${bins[idx]}"
 for f in "${inputs[@]}";do digest "${dirs[idx]}/$f";done
}
verify(){
 snapshot "$1" >"$work/current"
 cmp -s "$work/current" "$work/$1.sha" || finish INVALID 2 "binary or inputs changed"
}
# A successful sort must preserve every input row, including duplicates.
checked_sort(){
 local src=$1 dest=$2
 timed "$cd_start" "$dest" "$work/sort.err" sort "$src"
 invalid_command=1 timed "$cd_start" /dev/null "$work/sort-check.err" awk '
  FILENAME==ARGV[1]{rows[$0]++;next}
  {if(--rows[$0]<0 || (FNR>1 && ("x" prev)>("x" $0)))bad=1;prev=$0}
  END{for(k in rows)if(rows[k])bad=1;if(bad)exit 2}' "$src" "$dest"
}
policy_eval(){
 BENCH_COMPARE_WORK="$work" invalid_command=1 timed "$cd_start" "$work/verdict" "$work/policy.err" awk -v pairs="$count" -v validate="$1" "$json$decimal"'
function reject(reason){print "policy: " reason > "/dev/stderr";exit 2}
function ws(){sub(/^[ \t\r\n]+/,"",src)}
function take(c){
 ws()
 if(substr(src,1,1)!=c)return 0
 src=substr(src,2);return 1
}
function need(c){if(!take(c))reject("expected " c)}
function number(  s){
 ws()
 if(!match(src,/^-?(0|[1-9][0-9]*)([.][0-9]+)?([eE][+-]?[0-9]+)?/))reject("expected number")
 s=substr(src,1,RLENGTH);src=substr(src,RLENGTH+1)
 if(!supported(s))reject("number overflow")
 return s
}
function hex4(  i,n,p){
 for(i=1;i<=4;i++){
  p=index("0123456789abcdef",tolower(substr(src,i,1)))
  if(!p||length(src)<4)reject("bad unicode")
  n=n*16+p-1
 }
 src=substr(src,5);return n
}
function utf8(n,  low){
 if(n>=55296&&n<=56319){
  if(substr(src,1,2)!="\\u")reject("bad surrogate")
  src=substr(src,3);low=hex4()
  if(low<56320||low>57343)reject("bad surrogate")
  n=65536+1024*(n-55296)+low-56320
 }
 if(n<32||(n>=56320&&n<=57343))reject("invalid character")
 if(n<128)return sprintf("%c",n)
 if(n<2048)return sprintf("%c%c",192+int(n/64),128+n%64)
 if(n<65536)return sprintf("%c%c%c",224+int(n/4096),128+int(n/64)%64,128+n%64)
 return sprintf("%c%c%c%c",240+int(n/262144),128+int(n/4096)%64,128+int(n/64)%64,128+n%64)
}
function str(  s,c){
 need("\"")
 while(length(src)){
  c=substr(src,1,1);src=substr(src,2)
  if(c=="\"")return s
  if(c=="\\"){
   c=substr(src,1,1);src=substr(src,2)
   if(c=="u")c=utf8(hex4())
   else if(c!="\""&&c!="/"&&c!="\\")reject("invalid escape")
  }
  if(c~/[[:cntrl:]]/)reject("control character")
  s=s c
 }
 reject("unterminated string")
}
function rule(  i,k,key,lo,hi,tmp){
 for(i in r)delete r[i]
 need("{")
 do{
  k=str();need(":")
  if(k in r)reject("duplicate key " k)
  if(k=="Case"||k=="Unit"||k=="Worse")r[k]=str()
  else if(k=="MinSamples"||k=="MaxChange"||k=="MaxValue")r[k]=number()
  else reject("unknown key " k)
 }while(take(","))
 need("}")
 if(r["MinSamples"]!~/^[0-9]+$/||r["MinSamples"]+0<2)reject("invalid MinSamples")
 if(!("MaxChange" in r)&&!("MaxValue" in r))reject("missing limit")
 if("MaxChange" in r){
  if(r["MaxChange"]+0<0)reject("negative MaxChange")
  if(r["Worse"]!="higher"&&r["Worse"]!="lower")reject("direction")
 }
 if("MaxValue" in r){
  if(r["MaxValue"]+0<0)reject("negative MaxValue")
  if(("Worse" in r)&&r["Worse"]!="higher")reject("MaxValue is an upper bound")
 }
 if(r["Case"]!~/^Benchmark[^[:space:]]*$/||r["Unit"]==""||r["Unit"]~/[[:space:]]/)reject("invalid Case or Unit")
 if(validate)return
 key=r["Case"] SUBSEP r["Unit"]
 if(!(key in amin))reject("missing target " r["Case"] " " r["Unit"])
 short=(pairs+0<r["MinSamples"]+0)
 if("MaxValue" in r){
  result=short?"INCONCLUSIVE":(exceeds(amax[key],0,r["MaxValue"])?"REGRESSION":"PASS")
  if(result=="REGRESSION")print r["Case"],r["Unit"],"candidate max",amax[key],"> MaxValue",r["MaxValue"] > "/dev/stderr"
  record(key,"MaxValue",result,short?"insufficient_samples":(result=="REGRESSION"?"absolute_limit":"within_limit"))
 }
 if("MaxChange" in r){
  if(r["Worse"]=="lower"){
   beyond=exceeds(bmin[key],amax[key],r["MaxChange"])
   overlap=exceeds(bmax[key],amin[key],r["MaxChange"])
  }else{
   beyond=exceeds(amin[key],bmax[key],r["MaxChange"])
   overlap=exceeds(amax[key],bmin[key],r["MaxChange"])
  }
  result=short?"INCONCLUSIVE":(beyond?"REGRESSION":(overlap?"INCONCLUSIVE":"PASS"))
  record(key,"MaxChange",result,short?"insufficient_samples":(beyond?"change_limit":(overlap?"overlap":"within_limit")))
 }
}
function record(key,kind,status,reason){
 if(status=="REGRESSION")regression=1
 if(status=="INCONCLUSIVE")unsure=1
 printf "%s{\"Rule\":%d,\"Case\":%s,\"Unit\":%s,\"Check\":%s,\"Limit\":%s,\"Worse\":%s,",sep,ruleNo,q(r["Case"]),q(r["Unit"]),q(kind),r[kind],q(kind=="MaxValue"?"higher":r["Worse"]) > report
 printf "\"Samples\":%d,\"MinSamples\":%s,\"BeforeMin\":%s,\"BeforeMax\":%s,\"AfterMin\":%s,\"AfterMax\":%s,",pairs,r["MinSamples"],bmin[key],bmax[key],amin[key],amax[key] > report
 printf "\"Status\":%s,\"Reason\":%s}",q(status),q(reason) > report
 sep=",\n"
}
FILENAME!=ARGV[ARGC-1]{bmin[$1,$2]=$3;bmax[$1,$2]=$4;amin[$1,$2]=$5;amax[$1,$2]=$6;next}
{src=src $0 "\n"}
END{
 report=ENVIRON["BENCH_COMPARE_WORK"] "/rules.tmp"
 if(!validate)print "[" > report
 need("[");do{ruleNo++;rule()}while(take(","));need("]");ws()
 if(length(src))reject("trailing data")
 if(!validate){
  print "]" > report
  if(close(report)!=0)reject("cannot store rule results")
  print (regression?"REGRESSION":unsure?"INCONCLUSIVE":"PASS")
 }
}
' "$2" "$out/policy.json"
}
check_policy(){
 [[ -n $policy ]] || return 0
 for file in "$policy" "$out/policy.json";do
  digest "$file" > "$work/policy.check"
  [[ $(<"$work/policy.check") == "$policy_sha" ]] || finish INVALID 2 "policy changed during comparison"
 done
}
policy_sha=
if [[ -n $policy ]];then
 [[ -f $policy ]] || finish INVALID 2 "missing policy"
 digest "$policy" > "$work/policy.hash"
 policy_sha=$(<"$work/policy.hash")
 cp -- "$policy" "$out/policy.json"
 check_policy
 policy_eval 1 /dev/null
fi
command -v go >/dev/null || finish ERROR 1 'go is needed for go version -m'
timed "$cd_start" "$work/runtime" "$work/runtime.err" go version
for i in 0 1; do
 snapshot "$i" > "$work/$i.sha"
 tail -n +2 "$work/$i.sha" > "$work/$i.inputs"
 timed "$cd_start" "$work/$i.build" "$work/$i.err" go version -m "${bins[i]}"
 invalid_command=1 timed "$cd_start" "$work/settings.raw" "$work/build-parse.err" awk -F '\t' 'FILENAME==ARGV[1]{skip[$0]=1;next}
 FNR==1{sub(/^.*: /,"");if(!skip["GoVersion"])print "GoVersion",$0;next}
 $2=="path"{print "Path",$3;ok=1}
 $2=="build"{k=$3;sub(/=.*/,"",k);if(k!~/^vcs([.]|$)/&&!skip[k])print $3}
 $2=="dep"&&!skip["deps"]{dep=$0;print dep;next}
 $2=="=>"&&!skip["deps"]{if(dep=="")exit 2;print dep "\t" $0;dep="";next}
 {dep=""}
 END{if(!ok)exit 2}' "$work/allow" "$work/$i.build"
 checked_sort "$work/settings.raw" "$work/$i.settings"
 if optional_command=1 timed "$cd_start" "$work/build-json" "$work/json.err" go version -m -json "${bins[i]}";then
  timedjson=$(<"$work/build-json")
  [[ $timedjson == "{"*"}" ]] || finish INVALID 2 "invalid Go metadata"
 else
  timed "$cd_start" "$work/build-fallback" "$work/json-fallback.err" awk "$json"'
   FNR==1{sub(/^.*: /,"");ver=$0}
   {text=text $0 "\n"}
   $1=="path"{path=$2}
   END{print "{\"GoVersion\":" q(ver) ",\"Path\":" q(path) ",\"Raw\":" q(text) "}"}' "$work/$i.build"
  timedjson=$(<"$work/build-fallback")
 fi
 printf '%s\n' "$timedjson" > "$work/$i.json"
done

order=(0 1)
((!reverse)) || order=(1 0)
{
 printf '{"policySHA256":%s,"locale":%s,' "$(quote "$policy_sha")" "$(quote "$saved_lc")"
 printf '"utc":"%s","host":{' "$(date -u '+%Y-%m-%dT%H:%M:%SZ')"
 printf '"runtime":%s,"os":%s,"arch":%s,"logicalCPU":%s' "$(quote "$(<"$work/runtime")")" "$(quote "$(uname -s)")" "$(quote "$(uname -m)")" "$(quote "$(getconf _NPROCESSORS_ONLN 2>/dev/null || echo unknown)")"
 printf ',"LC_ALL_set":%s' "$([[ $saved_lc_set == x ]] && echo true || echo false)"
 for k in GODEBUG LANG LC_CTYPE LC_COLLATE LC_TIME LC_NUMERIC LC_MESSAGES LC_MONETARY LC_PAPER LC_NAME LC_ADDRESS LC_TELEPHONE LC_MEASUREMENT LC_IDENTIFICATION GOMAXPROCS GOMEMLIMIT GOGC GOEXPERIMENT GOAMD64 GOARM64 CGO_ENABLED;do
  [[ -z ${!k+x} ]] || printf ',"%s":%s' "$k" "$(quote "${!k}")"
 done
 if [[ -r /proc/self/cgroup ]];then
  rel=$(sed -n 's/^0:://p' /proc/self/cgroup)
  if [[ $rel == /* && $rel != *..* ]];then
   for k in cpu.max cpuset.cpus.effective memory.max;do
    f=/sys/fs/cgroup$rel/$k
    [[ ! -r $f ]] || printf ',"%s":%s' "$k" "$(quote "$(<"$f")")"
   done
  fi
 fi
 printf '}'
 for i in 0 1;do
  printf ',"%s":{"Path":%s,"Dir":%s,"SHA256":"%s","Build":' "${names[i]}" "$(quote "${bins[i]}")" "$(quote "${dirs[i]}")" "$(head -n1 "$work/$i.sha")"
  cat "$work/$i.json"
  printf ',"Inputs":{'
  j=0
  while read -r h;do
   ((j==0)) || printf ','
   printf '%s:"%s"' "$(quote "${inputs[j]}")" "$h";j=$((j+1))
  done <"$work/$i.inputs"
  printf '}}'
 done
 printf ',"order":%s,"flags":%s,"count":%s,"perRun":"%s","total":"%s"' "$(array_json "${names[order[0]]}" "${names[order[1]]}")" "$(array_json "${flags[@]}")" "$count" "$limit" "$total"
 printf ',"sameWork":%s' "$(array_json "${same_work[@]}")"
 printf ',"expect":%s,"metrics":%s,"allowed":%s,"strict":%s,"benchstat":%s}\n' "$(array_json "${expect[@]}")" "$(array_json "${metrics[@]}")" "$(array_json "${allow[@]}")" "$([[ $strict == 1 ]] && echo true || echo false)" "$([[ $stat == 1 ]] && echo true || echo false)"
} > "$out/environment.json"
digest "$out/environment.json" >"$work/environment.sha"
for k in inputs settings;do
 cmp -s "$work/0.$k" "$work/1.$k" || finish INVALID 2 "different $k; see environment.json"
done
if cmp -s "$work/0.sha" "$work/1.sha";then echo 'Note: identical binaries (A/A control)' >&2;fi
# Use the first recorded stdout as the reference. Its hash is verified at publication.
first_log=/dev/null
# Convert a Go test stream to canonical headers and one record per name/unit.
parse_run(){
 invalid_command=1 timed "$cd_start" "$work/rows.raw" "$work/parse.err" awk -v fixed="$fixed" -v OFS='\t' -v strict="$strict" "$decimal"'
 function fail(msg){print msg > "/dev/stderr"; failed=1;exit 2}
 FILENAME==ARGV[1]{
  split($0,fields,"\t")
  if(fields[1]=="expect")expected[fields[2]]=1;else required[fields[2]]=1
  if(fields[1]=="work")same[fields[2]]=1
  next
 }
 FILENAME==ARGV[2]{
  if(/^Benchmark/)for(i=3;i<=NF;i+=2)if($(i+1) in same)first[$1,$(i+1)]=$i
  next
 }
 FILENAME==ARGV[3]{
  if(/testing: Benchmark[^[:space:]]* left GOMAXPROCS set to [0-9]+$/)fail("benchmark changed GOMAXPROCS; see stderr")
  next
 }
 /^PASS$/ {if(passed)fail("duplicate PASS");passed=1;next}
 /^FAIL$|^--- FAIL:/ {fail("test failed")}
 /^(goos|goarch|pkg|cpu):/ && !/^(goos|goarch|pkg|cpu): /{fail("malformed benchmark header: " $0)}
 /^[a-z][^[:space:]]*:([[:space:]]|$)/{
  if($0~/[[:cntrl:]]/)fail("control character in header")
  key=$1;val=substr($0,length(key)+2)
  if(val!~/[^[:space:]]/)fail("empty benchmark header: " key)
  if(key in header && header[key]!=val)fail("header changed")
  header[key]=val;next
 }
 /^Benchmark/{
  if(NF<4 || NF%2 || $2!~/^[0-9]+$/ || $2+0<=0)fail("malformed benchmark row: " $0)
  if(passed)fail("benchmark after PASS")
  if(fixed!="" && ("x" $2)!=("x" fixed))fail("unexpected iteration count")
  if($1 in seen)fail("duplicate: " $1)
  if(strict && !($1 in expected))fail("unexpected: " $1)
  seen[$1]=1
  for(i=3;i<=NF;i+=2){
    n=$i;unit=$(i+1)
    if(unit~/[[:cntrl:]]/||$1~/[[:cntrl:]]/)fail("control character in record")
    if(n!~/^-?(0|[1-9][0-9]*)([.][0-9]+)?([eE][+-]?[0-9]+)?$/ || !supported(n))fail("invalid value: " n)
    if(n+0<0 && (unit=="ns/op"||unit=="B/op"||unit=="allocs/op"||unit=="MB/s"))fail("negative standard metric: " unit)
    if(($1,unit) in metric)fail("duplicate unit: " unit)
    if(unit in same){
      if(n+0<=0)fail("nonpositive work: " $1 " " unit " " n)
      if(ARGV[2]!="/dev/null"){
        if(!(($1,unit) in first))fail("missing reference work: " $1 " " unit)
        prior=first[$1,unit]
        if(exceeds(n,prior,0)||exceeds(prior,n,0))fail("work changed: " $1 " " unit " " prior " -> " n)
      }
    }
    metric[$1,unit]=1
    print "V",$1,unit,n,$2
  }
  for(u in required)if(!(($1,u) in metric))fail("missing metric: " u " in " $1)
 }
 END{
  if(failed)exit 2
  if(!passed||!lengthSeen())fail("missing PASS or no benchmarks")
  if(header["pkg:"]!~/[^[:space:]]/||header["goos:"]!~/[^[:space:]]/||header["goarch:"]!~/[^[:space:]]/)fail("missing platform or package")
  for(k in expected)if(!(k in seen))fail("missing case: " k)
  for(k in header)print "H",k,header[k]
 }
 function lengthSeen(  x){for(x in seen)return 1;return 0}
 ' "$work/checks" "$first_log" "$2" "$1"
 checked_sort "$work/rows.raw" "$work/rows"
}
for ((round=1;round<=count;round++));do
 for i in "${order[@]}";do
  label=${names[i]}
  printf -v prefix '%s-%03d' "$label" "$round"
  verify "$i"
  echo "$prefix" >&2
  : > "$work/duration"
  started=$(date +%s); startUTC=$(date -u '+%Y-%m-%dT%H:%M:%SZ'); ongoing=$prefix
  timed "${dirs[i]}" "$out/$prefix.log" "$out/$prefix.stderr" "${bins[i]}" "${flags[@]}"
  verify "$i"
  check_policy
  timed "$out" "$work/loghash" "$work/loghash.err" "${hash[@]}" "$prefix.log" "$prefix.stderr"
  cat "$work/loghash" >>"$work/logs"
  parse_run "$out/$prefix.log" "$out/$prefix.stderr"
  cut -f1-3 "$work/rows" > "$work/schema"
  if [[ ! -e $work/base ]];then
   cp "$work/schema" "$work/base"
   if ((${#same_work[@]}));then first_log="$out/$prefix.log";fi
  fi
  cmp -s "$work/base" "$work/schema" || finish INVALID 2 "changed header, cases or metrics: $prefix"
  timed "$cd_start" "$work/part" "$work/values.err" awk -F '\t' -v side="$i" '$1=="V"{print $2,$3,side,$4}' OFS='\t' "$work/rows"
  cat "$work/part" >> "$work/values"
  timed "$cd_start" "$work/part" "$work/normalize.err" awk -F '\t' -v first="$round" '
    $1=="H" && first==1 {print $2,$3}
    $1=="V" {
     if(prev!=$2){if(prev!="")print "";printf "%s\t%s",$2,$5;prev=$2}
     printf "\t%s %s",$4,$3
    }
    END{print ""}' "$work/rows"
  cat "$work/part" >> "$work/$label.txt"
 done
done
for i in 0 1;do
 verify "$i"
 cp "$work/${names[i]}.txt" "$out/${names[i]}.txt"
done
timed "$cd_start" "$work/cases.json" "$work/cases.err" awk "$json"'
 BEGIN{printf "["}
 $1=="V" && !seen[$2]++{printf "%s%s",sep,q($2);sep=","}
 END{print "]"}' "$work/base"
cp "$work/cases.json" "$out/cases.json"
for row in "${timing_rows[@]}";do
 prefix=${row%%$'\t'*}
 [[ -f $out/$prefix.log ]] || finish ERROR 1 "missing run log: $prefix"
done
# Reconcile normalized output with the original stdout of each run, including N.
# Keep one run in memory and read the normalized streams in their recorded order.
BENCH_COMPARE_WORK="$work" invalid_command=1 timed "$cd_start" /dev/null "$work/reconcile.err" awk '
 function bad(){print "inconsistent run " run > "/dev/stderr";exit 2}
 NR==1{next}
 {
  run=$1;side=run;sub(/-[0-9]+$/,"",side)
  root=ENVIRON["BENCH_COMPARE_WORK"] "/../"
  file=root run ".log"; norm=root side ".txt"
  count=0
  while((r=getline row <file)>0){
   if(row!~/^Benchmark/)continue
   n=split(row,f," ");count++
   if(f[1] in iterations)bad()
   iterations[f[1]]=f[2]
   for(i=3;i<=n;i+=2)values[f[1],f[i+1]]=f[i]
  }
  close(file)
  if(r<0||!count)bad()
  while(count>0){
   if((getline row <norm)<=0)bad()
   if(row!~/^Benchmark/){if(started[side])bad();continue}
   started[side]=1
   n=split(row,f," ")
   if(("x" iterations[f[1]])!=("x" f[2]))bad()
   delete iterations[f[1]]
   for(i=3;i<=n;i+=2){
    if(("x" values[f[1],f[i+1]])!=("x" f[i]))bad()
    delete values[f[1],f[i+1]]
   }
   count--
  }
  for(k in values)bad()
 }
 END{for(side in started){norm=root side ".txt";if((getline row <norm)!=0)exit 2;close(norm)}}' "$out/timings.tsv"
# Check both content and cardinality. A failed sort must not feed a partial report.
timed "$cd_start" "$work/sorted" "$work/sort.err" sort "$work/values"
invalid_command=1 timed "$cd_start" /dev/null "$work/validate.err" awk -F '\t' -v pairs="$count" '
 FILENAME==ARGV[1]{
  if($1=="V"){expected[$2,$3,0]=pairs;expected[$2,$3,1]=pairs}
  next
 }
 FILENAME==ARGV[2]{raw[$0]++;next}
 FILENAME==ARGV[3]||FILENAME==ARGV[4]{
  if($1~/^Benchmark/){
   side=(FILENAME==ARGV[3]?0:1)
   for(i=3;i<=NF;i++){
    if(split($i,m," ")!=2)bad=1
    original[$1 FS m[2] FS side FS m[1]]++
   }
  }
  next
 }
 {if(NF!=4 || --original[$0]<0 || --raw[$0]<0 || --expected[$1,$2,$3]<0)bad=1}
 END{
  for(k in expected)if(expected[k]!=0)bad=1
  for(k in original)if(original[k]!=0)bad=1
  for(k in raw)if(raw[k]!=0)bad=1
  if(bad)exit 2
 }' "$work/base" "$work/values" "$out/before.txt" "$out/after.txt" "$work/sorted"
BENCH_COMPARE_WORK="$work" invalid_command=1 timed "$cd_start" "$work/summary.json" "$work/summary.err" awk "$json$decimal"'
 function mergeSort(side,left,right,   mid,i,j,k){
  if(left>=right)return
  mid=int((left+right)/2)
  mergeSort(side,left,mid);mergeSort(side,mid+1,right)
  i=left;j=mid+1
  for(k=left;k<=right;k++){
   if(i>mid || (j<=right && (v[side,i]+0>v[side,j]+0 ||
     (v[side,i]+0==v[side,j]+0 && exceeds(v[side,i],v[side,j],0)))))tmp[k]=v[side,j++]
   else tmp[k]=v[side,i++]
  }
  for(k=left;k<=right;k++)v[side,k]=tmp[k]
 }
 function stats(side,  n,a,b){
  n=cnt[side];if(n!=pairs){failed=1;exit 2}
  mergeSort(side,1,n)
  a=v[side,int((n+1)/2)]+0;b=v[side,int(n/2)+1]+0
  if(n%2 || a==b)med[side]=a
  else if(a>8e307 || b< -8e307)med[side]=a/2+b/2
  else med[side]=(a+b)/2
  if(med[side]<a || med[side]>b){failed=1;exit 2}
  return sprintf("{\"N\":%d,\"Min\":%.17g,\"Median\":%.17g,\"Max\":%.17g}",n,v[side,1],med[side],v[side,n])
 }
 function emit(  a,b,d,p){
  if(name=="")return
  a=stats(0);b=stats(1);d=med[1]-med[0]
  p=med[0]>0?sprintf("%.17g",100*(d/med[0])):"null"
  if(tolower(sprintf("%g",d) p)~/inf|nan/){failed=1;exit 2}
  printf "%s{\"Case\":%s,\"Unit\":%s,\"Before\":%s,\"After\":%s,\"Delta\":%.17g,\"Percent\":%s}",sep,q(name),q(unit),a,b,d,p
  sep=",\n"
  printf "%s\t%s\t%s\t%s\t%s\t%s\n",name,unit,v[0,1],v[0,pairs],v[1,1],v[1,pairs] > ranges
  printf "%s %s n=%d median [min,max]: %g [%g,%g] -> %g [%g,%g] delta=%g",name,unit,pairs,med[0],v[0,1],v[0,pairs],med[1],v[1,1],v[1,pairs],d > report
  if(p!="null")printf " (%+.2f%%)",p > report
  print "" > report
 }
 BEGIN{printf "[";ranges=ENVIRON["BENCH_COMPARE_WORK"] "/ranges";report=ENVIRON["BENCH_COMPARE_WORK"] "/report"}
 # A metric unit is a string even when awk recognizes it as a number.
 name!=$1||("x" unit)!=("x" $2){emit();name=$1;unit=$2;cnt[0]=cnt[1]=0}
 {side=$3+0;cnt[side]++;v[side,cnt[side]]=$4}
 END{if(failed)exit 2;emit();print "]"}
' pairs="$count" "$work/sorted"
timed "$cd_start" "$work/expected" "$work/expected.err" awk -F '\t' '$1=="V"{print $2 "\t" $3}' "$work/base"
cut -f1,2 "$work/ranges" > "$work/actual"
cmp -s "$work/expected" "$work/actual" || finish INVALID 2 "summary does not match schema"
[[ -s $work/summary.json && ! -d $out/summary.json ]] || finish ERROR 1 "cannot publish summary"
mv "$work/summary.json" "$out/summary.json"
cat "$work/report"
{
 printf 'run\tstart_utc\tend_utc\telapsed_seconds\texit\n'
 printf '%s\n' "${timing_rows[@]}"
} >"$work/expected-times"
cmp -s "$work/expected-times" "$out/timings.tsv" || finish INVALID 2 "changed timings"
[[ ${#timing_rows[@]} == $((2*count)) ]] || finish INVALID 2 "missing timings"
verdict=NONE
files=(before.txt after.txt summary.json environment.json timings.tsv cases.json .data/ranges)
if [[ -n $policy ]];then
 check_policy
 policy_eval 0 "$work/ranges"
 cat "$work/policy.err" >&2
 verdict=$(<"$work/verdict")
 check_policy
 [[ -s $work/rules.tmp && ! -d $out/policy-results.json ]] || finish ERROR 1 "missing rule results"
 mv "$work/rules.tmp" "$out/policy-results.json"
 files+=(policy.json policy-results.json)
fi
if ((stat));then
 hash_files
 cp "$work/hashes" "$work/initial-reports"
 tool=$(command -v benchstat) || finish ERROR 1 "benchstat unavailable"
 timed "$out" "$out/benchstat.txt" "$out/benchstat.stderr" "$tool" before.txt after.txt
 hash_files
 cmp -s "$work/hashes" "$work/initial-reports" || finish INVALID 2 "changed reports"
 check_policy
 grep -q '[^[:space:]]' "$out/benchstat.txt" || finish INVALID 2 "empty benchstat report"
fi
[[ -n $policy ]] || finish INCONCLUSIVE 0 "Validated samples; no policy requested"
case $verdict in
 PASS) finish PASS 0 "Observed ranges meet explicit policy";;
 REGRESSION) finish REGRESSION 3 "Observed ranges exceed policy";;
 INCONCLUSIVE) finish INCONCLUSIVE 4 "Insufficient samples or overlapping ranges";;
 *) finish ERROR 1 "policy evaluation failed";;
esac
