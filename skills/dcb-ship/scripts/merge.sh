#!/bin/sh
# Merge the approved unit into the integration branch with --no-ff. The done state
# and the rebuilt panel go inside the merge commit.
# Usage: merge.sh ROOT --approved SHA --integration SHA [--reviewer NAME]
# Stdout: merge=done + sha= [+ extra=PATH...] | merge=failed | merge=refused + reason=
# Reasons: role, dirty, approved, integration, operation, worktree, protected, state, reviewer, conflict.
# Exit: 0 done; 1 failed; 2 usage; 3 not set up; 4 operation in progress; 5 refused.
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

usage() {
  dcb_die 'merge: usage: merge.sh ROOT --approved SHA --integration SHA [--reviewer NAME]' 2
}

refuse() {
  dcb_log error "merge: $2"
  dcb_kv merge refused
  dcb_kv reason "$1"
  exit 5
}

fail() {
  dcb_log error "merge: $1"
  dcb_kv merge failed
  exit 1
}

[ "$#" -ge 1 ] || usage
root=$1
shift
approved=
integration_sha=
reviewer=
have_approved=0
have_integration=0
while [ "$#" -gt 0 ]; do
  case $1 in
    --approved)
      [ "$#" -ge 2 ] || usage
      approved=$2
      have_approved=1
      shift 2
      ;;
    --integration)
      [ "$#" -ge 2 ] || usage
      integration_sha=$2
      have_integration=1
      shift 2
      ;;
    --reviewer)
      [ "$#" -ge 2 ] || usage
      reviewer=$2
      shift 2
      ;;
    *) usage ;;
  esac
done
[ "$have_approved" -eq 1 ] && [ "$have_integration" -eq 1 ] || usage
dcb_ship_is_sha "$approved" || usage
dcb_ship_is_sha "$integration_sha" || usage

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
branch=$(dcb_ship_scan_get "$scan" branch)
integration=$(dcb_ship_scan_get "$scan" integration)

dcb_git_setup merge "$root/docs/ai/policy.conf" "$root"

# Protected: integration must not be listed as protected (policy already forbids that).
folded_int=$(dcb_git_fold "$integration") || dcb_die 'merge: cannot compare branch names'
while IFS= read -r p; do
  [ -n "$p" ] || continue
  pf=$(dcb_git_fold "$p") || dcb_die 'merge: cannot compare branch names'
  [ "$folded_int" != "$pf" ] || refuse protected 'the integration branch is protected: nothing merged'
done << EOF_PROT
$DCB_GIT_PROTECTED
EOF_PROT

dcb_ship_tree_clean || refuse dirty 'the working tree is not clean: nothing merged'

unit_sha=$(dcb_ship_full_sha HEAD) || dcb_die 'merge: cannot read the unit tip'
[ "$unit_sha" = "$approved" ] ||
  refuse approved 'the unit tip is not the approved commit: nothing merged'

int_now=$(dcb_ship_full_sha "refs/heads/$integration") ||
  dcb_die 'merge: cannot read the integration tip'
[ "$int_now" = "$integration_sha" ] ||
  refuse integration 'the integration branch moved after the report: nothing merged'

# awaiting-approval
us=$(printf '\037')
dcb_ship_init_resume
slug=$(dcb_slug "$branch") || dcb_die 'merge: cannot compute a slug'
state_path="docs/ai/work/$slug.md"
status_path=docs/ai/STATUS.md
blob=$(_dcb_resume_blob HEAD "$state_path") || dcb_die 'merge: cannot read the state file'
[ -n "$blob" ] || refuse state 'the unit has no state file: nothing merged'
text=$(_dcb_resume_blob_text "$blob") || dcb_die 'merge: cannot read the state file'
parsed=$(printf '%s' "${text%.}" | _dcb_resume_parse) || dcb_die 'merge: cannot parse the state file'
file_state=${parsed%%"$us"*}
[ "$file_state" = awaiting-approval ] ||
  refuse state 'the unit is not awaiting approval: nothing merged'

team=$(dcb_policy_get "$root/docs/ai/policy.conf" team) || dcb_die 'merge: cannot read team'
if [ "$team" = team ]; then
  [ -n "$reviewer" ] || refuse reviewer 'team=team requires --reviewer: nothing merged'
fi

# Integration checked out in another worktree?
wt=$(dcb_git worktree list --porcelain) || dcb_die 'merge: cannot list worktrees'
wt_path=
while IFS= read -r line || [ -n "$line" ]; do
  case $line in
    worktree\ *) wt_path=${line#worktree } ;;
    branch\ refs/heads/"$integration")
      if [ -n "$wt_path" ] && [ "$wt_path" != "$root" ]; then
        refuse worktree 'the integration branch is checked out in another worktree: nothing merged'
      fi
      ;;
  esac
done << EOF_WT
$wt
EOF_WT

today=${DCB_TODAY:-}
if [ -z "$today" ]; then
  today=$(date +%Y-%m-%d) || dcb_die 'merge: cannot read the date'
fi

abort_and_return() {
  if [ -f "$(dcb_git rev-parse --path-format=absolute --git-path MERGE_HEAD)" ]; then
    dcb_git merge --abort > /dev/null 2>&1 || true
  fi
  current=$(dcb_git symbolic-ref --quiet --short HEAD 2> /dev/null) || current=
  if [ "$current" != "$branch" ]; then
    dcb_git switch "$branch" > /dev/null 2>&1 || true
  fi
}

dcb_git switch "$integration" > /dev/null ||
  refuse worktree 'cannot switch to the integration branch: nothing merged'

mrc=0
dcb_git merge --no-ff --no-commit "$branch" > /dev/null 2>&1 || mrc=$?
unmerged=$(dcb_git diff --name-only --diff-filter=U) || unmerged=unknown
if [ -n "$unmerged" ] || [ "$mrc" -ne 0 ]; then
  abort_and_return
  if [ -n "$unmerged" ]; then
    refuse conflict 'the merge conflicts: aborted'
  fi
  fail 'git merge failed'
fi

auto_tree=$(dcb_git write-tree) || {
  abort_and_return
  fail 'cannot record the automatic merge tree'
}

# done state
if [ ! -f "$root/$state_path" ] || [ -L "$root/$state_path" ]; then
  abort_and_return
  fail 'the state file is missing or a symlink'
fi
# Replace the State line; keep the rest.
awk '
  /^- State:/ && !done { print "- State: done"; done = 1; next }
  { print }
' "$root/$state_path" > "$root/$state_path.dcb-new" || {
  abort_and_return
  fail 'cannot write the state file'
}
mv "$root/$state_path.dcb-new" "$root/$state_path" || {
  abort_and_return
  fail 'cannot replace the state file'
}

if [ -n "$reviewer" ]; then
  printf '| %s | ship | reviewed by %s | merged |\n' "$today" "$reviewer" >> "$root/$state_path"
fi

dcb_ship_rebuild_panel "$root" ship "$today" "$branch" || {
  abort_and_return
  fail 'cannot rebuild the panel'
}

dcb_git add -- "$status_path" "$state_path" || {
  abort_and_return
  fail 'cannot stage the record files'
}

hrc=0
dcb_ship_run_pre_merge_commit || hrc=$?
if [ "$hrc" -ne 0 ]; then
  abort_and_return
  fail 'pre-merge-commit refused the merge'
fi

crc=0
dcb_git commit --no-edit > /dev/null || crc=$?
if [ "$crc" -ne 0 ]; then
  abort_and_return
  fail 'the merge commit failed (a hook may have refused it)'
fi

sha=$(dcb_git rev-parse --short HEAD) || dcb_die 'merge: cannot read the merge commit'
dcb_kv merge "done"
dcb_kv sha "$sha"

# Paths that differ from the automatic merge, other than the two records.
tmp=$(dcb_tmpdir) || exit 0
dcb_git diff-tree --no-commit-id --name-only -r "$auto_tree" HEAD > "$tmp/diff" || {
  rm -rf "$tmp"
  exit 0
}
while IFS= read -r p; do
  [ -n "$p" ] || continue
  case $p in
    "$status_path" | "$state_path") ;;
    *) dcb_kv extra "$p" ;;
  esac
done << EOF_DIFF
$(cat "$tmp/diff")
EOF_DIFF
rm -rf "$tmp"
