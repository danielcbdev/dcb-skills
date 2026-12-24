#!/bin/sh
# Print what a study of this project needs to know, without writing in the project.
# Usage: scan.sh ROOT
# Output: KEY=VALUE lines (skills/dcb-learn/references/formats.md). Files that match a secret path
# are listed by name and never opened.
# Exit: 0 done; 1 invalid root or policy, or a Git failure; 2 usage; 3 nothing to study (no tracked
# file); 4 a Git operation is in progress.
set -eu

case $0 in */*) script_dir=${0%/*} ;; *) script_dir=. ;; esac
DCB_LIB=$(CDPATH='' cd -- "$script_dir/lib" && pwd -P) || exit 1
# shellcheck source=lib/common.sh
# shellcheck disable=SC1091
. "$DCB_LIB/common.sh"
# shellcheck source=lib/policy.sh
# shellcheck disable=SC1091
. "$DCB_LIB/policy.sh"
# shellcheck source=lib/git-ops.sh
# shellcheck disable=SC1091
. "$DCB_LIB/git-ops.sh"
# shellcheck source=lib/secret-paths.sh
# shellcheck disable=SC1091
. "$DCB_LIB/secret-paths.sh"
# shellcheck source=lib/learn.sh
# shellcheck disable=SC1091
. "$DCB_LIB/learn.sh"

[ "$#" -eq 1 ] || dcb_die 'scan: usage: scan.sh ROOT' 2
dcb_learn_open "$1" scan
root=$DCB_GIT_ROOT

# --- secret paths ---------------------------------------------------------------------------------
policy=docs/ai/policy.conf
if [ -L "$root/$policy" ] || [ -e "$root/$policy" ]; then
  for part in docs docs/ai "$policy"; do
    [ ! -L "$root/$part" ] || dcb_die "scan: $part is a symlink"
  done
  [ -f "$root/$policy" ] || dcb_die "scan: $policy is not a regular file"
  dcb_policy_validate "$root/$policy" || dcb_die "scan: invalid $policy: fix it before the study"
  secret_source=policy
else
  secret_source=base
fi
if ! dcb_git_no_operation; then exit 4; fi

tmp=$(dcb_tmpdir) || dcb_die 'scan: cannot create a temporary directory'
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
if [ "$secret_source" = policy ]; then
  dcb_policy_list "$root/$policy" secret_path > "$tmp/secrets" || dcb_die 'scan: cannot read secret paths'
else
  dcb_policy_base_secrets > "$tmp/secrets" || dcb_die 'scan: cannot read secret paths'
fi
dcb_policy_read_exceptions > "$tmp/defaults" || dcb_die 'scan: cannot read the read exceptions'
dcb_effective_read_exceptions "$tmp/secrets" "$tmp/defaults" > "$tmp/exceptions" ||
  dcb_die 'scan: cannot read the read exceptions'

# --- tracked files --------------------------------------------------------------------------------
# One path per line: a line break inside a name becomes "?", which no pattern can hold.
dcb_git ls-files -z > "$tmp/raw" || dcb_die 'scan: cannot list the tracked files'
tr '\n\000' '?\n' < "$tmp/raw" | sort -u > "$tmp/all"
if [ ! -s "$tmp/all" ]; then
  dcb_log error 'scan: nothing to study: no tracked file'
  exit 3
fi
dcb_learn_filter "$tmp/secrets" "$tmp/exceptions" < "$tmp/all" > "$tmp/marked" ||
  dcb_die 'scan: cannot check the secret paths'
sed -n 's/^S //p' "$tmp/marked" > "$tmp/secret"
sed -n 's/^- //p' "$tmp/marked" > "$tmp/files"

# --- the repository -------------------------------------------------------------------------------
branch=$(dcb_git symbolic-ref --quiet --no-recurse HEAD) || branch=
head=$(dcb_git rev-parse --verify --quiet 'HEAD^{commit}') || head=
commit=
[ -z "$head" ] || commit=$(dcb_git rev-parse --short "$head") || dcb_die 'scan: cannot read HEAD'
status=$(dcb_git status --porcelain=v1 --untracked-files=normal) || dcb_die 'scan: cannot read the status'
git_dir=$(dcb_git rev-parse --path-format=absolute --git-dir) || dcb_die 'scan: cannot read the repository'
common_dir=$(dcb_git rev-parse --path-format=absolute --git-common-dir) || dcb_die 'scan: cannot read the repository'
study=$(dcb_learn_study_state) || dcb_die 'scan: cannot read the study folder'

# emit_list PLURAL SINGULAR MAX FILE: the total, then at most MAX items, control bytes as "?".
emit_list() {
  awk -v plural="$1" -v singular="$2" -v max="$3" '
    { gsub("[\001-\037\177]", "?") }
    { item[NR] = $0 }
    END {
      printf "%s=%d\n", plural, NR
      for (i = 1; i <= NR && i <= max; i++) printf "%s.%d=%s\n", singular, i, item[i]
    }
  ' < "$4"
}

dcb_kv root "$root"
dcb_kv branch "${branch#refs/heads/}"
dcb_kv head "$head"
dcb_kv commit "$commit"
if [ -n "$status" ]; then dcb_kv tree dirty; else dcb_kv tree clean; fi
if [ "$git_dir" = "$common_dir" ]; then dcb_kv worktree main; else dcb_kv worktree linked; fi
dcb_kv secret_source "$secret_source"
dcb_kv secret_paths "$(tr '\n' ' ' < "$tmp/secrets" | sed 's/ $//')"
dcb_kv secret_exceptions "$(tr '\n' ' ' < "$tmp/exceptions" | sed 's/ $//')"
dcb_kv files "$(awk 'END { print NR }' "$tmp/files")"
awk '{ i = index($0, "/"); n[i ? substr($0, 1, i - 1) : "."]++ }
  END { for (f in n) printf "%d %s\n", n[f], f }' "$tmp/files" |
  sort -k1,1nr -k2 > "$tmp/folders"
emit_list folders folder 40 "$tmp/folders"
emit_list secrets secret 50 "$tmp/secret"
if grep -qx 'docs/ai/STATUS\.md' "$tmp/files"; then dcb_kv records yes; else dcb_kv records no; fi
awk '/^docs\/ai\/decisions\/[0-9][0-9][0-9][0-9]-[^\/]*[.]md$/' "$tmp/files" > "$tmp/list"
emit_list decisions decision 50 "$tmp/list"
awk '/^docs\/ai\/questions\/[0-9][0-9][0-9][0-9]-[^\/]*[.]md$/' "$tmp/files" > "$tmp/list"
emit_list questions question 50 "$tmp/list"
awk '/^docs\/specs\/.*[.]md$/ && !/\/README[.]md$/' "$tmp/files" > "$tmp/list"
emit_list specs spec 50 "$tmp/list"
dcb_kv study "${study%% *}"
case $study in *' '*) dcb_kv study_reason "${study#* }" ;; *) dcb_kv study_reason '' ;; esac
[ "$study" = present ] || exit 0

# --- the study ------------------------------------------------------------------------------------
dir=$root/.dcb-learn
# Split progress.md: fields in $tmp/fields, one "NUMBER STATE COMMIT" line per stage in
# $tmp/stages, its part in $tmp/part.N and its files in $tmp/stage.N.
: > "$tmp/stages"
: > "$tmp/fields"
progress=missing
if [ -f "$dir/progress.md" ]; then
  tr -d '\r' < "$dir/progress.md" | awk -v dir="$tmp" '
    function trim(s) { sub(/^[ \t]+/, "", s); sub(/[ \t]+$/, "", s); return s }
    function close_stage() {
      if (!n || n > 20) return
      if (number !~ /^[1-5]$/) { bad = 1; number = 0 }
      if (state != "todo" && state != "open" && state != "done" && state != "skipped") { bad = 1; state = "invalid" }
      if (commit !~ /^[0-9a-f]+$/) commit = "-"
      print number, state, commit > (dir "/stages")
      print part > (dir "/part." n)
      close(dir "/part." n)
      close(dir "/stage." n)
    }
    { gsub("[\001-\010\013-\037\177]", "?") }
    /^## / {
      close_stage()
      n++
      number = $0
      sub(/^## /, "", number)
      part = ""
      i = index(number, ":")
      if (i) { part = trim(substr(number, i + 1)); number = substr(number, 1, i - 1) }
      number = trim(number)
      if (number !~ /^Stage /) { bad = 1; number = "" }
      sub(/^Stage +/, "", number)
      state = ""
      commit = ""
      files = 0
      if (n <= 20) printf "" > (dir "/stage." n)
      next
    }
    /^- [A-Za-z]+:/ {
      i = index($0, ":")
      key = substr($0, 3, i - 3)
      value = trim(substr($0, i + 1))
      files = (n && key == "Files")
      if (!n) field[key] = value
      else if (key == "State") state = value
      else if (key == "Commit") commit = value
      next
    }
    files && /^[ \t]+- / {
      sub(/^[ \t]+- /, "")
      if (n <= 20 && trim($0) != "") print trim($0) > (dir "/stage." n)
    }
    END {
      close_stage()
      if (field["Choice"] !~ /^(diagram|study|both)$/ || field["Stage"] !~ /^[1-5]$/ ||
          field["Step"] !~ /^[0-9]+$/ || n > 20) bad = 1
      print "progress=" (bad ? "invalid" : "ok") > (dir "/fields")
      print "choice=" field["Choice"] > (dir "/fields")
      print "audience=" field["Audience"] > (dir "/fields")
      print "part=" field["Part"] > (dir "/fields")
      print "stage=" field["Stage"] > (dir "/fields")
      print "step=" field["Step"] > (dir "/fields")
    }
  ' || dcb_die 'scan: cannot read progress.md'
  progress=
fi

# check_stage N STATE COMMIT: compare the files of a stage with its commit. Sets $check and writes
# the changed paths to $tmp/changed.
check_stage() {
  check=none
  : > "$tmp/changed"
  case $2 in open | done) ;; *) return 0 ;; esac
  check=unknown
  case ${#3} in 40 | 64) ;; *) return 0 ;; esac
  dcb_git cat-file -e "$3^{commit}" 2> /dev/null || return 0
  sort -u "$tmp/stage.$1" > "$tmp/wanted"
  [ -s "$tmp/wanted" ] || return 0
  set -- "$3"
  while IFS= read -r wanted; do
    dcb_is_safe_path "$root" "$wanted" || return 0
    set -- "$@" "$wanted"
  done < "$tmp/wanted"
  against=$1
  shift
  dcb_git --literal-pathspecs ls-tree -z --name-only "$against" -- "$@" > "$tmp/raw" || return 0
  known=$(tr '\n\000' '?\n' < "$tmp/raw" | awk 'END { print NR }')
  # git diff refreshes the index it reads, whatever GIT_OPTIONAL_LOCKS says: give it a copy.
  (
    GIT_INDEX_FILE=$tmp/index
    export GIT_INDEX_FILE
    dcb_git --literal-pathspecs diff --name-only -z --no-ext-diff --no-textconv --no-renames \
      --ignore-submodules=all "$against" -- "$@"
  ) > "$tmp/raw" || return 0
  tr '\n\000' '?\n' < "$tmp/raw" > "$tmp/changed"
  if [ -s "$tmp/changed" ]; then
    check=changed
  elif [ "$known" -eq "$#" ]; then
    check=same
  fi
}

if [ "$progress" = missing ]; then
  printf '%s\n' progress=missing choice= audience= part= stage= step= > "$tmp/fields"
fi
cat "$tmp/fields"
if [ -f "$dir/summary.md" ]; then dcb_kv summary yes; else dcb_kv summary no; fi
if [ -f "$dir/map.pdf" ]; then
  dcb_kv map pdf
elif [ -f "$dir/map.html" ]; then
  dcb_kv map html
elif [ -f "$dir/map.txt" ]; then
  dcb_kv map text
else
  dcb_kv map none
fi
dcb_kv stages "$(awk 'END { print NR }' "$tmp/stages")"
index=$(dcb_git rev-parse --path-format=absolute --git-path index) || dcb_die 'scan: cannot read the index'
# -p keeps the time of the index: with a newer one, Git would trust the times of files that changed
# in the second of the last commit, and call them equal.
cp -p -- "$index" "$tmp/index" || dcb_die 'scan: cannot read the index'
n=0
while read -r number state recorded; do
  n=$((n + 1))
  check_stage "$n" "$state" "$recorded"
  dcb_kv "stage.$n" "$number $state $check $(cat "$tmp/part.$n")"
  awk -v n="$n" 'NR <= 10 { gsub("[\001-\037\177]", "?"); printf "stage.%d.changed.%d=%s\n", n, NR, $0 }' "$tmp/changed"
done < "$tmp/stages"
