#!/bin/sh
# Rewrite the rows of docs/ai/STATUS.md from the real state the scan computed (see lib/resume.sh).
# Usage: panel.sh ROOT --agent NAME [--print] [--allow-dirty-record] [--approved]
#   NAME: 1 to 40 characters from [A-Za-z0-9 ._-]. The date is DCB_TODAY when set, else today.
#   --print: print "panel=preview" and the new file instead of writing it.
#   --allow-dirty-record: rewrite even when STATUS.md or the unit's state file has uncommitted
#   changes (the rewrite keeps every non-table line of the working-tree file).
#   --approved: allow writing on a unit whose state is awaiting-approval.
# Stdout: panel=unchanged | panel=preview + file | panel=rewritten + removed=<branch> lines |
#   panel=refused + reason=<role|merged|awaiting-approval|record-dirty|no-table>.
# Exit: 0 done (including nothing to do); 1 error; 2 usage; 3 not set up, or a symlinked record;
# 4 a Git operation is in progress; 5 refused.
# Writes only docs/ai/STATUS.md, through a temporary file in docs/ai/ renamed over it.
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
# shellcheck source=lib/resume.sh
# shellcheck disable=SC1091
. "$DCB_LIB/resume.sh"

LC_ALL=C
export LC_ALL

usage() {
  dcb_die 'panel: usage: panel.sh ROOT --agent NAME [--print] [--allow-dirty-record] [--approved]' 2
}

# refuse REASON MESSAGE: report a refusal and exit 5 (nothing written).
refuse() {
  dcb_log error "panel: $2"
  dcb_kv panel refused
  dcb_kv reason "$1"
  exit 5
}

# scan_get KEY: the value of KEY in the scan output.
scan_get() {
  printf '%s\n' "$scan" | awk -v k="$1=" 'index($0, k) == 1 { print substr($0, length(k) + 1); exit }'
}

[ "$#" -ge 1 ] || usage
root=$1
shift
agent=
have_agent=0
print=0
allow_dirty=0
approved=0
while [ "$#" -gt 0 ]; do
  case $1 in
    --agent)
      [ "$#" -ge 2 ] || usage
      agent=$2
      have_agent=1
      shift 2
      ;;
    --print)
      print=1
      shift
      ;;
    --allow-dirty-record)
      allow_dirty=1
      shift
      ;;
    --approved)
      approved=1
      shift
      ;;
    *) usage ;;
  esac
done
[ "$have_agent" -eq 1 ] || usage
case $agent in
  '' | *[!A-Za-z0-9\ ._-]*) usage ;;
esac
[ "${#agent}" -le 40 ] || usage

today=${DCB_TODAY:-}
if [ -z "$today" ]; then
  today=$(date +%Y-%m-%d) || dcb_die 'panel: cannot read the date'
fi
case $today in
  [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;;
  *) dcb_die 'panel: invalid date (DCB_TODAY must be YYYY-MM-DD)' ;;
esac

# The real state. The scan exits 3 when the docs/ai layer is missing or a path of it is a
# symlink, and 4 when a Git operation is in progress.
rc=0
scan=$(dcb_resume_scan "$root") || rc=$?
case $rc in
  0) ;;
  3 | 4) exit "$rc" ;;
  *) exit 1 ;;
esac
us=$(printf '\037')
fields=$(printf '%s\n' "$scan" | _dcb_resume_unit_fields) || dcb_die 'panel: cannot read the scan'

# Refusals, decided from the scan.
[ "$(scan_get role)" = unit ] ||
  refuse role "the current branch is not a unit of work: nothing written"
current_state=$(printf '%s\n' "$fields" | awk -F "$us" '$6 == "yes" { print $2; exit }')
[ "$current_state" != "done" ] ||
  refuse merged "the current unit looks merged: nothing written (if you reused the branch name for new work, commit on it first)"
[ "$current_state" != awaiting-approval ] || [ "$print" -eq 1 ] || [ "$approved" -eq 1 ] ||
  refuse awaiting-approval 'the current unit is awaiting approval: preview or wait for approval before writing'
[ "$(scan_get record_dirty)" = no ] || [ "$allow_dirty" -eq 1 ] ||
  refuse record-dirty "STATUS.md or the unit's state file has uncommitted changes: commit or discard them first"

root=$(scan_get root)
status_md="$root/docs/ai/STATUS.md"
check_paths() {
  for p in docs docs/ai docs/ai/STATUS.md; do
    if [ -L "$root/$p" ]; then
      dcb_log error "panel: $p is a symlink: nothing written"
      exit 3
    fi
  done
  [ -f "$status_md" ] || dcb_die 'panel: STATUS.md is not a regular file'
}
check_paths

tmp=
out=
cleanup() {
  [ -z "$tmp" ] || rm -rf "$tmp"
  [ -z "$out" ] || rm -f "$out"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
tmp=$(dcb_tmpdir) || dcb_die 'panel: cannot create a temporary directory'

# rebuild [TODAY]: build the rows and the new file; rc is the status of dcb_resume_panel_write.
rebuild() {
  printf '%s\n' "$scan" | dcb_resume_panel_rows "$@" > "$tmp/rows" || dcb_die 'panel: cannot build the rows'
  rc=0
  dcb_resume_panel_write "$status_md" "$tmp/rows" "$today" "$agent" > "$tmp/new" || rc=$?
}
# Something to commit (the rows differ, or a record file is already edited): the current unit's row
# carries the date of that commit. Nothing to commit: the rows are left alone.
rebuild
if [ "$rc" -eq 0 ] || { [ "$rc" -eq 10 ] && [ "$(scan_get record_dirty)" = yes ]; }; then
  rebuild "$today"
fi
case $rc in
  0) ;;
  10)
    dcb_kv panel unchanged
    exit 0
    ;;
  11) refuse no-table "STATUS.md has no table (header and separator rows): nothing written" ;;
  *) dcb_die 'panel: cannot rebuild STATUS.md' ;;
esac
new_size=$(wc -c < "$tmp/new") || dcb_die 'panel: cannot check the size of the rewritten panel'
[ "$new_size" -le 65536 ] || dcb_die 'panel: the rewritten STATUS.md would exceed 64 KiB'

if [ "$print" -eq 1 ]; then
  dcb_kv panel preview
  cat "$tmp/new"
  exit 0
fi

# Write through a temporary file next to STATUS.md (same mode), then rename it over STATUS.md.
out=$(mktemp "$root/docs/ai/.STATUS.md.XXXXXX") || dcb_die 'panel: cannot create a temporary file'
cp -p "$status_md" "$out" || dcb_die 'panel: cannot prepare the new STATUS.md'
cat "$tmp/new" > "$out" || dcb_die 'panel: cannot write the new STATUS.md'
check_paths
mv -f "$out" "$status_md" || dcb_die 'panel: cannot replace STATUS.md'
out=

dcb_kv panel rewritten
printf '%s\n' "$fields" | while IFS="$us" read -r f_branch f_state f_date f_next f_in_panel f_rest; do
  : "$f_date" "$f_next" "$f_rest"
  [ "$f_state" = abandoned ] && [ "$f_in_panel" = yes ] || continue
  dcb_kv removed "$f_branch"
done
