#!/bin/sh
# Commit only the approved setup files, with the project's normal Git hooks.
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

usage='commit: usage: commit.sh --policy POLICY ROOT MESSAGE FILE...'
[ "$#" -ge 5 ] && [ "$1" = --policy ] || dcb_die "$usage"
policy=$2
root=$3
message=$4
shift 4
[ -n "$message" ] || dcb_die 'commit: message must not be empty'
dcb_git_setup commit "$policy" "$root"

ref=$(dcb_git symbolic-ref --quiet --no-recurse HEAD) || dcb_die 'commit: HEAD must name a local branch'
case $ref in refs/heads/*) ;; *) dcb_die 'commit: HEAD must name a local branch' ;; esac
branch=${ref#refs/heads/}
dcb_git_require_topic "$branch" || exit 1
dcb_git_no_operation || exit 1
rc=0
base=$(dcb_git_branch_commit "$branch") || rc=$?
case $rc in
  0) ;;
  1) dcb_die 'commit: local branch must have a commit' ;;
  *) dcb_die 'commit: cannot resolve the current local branch ref' ;;
esac
unmerged=$(dcb_git ls-files --unmerged) || dcb_die 'commit: cannot inspect the index'
[ -z "$unmerged" ] || dcb_die 'commit: unmerged paths in the index'

umask 077
scratch_parent=$(dcb_physical_dir "${TMPDIR:-/tmp}") || dcb_die 'commit: invalid temporary directory'
case "$scratch_parent/" in "${DCB_GIT_ROOT%/}/"*) dcb_die 'commit: temporary directory must be outside the repository' ;; esac
work=$(mktemp -d "$scratch_parent/dcb-commit.XXXXXX") || dcb_die 'commit: cannot create private work directory'
trap 'rm -rf -- "$work"' EXIT
trap 'exit 1' HUP INT TERM
dcb_policy_list "$policy" secret_path > "$work/secrets" || dcb_die 'commit: cannot load secret paths'
dcb_policy_read_exceptions > "$work/default-exceptions" || dcb_die 'commit: cannot load read exceptions'
dcb_effective_read_exceptions "$work/secrets" "$work/default-exceptions" > "$work/exceptions" ||
  dcb_die 'commit: cannot prepare read exceptions'

os=$(dcb_os)
artifact_exists() {
  dcb_is_artifact_file "$DCB_GIT_ROOT" "$1" && [ -f "$DCB_GIT_ROOT/$1" ] &&
    { [ "$os" != windows ] || dcb_artifact_spelling "$DCB_GIT_ROOT" "$1" "$os"; }
}

for rel do
  case $rel in *.[Dd][Cc][Bb]-[Nn][Ee][Ww]) dcb_die "commit: unresolved proposal: $rel" ;; esac
  artifact_exists "$rel" ||
    dcb_die "commit: unsafe or missing regular file: $rel"
  result=0
  dcb_is_secret_path "$rel" "$work/secrets" "$work/exceptions" || result=$?
  case $result in
    0) dcb_die "commit: secret path blocked by policy: $rel (review the matching secret_path if it is too broad)" ;;
    1) ;;
    *) dcb_die 'commit: cannot check secret paths' 2 ;;
  esac
done
printf '%s\n' "$@" > "$work/files" || dcb_die 'commit: cannot prepare the file list'

# Adding a literal file can also remove an indexed directory below it or a file
# in place of its parent directory. Check both indexes before staging anything.
check_index_paths() {
  dcb_git ls-files --full-name > "$work/indexed-files" ||
    dcb_die 'commit: cannot list indexed paths'
  conflict=$(awk '
    FILENAME == ARGV[1] { requested[tolower($0)] = $0; next }
    {
      entry = $0
      # Git quotes unusual names, but the ASCII prefix of a canonical artifact
      # stays literal inside the opening quote.
      sub(/^"/, "", entry)
      path = tolower(entry)
      if (path in requested && entry != requested[path]) { print requested[path]; exit }
      parent = path
      while (sub("/[^/]*$", "", parent)) {
        if (parent in requested) { print requested[parent]; exit }
      }
      for (file in requested) {
        if (index(file, path "/") == 1) { print requested[file]; exit }
      }
    }
  ' "$work/files" "$work/indexed-files") || dcb_die 'commit: cannot compare indexed paths'
  [ -z "$conflict" ] || dcb_die "commit: indexed path conflicts with requested file: $conflict"
}

check_ignored() {
  rc=0
  ignored=$(dcb_git check-ignore --stdin < "$work/files") || rc=$?
  case $rc in
    0) dcb_die "commit: requested files are ignored by Git: $ignored" ;;
    1) ;;
    *) dcb_die 'commit: cannot check ignored paths' ;;
  esac
}

add_files() {
  for rel do
    artifact_exists "$rel" || dcb_die "commit: unsafe or missing regular file: $rel"
  done
  dcb_git --literal-pathspecs add -- "$@" >&2 || return 1
  for rel do
    case $rel in
      .githooks/pre-commit | .githooks/pre-merge-commit | .githooks/pre-push)
        dcb_git --literal-pathspecs add --chmod=+x -- "$rel" >&2 || return 1
        ;;
    esac
  done
}

private_add() (
  GIT_INDEX_FILE="$work/index"
  export GIT_INDEX_FILE
  dcb_git -c core.splitIndex=false read-tree "$base" || exit 1
  check_index_paths
  check_ignored
  add_files "$@" || exit 1
  dcb_git --literal-pathspecs ls-files --stage -- "$@" > "$work/private-entries"
)

check_current_branch() {
  [ "$(dcb_git symbolic-ref --quiet --no-recurse HEAD)" = "$ref" ] &&
    [ "$(dcb_git_branch_commit "$branch")" = "$base" ] ||
    dcb_die 'commit: current branch changed during preparation'
  dcb_git_no_operation || exit 1
}

# The isolated index contains only the commit base and explicitly selected changes.
# Stage the same files in the real index so unrelated staged changes stay intact.
check_index_paths
check_ignored
private_add "$@" || exit 1
check_current_branch
add_files "$@" || exit 1
dcb_git --literal-pathspecs ls-files --stage -- "$@" > "$work/real-entries" || exit 1
cmp -s "$work/private-entries" "$work/real-entries" ||
  dcb_die 'commit: staged entries changed between the private and real indexes'
check_current_branch
(
  GIT_INDEX_FILE="$work/index"
  export GIT_INDEX_FILE
  dcb_git -c core.splitIndex=false commit --quiet -m "$message" >&2
) || exit 1
dcb_git rev-parse --short HEAD || exit 1
