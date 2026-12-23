#!/bin/sh
# Print the decisions, questions and next numbers of a project, without writing.
# Usage: scan.sh ROOT
# Exit: 0 done; 1 invalid root or policy, or a Git failure; 2 usage; 3 not set up (no docs/ai
# record, a symlink, or an oversized record); 4 a Git operation is in progress.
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
# shellcheck source=lib/decide.sh
# shellcheck disable=SC1091
. "$DCB_LIB/decide.sh"

[ "$#" -eq 1 ] || dcb_die 'scan: usage: scan.sh ROOT' 2
rc=0
dcb_decide_scan "$1" || rc=$?
exit "$rc"
