#!/bin/bash
set -euo pipefail
unset CDPATH
usage(){
 cat <<'HELP'
bash install.sh [--all | --shared | --claude | --dir SKILLS_DIR] [--project ROOT]
  --all       Install to .agents/skills and .claude/skills (default)
  --shared    Install to .agents/skills
  --claude    Install to .claude/skills
  --dir       Custom parent directory for skills
  --project   Use an existing project root instead of the home directory
Existing installations are never overwritten.
HELP
}
fail(){ printf '%s\n' "$*" >&2; exit 2; }
src=$(cd "$(dirname "$0")/go-performance" && pwd -P)
[[ -r $src/SKILL.md && -r $src/scripts/compare-benchmarks.sh && -d $src/references ]] || fail 'Incomplete package'
mode='' project='' custom=''
while (( $# )); do
 case "$1" in
  -h|--help) usage; exit 0;;
  --project) [[ -z $project && $# -ge 2 && -n $2 && $2 != --* && -d $2 ]] || fail 'Expected an existing project root';project=$2;shift;;
  --all|--shared|--claude|--dir)
   [[ -z $mode ]] || fail 'Choose one destination mode'
   mode=$1
   if [[ $mode == --dir ]];then
    [[ $# -ge 2 && -n $2 && $2 != --* ]] || fail 'Expected a skills directory'
    custom=$2;shift
   fi;;
  *) fail "Unknown option: $1";;
 esac
 shift
done
if [[ -n $custom ]];then
 [[ -z $project ]] || fail 'Use --dir without --project'
 [[ $custom == /* ]] || custom=$PWD/$custom
 roots=("$custom")
else
 root=$(cd -- "${project:-${HOME:?}}" && pwd -P)
 case ${mode:---all} in
  --shared) roots=("$root/.agents/skills");;
  --claude) roots=("$root/.claude/skills");;
  --all) roots=("$root/.agents/skills" "$root/.claude/skills");;
 esac
fi
for parent in "${roots[@]}";do
 [[ $parent/ != "$src/"* ]] || fail "Destination inside source"
 dest=$parent/go-performance
 if [[ -e $dest || -L $dest ]];then
  if [[ ! -d $dest ]] || ! diff -qr "$src" "$dest" >/dev/null;then fail "Existing installation differs: $dest";fi
 fi
done
for parent in "${roots[@]}";do
 dest=$parent/go-performance
 if [[ ! -d $dest ]];then
  mkdir -p "$parent"
  parent=$(cd -- "$parent" && pwd -P)
  [[ $parent/ != "$src/"* ]] || fail 'Destination inside source'
  mkdir "$dest"
  cp -R "$src/." "$dest/"
 fi
 diff -qr "$src" "$dest"
 printf '%s\n' "$dest/SKILL.md"
done
