#!/bin/sh
# Create the approved setup branch from the policy's local integration branch.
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

usage='branch: usage: branch.sh --policy POLICY ROOT NAME [--allow-dirty STAGING] [--unborn]'
[ "$#" -ge 4 ] && [ "$1" = --policy ] || dcb_die "$usage"
policy=$2
root=$3
name=$4
shift 4
allow_dirty=no
unborn=no
while [ "$#" -gt 0 ]; do
  case $1 in
    --allow-dirty)
      [ "$allow_dirty" = no ] && [ "$#" -ge 2 ] || dcb_die "$usage"
      allow_dirty=yes
      stage=$2
      shift
      ;;
    --unborn)
      [ "$unborn" = no ] || dcb_die "$usage"
      unborn=yes
      ;;
    *) dcb_die "$usage" ;;
  esac
  shift
done

dcb_git_setup branch "$policy" "$root"
# Validate the literal ref without allowing check-ref-format to expand @{-n}.
case $name in '' | -* | HEAD | @) dcb_die 'branch: invalid branch name' ;; esac
dcb_git check-ref-format "refs/heads/$name" || dcb_die 'branch: invalid branch name'
dcb_git_require_topic "$name" || exit 1
dcb_git_no_operation || exit 1

# Include stderr so a ref enumeration warning cannot be mistaken for an empty branch list.
refs=$(dcb_git for-each-ref --format='%(refname)' refs/heads/ 2>&1) ||
  dcb_die "branch: cannot list local branches: $refs"
candidate=$(dcb_git_fold "refs/heads/$name") || dcb_die 'branch: cannot compare branch names'
folded_refs=$(dcb_git_fold "$refs") || dcb_die 'branch: cannot compare branch names'
while IFS= read -r existing; do
  case $existing in
    '') continue ;;
    refs/heads/*) ;;
    *) dcb_die "branch: cannot list local branches: $refs" ;;
  esac
  case "$existing/" in "$candidate/"*) dcb_die "branch: branch already exists or conflicts: $name" ;; esac
  case "$candidate/" in "$existing/"*) dcb_die "branch: branch already exists or conflicts: $name" ;; esac
done <<EOF_REFS
$folded_refs
EOF_REFS

# An unresolved loose ref can be absent from for-each-ref.
candidate_path=$(dcb_git rev-parse --path-format=absolute --git-path "refs/heads/$name") ||
  dcb_die 'branch: cannot inspect candidate ref'
if [ -e "$candidate_path" ] || [ -L "$candidate_path" ]; then
  dcb_die "branch: branch already exists or conflicts: $name"
fi

# Git may refresh tracked content through a configured clean or process filter
# while reading status. Suppress those external filters for the read-only check.
branch_status() (
  rc=0
  filters=$(dcb_git config --name-only --get-regexp '^filter\..*\.(clean|smudge|process|required)$') || rc=$?
  [ "$rc" -le 1 ] || dcb_die 'branch: cannot inspect Git filters for status'
  while IFS= read -r key; do
    [ -n "$key" ] || continue
    driver=${key#filter.}
    driver=${driver%.*}
    case $driver in '' | *[!A-Za-z0-9._-]*) dcb_die 'branch: cannot safely check status with this Git filter name' ;; esac
    case $key in
      *.required) set -- -c "$key=false" "$@" ;;
      *) set -- -c "$key=" "$@" ;;
    esac
  done <<EOF_FILTERS
$filters
EOF_FILTERS
  GIT_OPTIONAL_LOCKS=0
  export GIT_OPTIONAL_LOCKS
  dcb_git "$@"
)

check_dirty() (
  if [ "$allow_dirty" = no ]; then
    changes=$(branch_status status --porcelain=v1 --no-renames --untracked-files=no) ||
      dcb_die 'branch: cannot determine whether the worktree is dirty'
    [ -z "$changes" ] || dcb_die 'branch: dirty worktree'
    return 0
  fi

  stage_dir=$(dcb_git_physical_dir "$stage") || dcb_die 'branch: staging must be a directory'
  case "$stage_dir/" in "${DCB_GIT_ROOT%/}/"*) dcb_die 'branch: staging must be outside the repository' ;; esac
  manifest=.dcb-manifest
  dcb_is_artifact_file "$stage_dir" "$manifest" && [ -f "$stage_dir/$manifest" ] ||
    dcb_die 'branch: missing or unsafe staging manifest'
  grep -qxF 'managed docs/ai/policy.conf' "$stage_dir/$manifest" ||
    dcb_die 'branch: staging manifest lacks the managed policy'
  set --
  while IFS= read -r row || [ -n "$row" ]; do
    case $row in managed\ * | seed\ * | block\ *) ;; *) dcb_die 'branch: invalid manifest row' ;; esac
    rel=${row#* }
    dcb_is_artifact_file "$stage_dir" "$rel" && [ -f "$stage_dir/$rel" ] ||
      dcb_die 'branch: invalid file in staging manifest'
    set -- "$@" ":(icase,literal)$rel" ":(icase,literal)$rel.dcb-new"
  done < "$stage_dir/$manifest"

  changes=$(branch_status status --porcelain=v1 --no-renames --untracked-files=all --ignored=traditional -- "$@") ||
    dcb_die 'branch: cannot determine whether the worktree has a dirty path collision'
  [ -z "$changes" ] || dcb_die 'branch: dirty path collision with a staged artifact'
)

if [ "$unborn" = yes ]; then
  integration_name=$(dcb_git check-ref-format --branch "$DCB_GIT_INTEGRATION" 2> /dev/null) ||
    dcb_die 'branch: invalid integration branch name'
  [ "$integration_name" = "$DCB_GIT_INTEGRATION" ] ||
    dcb_die 'branch: invalid integration branch name'
  integration_ref=$(dcb_git_fold "refs/heads/$DCB_GIT_INTEGRATION") ||
    dcb_die 'branch: cannot compare branch names'
  case "$candidate/" in "$integration_ref/"*) dcb_die 'branch: branch conflicts with integration ref' ;; esac
  case "$integration_ref/" in "$candidate/"*) dcb_die 'branch: branch conflicts with integration ref' ;; esac
  protected=$(dcb_git_fold "$DCB_GIT_PROTECTED") || dcb_die 'branch: cannot compare branch names'
  while IFS= read -r protected_name; do
    [ "$integration_ref" != "refs/heads/$protected_name" ] ||
      dcb_die 'branch: unborn integration branch is protected'
  done <<EOF_PROTECTED
$protected
EOF_PROTECTED
  head_ref=$(dcb_git symbolic-ref -q --no-recurse HEAD) ||
    dcb_die 'branch: unborn setup requires a symbolic HEAD'
  case $head_ref in refs/heads/*) ;; *) dcb_die 'branch: unrecognized HEAD ref' ;; esac
  dcb_git check-ref-format "$head_ref" || dcb_die 'branch: unrecognized HEAD ref'
  [ -z "$refs" ] || dcb_die 'branch: unborn setup requires no existing local branch'
  # An unresolved HEAD or another unresolved loose ref is distinct from an absent ref.
  heads_dir=$(dcb_git rev-parse --path-format=absolute --git-path refs/heads) ||
    dcb_die 'branch: cannot inspect local refs'
  if [ -e "$heads_dir" ] || [ -L "$heads_dir" ]; then
    [ -d "$heads_dir" ] && [ ! -L "$heads_dir" ] || dcb_die 'branch: cannot inspect local refs'
    loose_refs=$(find "$heads_dir" ! -type d -print) || dcb_die 'branch: cannot inspect local refs'
    [ -z "$loose_refs" ] || dcb_die 'branch: unborn setup requires no existing local branch'
  fi
  indexed=$(dcb_git ls-files --stage) || dcb_die 'branch: cannot inspect the index'
  [ -z "$indexed" ] || dcb_die 'branch: unborn setup requires an empty index'
  check_dirty || exit 1

  dcb_git symbolic-ref HEAD "refs/heads/$DCB_GIT_INTEGRATION" || exit 1
  dcb_git commit --quiet --allow-empty -m 'chore: initial commit' >&2 || exit 1
fi

rc=0
base=$(dcb_git_branch_commit "$DCB_GIT_INTEGRATION") || rc=$?
case $rc in
  0) ;;
  1) dcb_die "branch: missing local integration branch: $DCB_GIT_INTEGRATION" ;;
  *) dcb_die "branch: cannot resolve local integration ref: $DCB_GIT_INTEGRATION" ;;
esac
if [ "$unborn" = no ]; then
  check_dirty || exit 1
fi
short=$(dcb_git rev-parse --short "$base") || dcb_die 'branch: cannot abbreviate integration commit'
dcb_git switch --quiet --no-overwrite-ignore --no-recurse-submodules -c "$name" "$base" >&2 || exit 1
printf 'branch %s from %s@%s\n' "$name" "$DCB_GIT_INTEGRATION" "$short"
