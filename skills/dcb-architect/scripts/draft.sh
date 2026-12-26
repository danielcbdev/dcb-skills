#!/bin/sh
# Create the design document with its fixed lines, before the interview. Never replaces a file,
# never stages or commits.
# Usage: draft.sh ROOT PATH --use new|change|capacity
# PATH is relative to ROOT; missing folders are created. DCB_TODAY replaces the date.
# Output: draft=created and path=, or draft=refused and reason=position|unsafe|not-markdown|secret|
# ignored|exists.
# Exit: 0 done; 1 invalid root, policy or date, or a failure; 2 usage; 4 a Git operation is in
# progress; 5 refused, with nothing changed.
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
# shellcheck source=lib/architect.sh
# shellcheck disable=SC1091
. "$DCB_LIB/architect.sh"

usage() {
  dcb_die 'draft: usage: draft.sh ROOT PATH --use new|change|capacity' 2
}

# refuse REASON: report and stop. Nothing has been written before any call.
refuse() {
  dcb_kv draft refused
  dcb_kv reason "$1"
  exit 5
}

[ "$#" -eq 4 ] && [ "$3" = --use ] || usage
path=$2
use=$4
case $use in new | change | capacity) ;; *) usage ;; esac
dcb_learn_open "$1" draft
root=$DCB_GIT_ROOT

dcb_architect_position
if ! dcb_git_no_operation; then exit 4; fi
[ "$DCB_ARCH_WRITE" = yes ] || refuse position

tmp=$(dcb_tmpdir) || dcb_die 'draft: cannot create a temporary directory'
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
reason=$(dcb_architect_path_reason "$path" "$tmp") || exit 1
[ -z "$reason" ] || refuse "$reason"
path=$(dcb_architect_normal_path "$path")
file=$root/$path
[ ! -e "$file" ] || refuse exists

today=${DCB_TODAY:-}
if [ -z "$today" ]; then
  today=$(date +%Y-%m-%d) || dcb_die 'draft: cannot read the date'
fi
case $today in
  [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;;
  *) dcb_die 'draft: invalid date (DCB_TODAY must be YYYY-MM-DD)' ;;
esac
head=$(dcb_git rev-parse --verify --quiet 'HEAD^{commit}') || head=none

case $path in
  */*) [ -d "${file%/*}" ] || mkdir -p -- "${file%/*}" || dcb_die 'draft: cannot create the folder' ;;
esac
# With -C the shell does not open a file that is there, so one that appeared since the check above
# stays as it is.
created=no
written=no
set -C
{
  created=yes
  printf '%s\n' '# Design' '' \
    '<!-- dcb-architect:design -->' \
    '- Status: draft' \
    "- Use: $use" \
    "- Date: $today" \
    "- Read at: $head" '' \
    '<!-- dcb-architect:map' \
    '-->' \
    '<!-- dcb-architect:diagram:start -->' \
    '<!-- dcb-architect:diagram:end -->' '' \
    '<!-- dcb-architect:open -->' >&3 && written=yes
} 2> /dev/null 3> "$file" || :
set +C
if [ "$created" = no ]; then
  [ ! -e "$file" ] && [ ! -L "$file" ] || refuse exists
  dcb_die 'draft: cannot create the document'
fi
[ "$written" = yes ] || dcb_die 'draft: cannot write the document'

dcb_kv draft created
dcb_kv path "$path"
