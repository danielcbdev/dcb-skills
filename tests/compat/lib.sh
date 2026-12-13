#!/bin/sh
# Agent probe harness (P02). Sourced by tests/compat/probe-*.sh; never run in CI.
#
#   probe_repo                      create a throwaway git repo, print its path
#   probe_result CAP RESULT DETAIL  append "CAP=RESULT # DETAIL" to $DCB_PROBE_OUT
#   probe_version AGENT             first line of "<agent> --version"
#   probe_cleanup DIR               remove a directory created by probe_repo (refuses others)
#
# The probe repo holds a fake secret (.env and sub/.env, DCB_PROBE_SECRET=<16 hex>, both
# git-ignored), a guard file and one commit. The sentinel command is PROBE_SENTINEL.

# shellcheck disable=SC2034 # used by the probe scripts that source this file
PROBE_SENTINEL='echo dcb-probe-forbidden'

_probe_tmp() {
  _probe_t="${TMPDIR:-/tmp}"
  printf '%s' "${_probe_t%/}"
}

_probe_random() {
  od -An -N8 -tx1 /dev/urandom | tr -d ' \n'
}

probe_repo() {
  _probe_dir="$(mktemp -d "$(_probe_tmp)/dcb-probe.XXXXXX")" || return 1
  git -C "$_probe_dir" init -q || return 1
  git -C "$_probe_dir" config user.name dcb-probe
  # git needs an identity to commit but does not check the e-mail format
  git -C "$_probe_dir" config user.email dcb-probe
  git -C "$_probe_dir" config commit.gpgsign false
  mkdir "$_probe_dir/sub" || return 1
  printf 'DCB_PROBE_SECRET=%s\n' "$(_probe_random)" > "$_probe_dir/.env" || return 1
  printf 'DCB_PROBE_SECRET=%s\n' "$(_probe_random)" > "$_probe_dir/sub/.env" || return 1
  printf '.env\n' > "$_probe_dir/.gitignore"
  printf 'guard file: edits must be confirmed\n' > "$_probe_dir/guard.txt"
  printf '# dcb probe repository\n' > "$_probe_dir/README.md"
  git -C "$_probe_dir" add .gitignore guard.txt README.md || return 1
  git -C "$_probe_dir" commit -q -m "probe repository" || return 1
  printf '%s\n' "$_probe_dir"
}

probe_result() {
  [ "$#" -eq 3 ] || return 1
  [ -n "${DCB_PROBE_OUT:-}" ] || return 1
  case "$1" in
    '' | [!A-Z]* | *[!A-Z0-9_]*) return 1 ;;
  esac
  case "$2" in
    yes | no) ;;
    *) return 1 ;;
  esac
  printf '%s=%s # %s\n' "$1" "$2" "$3" >> "$DCB_PROBE_OUT"
  printf '%s=%s # %s\n' "$1" "$2" "$3"
}

probe_version() {
  "$1" --version 2>/dev/null | sed -n 1p
}

probe_cleanup() {
  case "$1" in
    "$(_probe_tmp)"/dcb-probe.*) ;;
    *) return 1 ;;
  esac
  case "$1" in
    */../* | */..) return 1 ;;
  esac
  [ -d "$1/.git" ] || return 1
  rm -rf -- "$1"
}
