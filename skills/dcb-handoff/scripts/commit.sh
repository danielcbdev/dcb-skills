#!/bin/sh
# Commit the session's files together with the work record of the current unit: docs/ai/STATUS.md
# and the state file docs/ai/work/<slug>.md. One commit, or a refusal with nothing staged.
# Usage: commit.sh ROOT --message MESSAGE [--approved] [-- FILE...]
#   MESSAGE: a subject of 1 to 200 bytes; after a blank line, more lines may follow (a body or
#   trailers such as Co-Authored-By). At most 1000 bytes, no control bytes but line feeds.
#   --approved: the user said yes to committing on a unit that is awaiting approval.
#   FILE: path relative to ROOT, as Git prints it, of a regular file or of a tracked file that the
#   session deleted. Only these files are committed: there is no option for "everything".
#   The two record files are added by the script when they differ from HEAD.
# A file without changes is skipped. Files the user had staged stay staged, out of the commit.
# Git hooks run (never --no-verify).
# Stdout: commit=nothing | commit=done + sha=<short sha> + files=<paths in the commit> |
#   commit=failed | commit=refused + reason=<reason> (+ path=<file>). Reasons:
#   role, merged, state, awaiting-approval, no-state-file, unmerged, unsafe-path, secret-path,
#   ignored-path, stale-record (the state file was not updated), stale-panel (panel.sh was not
#   run after it), changed-head.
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
# shellcheck source=lib/secret-paths.sh
# shellcheck disable=SC1091
. "$DCB_LIB/secret-paths.sh"
# shellcheck source=lib/git-ops.sh
# shellcheck disable=SC1091
. "$DCB_LIB/git-ops.sh"
# shellcheck source=lib/resume.sh
# shellcheck disable=SC1091
. "$DCB_LIB/resume.sh"

LC_ALL=C
export LC_ALL

usage() {
  dcb_die 'commit: usage: commit.sh ROOT --message MESSAGE [--approved] [-- FILE...]' 2
}

# refuse REASON MESSAGE [PATH]: report a refusal and exit 5 (nothing staged or committed).
refuse() {
  dcb_log error "commit: $2"
  dcb_kv commit refused
  dcb_kv reason "$1"
  [ "$#" -lt 3 ] || dcb_kv path "$3"
  exit 5
}

# fail MESSAGE: report a failed commit and exit 1 (files left as they are).
fail() {
  dcb_log error "commit: $1"
  dcb_kv commit failed
  exit 1
}

# printable TEXT: status 0 when TEXT has no control bytes.
printable() {
  [ "$(printf '%s' "$1" | tr -d '\001-\037\177')" = "$1" ]
}

# scan_get KEY: the value of KEY in the scan output (first line).
scan_get() {
  printf '%s\n' "$scan" | awk -v k="$1=" 'index($0, k) == 1 { print substr($0, length(k) + 1); exit }'
}

# unit_get FIELD: the value of FIELD of the current unit in the scan output.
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
message=
approved=0
while [ "$#" -gt 0 ]; do
  case $1 in
    --message)
      [ "$#" -ge 2 ] || usage
      message=$2
      shift 2
      ;;
    --approved)
      approved=1
      shift
      ;;
    --)
      shift
      break
      ;;
    *) usage ;;
  esac
done
nl='
'
subject=${message%%"$nl"*}
[ -n "$(printf '%s' "$subject" | tr -d ' ')" ] || usage
[ "${#subject}" -le 200 ] && [ "${#message}" -le 1000 ] || usage
printable "$(printf '%s' "$message" | tr '\n' ' ')" || usage
case $message in "$subject" | "$subject$nl$nl"*) ;; *) usage ;; esac

today=${DCB_TODAY:-}
if [ -z "$today" ]; then
  today=$(date +%Y-%m-%d) || dcb_die 'commit: cannot read the date'
fi
case $today in
  [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;;
  *) dcb_die 'commit: invalid date (DCB_TODAY must be YYYY-MM-DD)' ;;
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

# Position.
[ "$(scan_get role)" = unit ] ||
  refuse role 'the current branch is not a unit of work: nothing committed'
[ "$(unit_get merged)" = no ] ||
  refuse merged 'the current unit looks merged: nothing committed (a commit on a merged tip is in no merge)'

root=$(scan_get root)
branch=$(scan_get branch)
slug=$(dcb_slug "$branch") || dcb_die 'commit: cannot compute a slug'
status_path=docs/ai/STATUS.md
state_path="docs/ai/work/$slug.md"

# check_paths: no path of the record is a symlink (exit 3); both files are regular.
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
[ -f "$root/$state_path" ] ||
  refuse no-state-file "the unit has no state file: create $state_path from the template first"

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

# State and approval. HEAD counts too: editing the state away does not replace the approval.
# shellcheck disable=SC2034 # read by _dcb_resume_blob
_rs_tab=$(printf '\t')
us=$(printf '\037')
head_state=
head_blob=$(_dcb_resume_blob HEAD "$state_path") || dcb_die 'commit: cannot read HEAD'
if [ -n "$head_blob" ]; then
  head_text=$(_dcb_resume_blob_text "$head_blob") || dcb_die 'commit: cannot read the committed state file'
  head_state=$(printf '%s' "${head_text%.}" | _dcb_resume_parse) ||
    dcb_die 'commit: cannot parse the committed state file'
  head_state=${head_state%%"$us"*}
fi
file_state=$(unit_get file_state)
case $file_state in
  in-progress | paused | awaiting-approval) ;;
  *) refuse state 'the State of the unit must be in-progress, paused or awaiting-approval: nothing committed' ;;
esac
case "$file_state $head_state" in
  *awaiting-approval*)
    [ "$approved" -eq 1 ] ||
      refuse awaiting-approval 'the current unit is awaiting approval: commit only after the user approves (--approved)'
    ;;
esac

unmerged=$(dcb_git ls-files --unmerged) || dcb_die 'commit: cannot inspect the index'
[ -z "$unmerged" ] || refuse unmerged 'there are unmerged paths: nothing committed'

tmp=
cleanup() {
  [ -z "$tmp" ] || rm -rf "$tmp"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
tmp=$(dcb_tmpdir) || dcb_die 'commit: cannot create a temporary directory'
dcb_policy_list "$root/docs/ai/policy.conf" secret_path > "$tmp/secrets" ||
  dcb_die 'commit: cannot load secret paths'
dcb_policy_read_exceptions > "$tmp/defaults" || dcb_die 'commit: cannot load read exceptions'
dcb_effective_read_exceptions "$tmp/secrets" "$tmp/defaults" > "$tmp/exceptions" ||
  dcb_die 'commit: cannot prepare read exceptions'

# in_head PATH: status 0 when HEAD has PATH as a file or a symlink (not as a directory).
in_head() {
  head_entry=$(dcb_git ls-tree --full-tree HEAD -- "$1") || dcb_die 'commit: cannot read HEAD'
  case $head_entry in *' blob '*) return 0 ;; esac
  return 1
}

# differs PATH: status 0 when PATH differs from HEAD or is not in HEAD.
differs() {
  in_head "$1" || return 0
  d_rc=0
  dcb_git --literal-pathspecs diff --quiet --no-ext-diff --no-textconv HEAD -- "$1" || d_rc=$?
  case $d_rc in
    0) return 1 ;;
    1) return 0 ;;
    *) dcb_die 'commit: cannot compare with HEAD' ;;
  esac
}

# check_file PATH: refuse a path that is not one plain file of the repository, a secret or an
# ignored file. The names come from Git's own listings, so anything unusual is a mistake.
check_file() {
  printable "$1" || refuse unsafe-path 'a file name has control characters: nothing committed' "$1"
  case "/$1/" in
    *//* | */./*) refuse unsafe-path 'not a canonical relative path: nothing committed' "$1" ;;
  esac
  dcb_is_safe_path "$root" "$1" ||
    refuse unsafe-path 'a path is outside the repository or goes through a symlink: nothing committed' "$1"
  if [ -e "$root/$1" ]; then
    [ -f "$root/$1" ] ||
      refuse unsafe-path 'not a regular file (list the files of a directory one by one): nothing committed' "$1"
  else
    in_head "$1" || refuse unsafe-path 'no such file: nothing committed' "$1"
  fi
  c_rc=0
  dcb_is_secret_path "$1" "$tmp/secrets" "$tmp/exceptions" || c_rc=$?
  case $c_rc in
    0) refuse secret-path 'a file matches secret_path in the policy: nothing committed' "$1" ;;
    1) ;;
    *) dcb_die 'commit: cannot check secret paths' ;;
  esac
  c_rc=0
  printf '%s\000' "$1" | dcb_git check-ignore -z --stdin > /dev/null || c_rc=$?
  case $c_rc in
    0) refuse ignored-path 'a file is ignored by Git: nothing committed' "$1" ;;
    1) ;;
    *) dcb_die 'commit: cannot check ignored files' ;;
  esac
}

# take PATH: put PATH in the commit. A deleted file has nothing to add to the index first.
take() {
  printf '%s\000' "$1" >> "$tmp/paths"
  [ ! -e "$root/$1" ] || printf '%s\000' "$1" >> "$tmp/add"
}

# The commit: the listed files that differ from HEAD, then the record files that do.
: > "$tmp/paths"
: > "$tmp/add"
work=0
for f do
  check_file "$f"
  case $f in "$status_path" | "$state_path") continue ;; esac
  differs "$f" || continue
  work=1
  take "$f"
done
if differs "$status_path"; then
  work=1
  take "$status_path"
fi
# Every handoff commit holds the state file: it is the checkpoint that dcb-resume looks for.
if differs "$state_path"; then
  take "$state_path"
elif [ "$work" -eq 1 ] || [ "$(unit_get behind)" != 0 ]; then
  refuse stale-record 'the state file was not updated for this work: write "Done", "Next step (exact)" and the session log first'
fi

# The panel must match the real state, dated with this commit when there is one.
row_date=
[ ! -s "$tmp/paths" ] || row_date=$today
printf '%s\n' "$scan" | dcb_resume_panel_rows "$row_date" > "$tmp/rows" ||
  dcb_die 'commit: cannot build the panel rows'
rc=0
dcb_resume_panel_write "$root/$status_path" "$tmp/rows" "$today" handoff > /dev/null || rc=$?
case $rc in
  0) refuse stale-panel 'STATUS.md does not match the real state: run panel.sh after writing the state file' ;;
  10) ;;
  11) dcb_log warn 'commit: STATUS.md has no table: the panel was not checked' ;;
  *) dcb_die 'commit: cannot check STATUS.md' ;;
esac

if [ ! -s "$tmp/paths" ]; then
  dcb_kv commit nothing
  exit 0
fi

check_paths
same_head || refuse changed-head 'the unit branch or Git operation changed before staging'
if [ -s "$tmp/add" ]; then
  dcb_git --literal-pathspecs add --pathspec-from-file="$tmp/add" --pathspec-file-nul >&2 ||
    fail 'git add failed: the files are left as they are'
fi
same_head || fail 'the unit branch or Git operation changed after staging: the files are left as they are'
# With paths given, git commit takes only them and leaves the rest of the index alone.
dcb_git --literal-pathspecs commit -q -m "$message" --pathspec-from-file="$tmp/paths" --pathspec-file-nul >&2 ||
  fail 'git commit failed (a hook may have refused it): the files are left as they are'
sha=$(dcb_git rev-parse --short HEAD) || dcb_die 'commit: cannot read the new commit'
files=$(dcb_git diff-tree --no-commit-id --name-only --no-renames -r HEAD | awk 'END { print NR }') ||
  dcb_die 'commit: cannot read the new commit'
dcb_kv commit 'done'
dcb_kv sha "$sha"
dcb_kv files "$files"
