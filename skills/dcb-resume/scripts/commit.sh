#!/bin/sh
# Commit the reconciled record of the current unit: docs/ai/STATUS.md and the current branch's
# state file docs/ai/work/<slug>.md, and nothing else.
# Usage: commit.sh ROOT [--approved]
#   --approved: the user said yes to committing on a unit whose real state is awaiting-approval.
# Each of the two paths is committed when it is a regular file that differs from HEAD (a state
# file that was never committed counts). Git hooks run (never --no-verify).
# Stdout: commit=nothing | commit=done + sha=<short sha> | commit=failed |
#   commit=refused + reason=<role|merged|awaiting-approval|staged-other|changed-head>.
# Exit: 0 done (including nothing to do); 1 error, or the commit failed (files left as they
# are); 2 usage; 3 not set up, or a symlinked record; 4 a Git operation is in progress;
# 5 refused.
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

message='docs(ai): reconcile record'

usage() {
  dcb_die 'commit: usage: commit.sh ROOT [--approved]' 2
}

# refuse REASON MESSAGE: report a refusal and exit 5 (nothing staged or committed).
refuse() {
  dcb_log error "commit: $2"
  dcb_kv commit refused
  dcb_kv reason "$1"
  exit 5
}

# fail MESSAGE: report a failed commit and exit 1 (files left as they are).
fail() {
  dcb_log error "commit: $1"
  dcb_kv commit failed
  exit 1
}

# scan_get KEY: the value of KEY in the scan output (first line).
scan_get() {
  printf '%s\n' "$scan" | awk -v k="$1=" 'index($0, k) == 1 { print substr($0, length(k) + 1); exit }'
}

[ "$#" -ge 1 ] || usage
root=$1
shift
approved=0
while [ "$#" -gt 0 ]; do
  case $1 in
    --approved)
      approved=1
      shift
      ;;
    *) usage ;;
  esac
done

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
fields=$(printf '%s\n' "$scan" | _dcb_resume_unit_fields) || dcb_die 'commit: cannot read the scan'

# Refusals, decided from the scan.
[ "$(scan_get role)" = unit ] ||
  refuse role "the current branch is not a unit of work: nothing committed"
current_state=$(printf '%s\n' "$fields" | awk -F "$us" '$6 == "yes" { print $2; exit }')
[ "$current_state" != "done" ] ||
  refuse merged "the current unit looks merged: nothing committed (a commit on a merged tip is in no merge)"
[ "$current_state" != "awaiting-approval" ] || [ "$approved" -eq 1 ] ||
  refuse awaiting-approval "the current unit is awaiting approval: commit only after the user approves (--approved)"

root=$(scan_get root)
branch=$(scan_get branch)
slug=$(dcb_slug "$branch") || dcb_die 'commit: cannot compute a slug'
status_path=docs/ai/STATUS.md
state_path="docs/ai/work/$slug.md"

other_staged=$(printf '%s\n' "$scan" | DCB_CM_STATE="$state_path" awk '
  index($0, "staged=") == 1 {
    p = substr($0, 8)
    if (p != "docs/ai/STATUS.md" && p != ENVIRON["DCB_CM_STATE"]) { print "yes"; exit }
  }')
[ -z "$other_staged" ] ||
  refuse staged-other "other files are staged: nothing committed (never unstaged on your behalf)"

# check_paths: no path of the record is a symlink (exit 3); STATUS.md is a regular file.
check_paths() {
  for p in docs docs/ai docs/ai/work "$status_path" "$state_path"; do
    if [ -L "$root/$p" ]; then
      dcb_log error "commit: $p is a symlink: nothing committed"
      exit 3
    fi
  done
  [ -f "$root/$status_path" ] || dcb_die 'commit: STATUS.md is not a regular file'
  if [ -e "$root/$state_path" ] && [ ! -f "$root/$state_path" ]; then
    dcb_die 'commit: the state file is not a regular file'
  fi
}
check_paths

# Git context in this shell (the scan ran in a subshell); a second guard on the branch.
dcb_git_setup commit "$root/docs/ai/policy.conf" "$root"
dcb_git_require_topic "$branch"
expected_tip=$(dcb_git_branch_commit "$branch") ||
  refuse changed-head 'the unit branch no longer points directly to a commit'

same_head() {
  current_ref=$(dcb_git symbolic-ref --quiet --no-recurse HEAD) || return 1
  [ "$current_ref" = "refs/heads/$branch" ] || return 1
  current_tip=$(dcb_git_branch_commit "$branch") || return 1
  [ "$current_tip" = "$expected_tip" ] && dcb_git_no_operation
}
same_head || refuse changed-head 'the unit branch or Git operation changed during reconciliation'

# differs PATH: status 0 when PATH (a regular file) differs from HEAD or is not in HEAD.
differs() {
  in_head=$(dcb_git ls-tree --full-tree --name-only HEAD -- "$1") ||
    dcb_die 'commit: cannot read HEAD'
  [ -n "$in_head" ] || return 0
  d_rc=0
  dcb_git diff --quiet --no-ext-diff --no-textconv HEAD -- "$1" || d_rc=$?
  case $d_rc in
    0) return 1 ;;
    1) return 0 ;;
    *) dcb_die 'commit: cannot compare with HEAD' ;;
  esac
}

paths=
for p in "$status_path" "$state_path"; do
  [ -f "$root/$p" ] || continue
  if differs "$p"; then
    paths="$paths$p
"
  fi
done
if [ -z "$paths" ]; then
  dcb_kv commit nothing
  exit 0
fi
first=$(printf '%s' "$paths" | sed -n 1p)
second=$(printf '%s' "$paths" | sed -n 2p)
set -- "$first"
[ -z "$second" ] || set -- "$first" "$second"

check_paths
same_head || refuse changed-head 'the unit branch or Git operation changed before staging'
dcb_git add -- "$@" >&2 || fail 'git add failed: the record files are left as they are'
same_head || fail 'the unit branch or Git operation changed after staging: the record files are left as they are'
dcb_git commit -q -m "$message" -- "$@" >&2 ||
  fail 'git commit failed (a hook may have refused it): the record files are left as they are'
sha=$(dcb_git rev-parse --short HEAD) || dcb_die 'commit: cannot read the new commit'
dcb_kv commit 'done'
dcb_kv sha "$sha"
