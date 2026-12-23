#!/bin/sh
# Commit only the work record of the current unit, bound to a verified SHA.
# Usage: commit.sh ROOT --verified SHA --state STATE [--message MESSAGE]
#   SHA: 40 hex digits; must equal HEAD.
#   STATE: awaiting-approval | in-progress
#   Only docs/ai/STATUS.md and the unit state file may differ from SHA.
# Stdout: commit=nothing | commit=done + sha= | commit=failed | commit=refused + reason=
# Reasons: role, merged, state, unverified, extra-path, stale-panel, changed-head, dirty.
# Exit: 0 done; 1 error or failed commit; 2 usage; 3 not set up; 4 operation in progress; 5 refused.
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
  dcb_die 'commit: usage: commit.sh ROOT --verified SHA --state STATE [--message MESSAGE]' 2
}

refuse() {
  dcb_log error "commit: $2"
  dcb_kv commit refused
  dcb_kv reason "$1"
  exit 5
}

fail() {
  dcb_log error "commit: $1"
  dcb_kv commit failed
  exit 1
}

scan_get() {
  dcb_ship_scan_get "$scan" "$1"
}

unit_get() {
  printf '%s\n' "$scan" | awk -v f="$1" '
    /^unit\.[0-9]+\./ {
      split($0, k, /[.=]/)
      if (k[3] == f) v[k[2]] = substr($0, index($0, "=") + 1)
      if (k[3] == "current" && k[4] == "yes") i = k[2]
    }
    END { if (i != "") print v[i] }'
}

[ "$#" -ge 1 ] || usage
root=$1
shift
verified=
state=
message=
have_verified=0
have_state=0
while [ "$#" -gt 0 ]; do
  case $1 in
    --verified)
      [ "$#" -ge 2 ] || usage
      verified=$2
      have_verified=1
      shift 2
      ;;
    --state)
      [ "$#" -ge 2 ] || usage
      state=$2
      have_state=1
      shift 2
      ;;
    --message)
      [ "$#" -ge 2 ] || usage
      message=$2
      shift 2
      ;;
    *) usage ;;
  esac
done
[ "$have_verified" -eq 1 ] && [ "$have_state" -eq 1 ] || usage
dcb_ship_is_sha "$verified" || usage
case $state in
  awaiting-approval | in-progress) ;;
  *) usage ;;
esac

today=${DCB_TODAY:-}
if [ -z "$today" ]; then
  today=$(date +%Y-%m-%d) || dcb_die 'commit: cannot read the date'
fi

rc=0
scan=$(dcb_resume_scan "$root") || rc=$?
case $rc in
  0) ;;
  3 | 4) exit "$rc" ;;
  *) exit 1 ;;
esac

[ "$(scan_get role)" = unit ] ||
  refuse role 'the current branch is not a unit of work: nothing committed'
[ "$(unit_get merged)" = no ] ||
  refuse merged 'the current unit looks merged: nothing committed'

root=$(scan_get root)
branch=$(scan_get branch)
slug=$(dcb_slug "$branch") || dcb_die 'commit: cannot compute a slug'
status_path=docs/ai/STATUS.md
state_path="docs/ai/work/$slug.md"

dcb_git_setup commit "$root/docs/ai/policy.conf" "$root"

head=$(dcb_ship_full_sha HEAD) || dcb_die 'commit: cannot read HEAD'
[ "$head" = "$verified" ] ||
  refuse unverified 'HEAD is not the verified commit: nothing committed'

# Extra paths: anything other than the two records, including untracked files.
extra=$(GIT_OPTIONAL_LOCKS=0 dcb_git status --porcelain=v1 --untracked-files=all) ||
  dcb_die 'commit: cannot read the working tree'
while IFS= read -r line; do
  [ -n "$line" ] || continue
  path=${line#???}
  case $path in
    "$status_path" | "$state_path") ;;
    *) refuse extra-path 'only the state file and the panel may change: nothing committed' ;;
  esac
done << EOF_STATUS
$extra
EOF_STATUS

file_state=$(unit_get file_state)
[ "$file_state" = "$state" ] ||
  refuse state 'the state file does not hold the requested State: nothing committed'

# Panel must match the real state.
row_date=$today
printf '%s\n' "$scan" | dcb_resume_panel_rows "$row_date" > /dev/null ||
  dcb_die 'commit: cannot build the panel rows'
tmp=$(dcb_tmpdir) || dcb_die 'commit: cannot create a temporary directory'
cleanup() {
  [ -z "$tmp" ] || rm -rf "$tmp"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
printf '%s\n' "$scan" | dcb_resume_panel_rows "$row_date" > "$tmp/rows" ||
  dcb_die 'commit: cannot build the panel rows'
prc=0
dcb_resume_panel_write "$root/$status_path" "$tmp/rows" "$today" ship > /dev/null || prc=$?
case $prc in
  0) refuse stale-panel 'STATUS.md does not match the real state: run panel.sh after writing the state file' ;;
  10) ;;
  11) dcb_log warn 'commit: STATUS.md has no table: the panel was not checked' ;;
  *) dcb_die 'commit: cannot check STATUS.md' ;;
esac

# Something to commit?
changed=0
dcb_git diff --quiet --no-ext-diff --no-textconv HEAD -- "$status_path" "$state_path" || changed=1
if [ "$changed" -eq 0 ]; then
  dcb_kv commit nothing
  exit 0
fi

if [ -z "$message" ]; then
  topic=${branch#*/}
  if [ "$state" = awaiting-approval ]; then
    message="docs(ai): ship $topic"
  else
    message="docs(ai): resume $topic"
  fi
fi

head2=$(dcb_ship_full_sha HEAD) || dcb_die 'commit: cannot read HEAD'
[ "$head2" = "$verified" ] || refuse changed-head 'the unit branch moved before staging'

dcb_git --literal-pathspecs add -- "$status_path" "$state_path" >&2 ||
  fail 'git add failed: the files are left as they are'
dcb_git --literal-pathspecs commit -q -m "$message" -- "$status_path" "$state_path" >&2 ||
  fail 'git commit failed (a hook may have refused it): the files are left as they are'
sha=$(dcb_git rev-parse --short HEAD) || dcb_die 'commit: cannot read the new commit'
dcb_kv commit "done"
dcb_kv sha "$sha"
