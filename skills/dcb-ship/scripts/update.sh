#!/bin/sh
# Merge the integration branch into the current unit. Never rebase. Never fast-forward
# a unit that has no commit of its own.
# Usage: update.sh ROOT
# Stdout: update=nothing | update=done + sha= | update=failed | update=refused + reason=
# Reasons: role, dirty, nothing-to-ship, conflict, operation.
# Exit: 0 done; 1 failed merge; 2 usage; 3 not set up; 4 operation in progress; 5 refused.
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
# shellcheck source=lib/ship.sh
# shellcheck disable=SC1091
. "$DCB_LIB/ship.sh"

LC_ALL=C
export LC_ALL

refuse() {
  dcb_log error "update: $2"
  dcb_kv update refused
  dcb_kv reason "$1"
  exit 5
}

fail() {
  dcb_log error "update: $1"
  dcb_kv update failed
  exit 1
}

[ "$#" -eq 1 ] || dcb_die 'update: usage: update.sh ROOT' 2
root=$1

rc=0
scan=$(dcb_resume_scan "$root") || rc=$?
case $rc in
  0) ;;
  3 | 4) exit "$rc" ;;
  *) exit 1 ;;
esac

role=$(dcb_ship_scan_get "$scan" role)
[ "$role" = unit ] || refuse role 'the current branch is not a unit of work: nothing merged'

root=$(dcb_ship_scan_get "$scan" root)
integration=$(dcb_ship_scan_get "$scan" integration)

dcb_git_setup update "$root/docs/ai/policy.conf" "$root"

dcb_ship_tree_clean || refuse dirty 'the working tree is not clean: nothing merged'

unit_sha=$(dcb_ship_full_sha HEAD) || dcb_die 'update: cannot read the unit tip'
int_sha=$(dcb_ship_full_sha "refs/heads/$integration") ||
  dcb_die 'update: cannot read the integration tip'

# Already contains the integration branch.
arc=0
dcb_git merge-base --is-ancestor "$int_sha" "$unit_sha" || arc=$?
case $arc in
  0)
    dcb_kv update nothing
    exit 0
    ;;
  1) ;;
  *) dcb_die 'update: cannot compare commits' ;;
esac

# Unit has no commit of its own: a merge would fast-forward.
arc=0
dcb_git merge-base --is-ancestor "$unit_sha" "$int_sha" || arc=$?
case $arc in
  0) refuse nothing-to-ship 'the unit has no commit of its own: nothing to ship' ;;
  1) ;;
  *) dcb_die 'update: cannot compare commits' ;;
esac

today=${DCB_TODAY:-}
if [ -z "$today" ]; then
  today=$(date +%Y-%m-%d) || dcb_die 'update: cannot read the date'
fi

abort_merge() {
  dcb_git merge --abort > /dev/null 2>&1 || true
}

mrc=0
dcb_git merge --no-commit --no-edit "$integration" > /dev/null 2>&1 || mrc=$?

unmerged=$(dcb_git diff --name-only --diff-filter=U) || {
  abort_merge
  fail 'cannot list unmerged paths'
}

if [ -n "$unmerged" ]; then
  only_status=1
  while IFS= read -r p; do
    [ -n "$p" ] || continue
    [ "$p" = docs/ai/STATUS.md ] || only_status=0
  done << EOF_U
$unmerged
EOF_U
  if [ "$only_status" -eq 0 ]; then
    abort_merge
    refuse conflict 'the merge conflicts outside docs/ai/STATUS.md: aborted'
  fi
fi

if [ "$mrc" -ne 0 ] && [ -z "$unmerged" ]; then
  abort_merge
  fail 'git merge failed'
fi

# MERGE_HEAD must exist (clean merge --no-commit, or STATUS-only conflict).
merge_head=$(dcb_git rev-parse --path-format=absolute --git-path MERGE_HEAD) ||
  fail 'cannot locate MERGE_HEAD'
if [ ! -f "$merge_head" ]; then
  fail 'merge did not start'
fi

dcb_ship_rebuild_panel "$root" ship "$today" || {
  abort_merge
  fail 'cannot rebuild the panel'
}
dcb_git add -- docs/ai/STATUS.md || {
  abort_merge
  fail 'cannot stage the panel'
}

crc=0
dcb_git commit --no-edit > /dev/null || crc=$?
if [ "$crc" -ne 0 ]; then
  abort_merge
  fail 'the merge commit failed (a hook may have refused it)'
fi

sha=$(dcb_git rev-parse --short HEAD) || dcb_die 'update: cannot read the new commit'
dcb_kv update "done"
dcb_kv sha "$sha"
