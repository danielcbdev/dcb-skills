#!/bin/sh
# Run bats files several at a time and prove that no test was left out. CI only: `make test` is
# enough on a developer machine.
# Usage: sh tests/run-files.sh JOBS LOGS FILE...
#   JOBS   how many files run at once
#   LOGS   a new folder for one .tap log per file
# The runs stay in the foreground of xargs: a background job ignores SIGINT, and then the signal
# tests skip. Such a skip is an error here.
# Exit: 0 when every test of every file ran and passed; 1 otherwise; 2 usage.
set -eu

if [ "$#" -lt 3 ]; then
  printf '%s\n' 'usage: sh tests/run-files.sh JOBS LOGS FILE...' >&2
  exit 2
fi
jobs=$1
logs=$2
shift 2
mkdir "$logs"
export logs

status=0
# shellcheck disable=SC2016 # expanded by the inner shell
printf '%s\n' "$@" | xargs -P "$jobs" -n 1 sh -c '
  log="$logs/${1##*/}.tap"
  start=$(date +%s)
  result=passed
  bats --tap "$1" > "$log" 2>&1 || result=FAILED
  printf "%s: %s in %ss\n" "$1" "$result" "$(($(date +%s) - start))"
  [ "$result" = passed ]
' _ || status=1

cat "$logs"/*.tap
printf '\nFailed tests:\n'
grep -h '^not ok ' "$logs"/*.tap || printf 'none\n'
expected=$(bats --count "$@")
ran=$(cat "$logs"/*.tap | grep -cE '^(not )?ok [0-9]' || true)
printf 'Tests: %s of %s\n' "$ran" "$expected"
if [ "$ran" -ne "$expected" ]; then
  printf 'Some tests did not run.\n' >&2
  status=1
fi
if grep -h 'SIGINT is ignored' "$logs"/*.tap; then
  printf 'The signal tests were skipped.\n' >&2
  status=1
fi
exit "$status"
