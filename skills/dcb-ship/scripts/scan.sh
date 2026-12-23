#!/bin/sh
# Print the real state of the current unit plus the facts dcb-ship needs. Read-only.
# Usage: scan.sh ROOT
# Exit: 0 done; 1 invalid root or policy, or a Git failure; 2 usage; 3 not set up;
# 4 a Git operation is in progress.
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

[ "$#" -eq 1 ] || dcb_die 'scan: usage: scan.sh ROOT' 2

rc=0
scan=$(dcb_resume_scan "$1") || rc=$?
case $rc in
  0) ;;
  *) exit "$rc" ;;
esac

root=$(dcb_ship_scan_get "$scan" root)
role=$(dcb_ship_scan_get "$scan" role)
branch=$(dcb_ship_scan_get "$scan" branch)
integration=$(dcb_ship_scan_get "$scan" integration)

dcb_git_setup scan "$root/docs/ai/policy.conf" "$root"
GIT_OPTIONAL_LOCKS=0
export GIT_OPTIONAL_LOCKS

tmp=$(dcb_tmpdir) || dcb_die 'scan: cannot create a temporary directory'
cleanup() {
  [ -z "$tmp" ] || rm -rf "$tmp"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM

unit_sha=
if [ "$role" = unit ]; then
  unit_sha=$(dcb_ship_full_sha HEAD) || dcb_die 'scan: cannot read the unit tip'
fi
integration_sha=
if dcb_git show-ref --verify --quiet "refs/heads/$integration"; then
  integration_sha=$(dcb_ship_full_sha "refs/heads/$integration") ||
    dcb_die 'scan: cannot read the integration tip'
fi

verify_integration=
verify_unit=
if [ -n "$integration_sha" ]; then
  verify_integration=$(dcb_ship_verify_at "refs/heads/$integration" "$tmp") ||
    dcb_die 'scan: cannot read verify on the integration branch'
fi
if [ "$role" = unit ]; then
  verify_unit=$(dcb_ship_verify_at HEAD "$tmp") ||
    dcb_die 'scan: cannot read verify on the unit branch'
fi
verify_differs=no
[ "$verify_integration" = "$verify_unit" ] || verify_differs=yes

team=$(dcb_policy_get "$root/docs/ai/policy.conf" team) || dcb_die 'scan: cannot read team'

remote_ahead=no
refs=$(dcb_git for-each-ref --format='%(refname)' refs/remotes) ||
  dcb_die 'scan: cannot list remote-tracking refs'
while IFS= read -r ref; do
  [ -n "$ref" ] || continue
  case $ref in
    refs/remotes/*/"$integration")
      rest=${ref#refs/remotes/}
      remote=${rest%%/*}
      case $remote in
        */*) continue ;;
      esac
      [ "$rest" = "$remote/$integration" ] || continue
      if [ -n "$integration_sha" ]; then
        arc=0
        dcb_git merge-base --is-ancestor "$ref" "refs/heads/$integration" || arc=$?
        case $arc in
          0) ;;
          1) remote_ahead=yes ;;
          *) dcb_die 'scan: cannot compare the remote-tracking integration branch' ;;
        esac
      else
        remote_ahead=yes
      fi
      ;;
  esac
done << EOF_REMOTES
$refs
EOF_REMOTES

integration_elsewhere=no
wt=$(dcb_git worktree list --porcelain) || dcb_die 'scan: cannot list worktrees'
wt_path=
while IFS= read -r line || [ -n "$line" ]; do
  case $line in
    worktree\ *)
      wt_path=${line#worktree }
      ;;
    branch\ refs/heads/"$integration")
      if [ -n "$wt_path" ] && [ "$wt_path" != "$root" ]; then
        integration_elsewhere=yes
      fi
      ;;
  esac
done << EOF_WT
$wt
EOF_WT

# Open questions: NNNN-*.md with Status: open.
questions=0
q_out=
if dcb_git ls-tree -r --name-only HEAD -- docs/ai/questions > "$tmp/qlist" 2> /dev/null; then
  :
else
  : > "$tmp/qlist"
fi
while IFS= read -r qpath; do
  [ -n "$qpath" ] || continue
  base=${qpath##*/}
  case $base in
    [0-9][0-9][0-9][0-9]-*.md) ;;
    *) continue ;;
  esac
  dcb_ship_init_resume
  blob=$(_dcb_resume_blob HEAD "$qpath") || dcb_die 'scan: cannot read a question file'
  [ -n "$blob" ] || continue
  text=$(_dcb_resume_blob_text "$blob") || dcb_die 'scan: cannot read a question file'
  body=${text%.}
  status_line=$(printf '%s\n' "$body" | awk '/^- Status:/ { print; exit }')
  case $status_line in
    '- Status: open' | '- Status: open '*) ;;
    *) continue ;;
  esac
  blocks=$(printf '%s\n' "$body" | awk '/^- Blocks:/ { sub(/^- Blocks:[[:space:]]*/, ""); print; exit }')
  case $blocks in
    yes | no) ;;
    *) blocks=no ;;
  esac
  id=$(printf '%s\n' "$body" | awk '/^- ID:/ { sub(/^- ID:[[:space:]]*/, ""); print; exit }')
  questions=$((questions + 1))
  q_out="$q_out$(dcb_kv "question.$questions.id" "$id")
$(dcb_kv "question.$questions.blocks" "$blocks")
$(dcb_kv "question.$questions.path" "$qpath")
"
done << EOF_QLIST
$(cat "$tmp/qlist")
EOF_QLIST

printf '%s\n' "$scan"
dcb_kv unit_sha "$unit_sha"
dcb_kv integration_sha "$integration_sha"
dcb_kv verify_integration "$verify_integration"
dcb_kv verify_unit "$verify_unit"
dcb_kv verify_differs "$verify_differs"
dcb_kv team "$team"
dcb_kv remote_ahead "$remote_ahead"
dcb_kv integration_elsewhere "$integration_elsewhere"
dcb_kv questions "$questions"
[ -z "$q_out" ] || printf '%s' "$q_out"
