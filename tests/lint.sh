#!/bin/sh
# Repository lint: security gate for skill scripts.
#
# Usage: sh tests/lint.sh [DIR...]
#   Default DIRs (relative to the repo root, i.e. the parent of this script's directory):
#   skills/*/scripts skills/*/templates/common (missing ones are skipped).
#   Scans *.sh files and extension-less files under any githooks/ directory.
#   Lines whose first non-blank character is '#' are ignored.
#   Output: "lint: <check>: <file>:<line>: <text>" per hit.
#   Exit: 0 clean, 1 at least one hit, 2 usage error (explicit DIR missing).
#
# Portable on purpose: POSIX sh, ERE with explicit word boundaries (no grep -w, \b, -P).
#
# Accepted heuristic limits (this is a text lint, not a shell parser):
#   - False positives: prose inside strings that follows if/then/do/while and a tool name
#     (e.g. "then curl ..." inside a message) can be flagged.
#   - False negatives: indirect forms (c=curl; "$c" ...), find -exec <tool>, assignments with a
#     quoted space (FOO="a b" curl), line continuations.
#   - outside_root covers > >> mkdir cp mv touch only; tee, ln, install and dd are not covered.
set -eu

TMP="$(mktemp -d "${TMPDIR:-/tmp}/dcb-lint.XXXXXX")" || exit 3
trap 'rm -rf "$TMP"' EXIT
trap 'exit 3' HUP INT TERM
LIST="$TMP/files"
ALL="$TMP/all"
NUM="$TMP/num"
HITS="$TMP/hits"
: > "$LIST"

# Dirs to scan.
if [ "$#" -gt 0 ]; then
  for a in "$@"; do
    if [ ! -d "$a" ]; then
      printf 'lint: no such directory: %s\n' "$a" >&2
      exit 2
    fi
  done
  DIRS_ARGS=1
else
  DIRS_ARGS=0
fi

scan_dir() {
  find "$1" -type f -name '*.sh' >> "$LIST"
  find "$1" -type d -name githooks > "$TMP/hookdirs"
  while IFS= read -r g; do
    find "$g" -type f ! -name '*.*' >> "$LIST"
  done < "$TMP/hookdirs"
}

if [ "$DIRS_ARGS" -eq 1 ]; then
  for a in "$@"; do
    scan_dir "$a"
  done
else
  case $0 in
    */*) SELF_DIR="${0%/*}" ;;
    *) SELF_DIR=. ;;
  esac
  ROOT="$(cd "$SELF_DIR/.." && pwd)" || exit 3
  for d in "$ROOT"/skills/*/scripts "$ROOT"/skills/*/templates/common; do
    [ -d "$d" ] || continue
    scan_dir "$d"
  done
fi

# Command position: line start, after ; | & ( ) ` { ! (case arm, negation), or after a shell
# keyword (then do else if elif while until); then optional VAR=val assignments, wrapper words
# (time nohup command exec; env sudo xargs nice timeout N, which may take options), and a path
# prefix. 'command' takes no options here, so 'command -v curl' (existence check) stays clean.
P='(^[0-9]+:|[;|&(`{)!]|(^[0-9]+:|[^A-Za-z0-9_])(then|do|else|if|elif|while|until))[[:space:]]*(([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*|time|nohup|command|exec|(env|sudo|xargs|nice)([[:space:]]+-[^[:space:]]+([[:space:]]+[0-9]+)?)*|timeout([[:space:]]+-[^[:space:]]+([[:space:]]+[A-Z]+)?)*[[:space:]]+[0-9]+[a-z]?)[[:space:]]+)*([A-Za-z0-9_./~-]*/)?'
# git invocation (optionally with a path prefix) with global options (-C dir, -c k=v, --opt[=v]).
GIT='(^|[^A-Za-z0-9_.-])git([[:space:]]+(-[Cc][[:space:]]+[^[:space:]]+|--[A-Za-z-]+(=[^[:space:]]*)?))*[[:space:]]+'
# Targets outside the repository (regex text: the $ must stay literal).
# shellcheck disable=SC2016
OUT='(\$HOME|\$\{HOME|~/|\$APPDATA|\$\{APPDATA)'
QUOTE="[\"']?"

FOUND=0

# report <check> <pattern> <file>: print every hit of <pattern> in $NUM.
report() {
  rc=0
  grep -E -e "$2" "$NUM" > "$HITS" || rc=$?
  if [ "$rc" -gt 1 ]; then
    printf 'lint: internal error: grep failed on %s\n' "$3" >&2
    exit 3
  fi
  if [ -s "$HITS" ]; then
    LINT_CHECK="$1" LINT_FILE="$3" awk '{
      i = index($0, ":")
      printf "lint: %s: %s:%s: %s\n", ENVIRON["LINT_CHECK"], ENVIRON["LINT_FILE"], substr($0, 1, i - 1), substr($0, i + 1)
    }' "$HITS"
    FOUND=1
  fi
}

check_file() {
  f="$1"
  rc=0
  grep -n '' "$f" > "$ALL" || rc=$?
  if [ "$rc" -gt 1 ]; then
    printf 'lint: cannot read: %s\n' "$f" >&2
    exit 3
  fi
  # Number first (real line numbers), then drop comment-only lines.
  rc=0
  grep -Ev '^[0-9]+:[[:space:]]*#' "$ALL" > "$NUM" || rc=$?
  [ "$rc" -le 1 ] || exit 3

  report network "${P}(curl|wget|nc|ncat|ssh|scp|rsync)([^A-Za-z0-9_./:-]|\$)" "$f"
  report network "${GIT}(clone|fetch|pull|push)([^A-Za-z0-9_-]|\$)" "$f"
  report eval '(^|[^A-Za-z0-9_])eval([^A-Za-z0-9_]|$)' "$f"
  report git_ops "${GIT}(stash|reset|rebase)([^A-Za-z0-9_-]|\$)" "$f"
  report git_ops '--no-verify' "$f"
  report git_global "${GIT}config[[:space:]]+([^;|&]*[[:space:]])?--(global|system)([^A-Za-z0-9_-]|\$)" "$f"
  report nonportable '(^|[^A-Za-z0-9_])sed[[:space:]]+([^;|&]*[[:space:]])?(-[A-Za-z]*i[A-Za-z]*|--in-place)([^A-Za-z0-9_-]|$)' "$f"
  report nonportable '(^|[^A-Za-z0-9_])readlink[[:space:]]+-[A-Za-z]*f' "$f"
  report nonportable '(^|[^A-Za-z0-9_])realpath([^A-Za-z0-9_]|$)' "$f"
  report nonportable '(^|[^A-Za-z0-9_])grep([[:space:]]+-[A-Za-z]+)*[[:space:]]+(-[A-Za-z]*P|--perl-regexp)' "$f"
  report nonportable "${P}stat([^A-Za-z0-9_]|\$)" "$f"
  report nonportable '(^|[^A-Za-z0-9_])echo[[:space:]]+-[en]+([[:space:]]|$)' "$f"
  report nonportable '(^[0-9]+:|[[:space:];|&(!])\[\[[[:space:]]' "$f"
  report nonportable "${P}source[[:space:]]" "$f"
  report nonportable '<<<' "$f"
  report nonportable '(^[0-9]+:|[[:space:]=(;|&<>])\$'"'" "$f"
  report nonportable '(^|[^A-Za-z0-9_])find[[:space:]].*-print0' "$f"
  report outside_root ">>?[[:space:]]*${QUOTE}${OUT}" "$f"
  report outside_root "${P}(mkdir|cp|mv|touch)([[:space:]]+[^;|&]*)?[[:space:]\"']${OUT}" "$f"
}

sort -u "$LIST" > "$TMP/sorted"
while IFS= read -r file; do
  check_file "$file"
done < "$TMP/sorted"

[ "$FOUND" -eq 0 ] || exit 1
exit 0
