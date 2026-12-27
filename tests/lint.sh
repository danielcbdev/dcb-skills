#!/bin/sh
# Repository lint: security gate for skill scripts.
#
# Usage: sh tests/lint.sh [DIR...]
#   Default DIRs (relative to the repo root, i.e. the parent of this script's directory):
#   skills/*/scripts skills/*/templates/common tests/unit (missing ones are skipped).
#   Scans *.sh files and extension-less files under any githooks/ directory. *.bats files get
#   one check only (bats_negation): a line starting with '! ' must end in '|| false' (or
#   'false; }'), because a negated command that is not the last of a test never fails it.
#   Lines whose first non-blank character is '#' are ignored.
#   Output: "lint: <check>: <file>:<line>: <text>" per hit.
#   Exit: 0 clean, 1 at least one hit, 2 usage error (explicit DIR missing).
#
# Portable on purpose: POSIX sh, ERE with explicit word boundaries (no grep -w, \b, -P).
#
# Accepted heuristic limits (this is a text lint, not a shell parser):
#   - False positives: prose inside strings that follows if/then/do/while and a tool name
#     (e.g. "then curl ..." inside a message) can be flagged; so can a commit message that
#     contains a word starting with "-" and an "n" (git commit -m "x -n y").
#   - False negatives: indirect forms (c=curl; "$c" ...), find -exec <tool>, assignments with a
#     quoted space (FOO="a b" curl), line continuations, upper-case Windows names (CURL.EXE),
#     git network forms other than clone/fetch/pull/push/ls-remote/remote update/submodule
#     update|add (e.g. git archive --remote, git submodule foreach), destructive git forms
#     other than those checked (e.g. git restore, git checkout -- <path>, git branch -D,
#     git update-ref, git reflog expire, git gc --prune), hook bypass through the environment
#     (GIT_CONFIG_PARAMETERS, GIT_CONFIG_COUNT/KEY_n/VALUE_n) or through the value written by
#     git config core.hooksPath.
#   - outside_root covers redirections (> >> >|) and mkdir cp mv touch tee ln install rm rmdir dd
#     whose target names a home-family variable ($HOME $CODEX_HOME $CLAUDE_CONFIG_DIR
#     $XDG_*_HOME $USERPROFILE $APPDATA $LOCALAPPDATA) or starts with ~/; other writers (awk,
#     printf -v, chmod...) and absolute paths (/etc/...) are not covered.
set -eu

TMP="$(mktemp -d "${TMPDIR:-/tmp}/dcb-lint.XXXXXX")" || exit 3
trap 'rm -rf "$TMP"' EXIT
trap 'exit 3' HUP INT TERM
LIST="$TMP/files"
ALL="$TMP/all"
NUM="$TMP/num"
HITS="$TMP/hits"
BLIST="$TMP/bats-files"
: > "$LIST"
: > "$BLIST"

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
  find "$1" -type f -name '*.bats' >> "$BLIST"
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
  for d in "$ROOT"/skills/*/scripts "$ROOT"/skills/*/templates/common "$ROOT"/tests/unit; do
    [ -d "$d" ] || continue
    scan_dir "$d"
  done
fi

# Command position: line start, after ; | & ( ) ` { ! (case arm, negation), or after a shell
# keyword (then do else if elif while until); then optional VAR=val assignments, wrapper words
# (time nohup command [-p] exec; env sudo xargs nice timeout N, which may take options; each
# with an optional path prefix such as /usr/bin/env), and a path prefix. 'command' takes only
# -p here, so 'command -v curl' (existence check) stays clean.
P='(^[0-9]+:|[;|&(`{)!]|(^[0-9]+:|[^A-Za-z0-9_])(then|do|else|if|elif|while|until))[[:space:]]*(([A-Za-z_][A-Za-z0-9_]*=[^[:space:]]*|([A-Za-z0-9_./~-]*/)?(time|nohup|command([[:space:]]+-p)?|exec|(env|sudo|xargs|nice)([[:space:]]+-[^[:space:]]+([[:space:]]+[0-9]+)?)*|timeout([[:space:]]+-[^[:space:]]+([[:space:]]+[A-Z]+)?)*[[:space:]]+[0-9]+[a-z]?))[[:space:]]+)*([A-Za-z0-9_./~-]*/)?'
# The git command word: git itself (optionally .exe) and the skill scripts' wrapper functions
# (dcb_git in lib/git-ops.sh, dgit in detect.sh, branch_status in branch.sh). Add a new git wrapper here and every git rule
# below covers it.
GITCMD='(git(\.exe)?|dcb_git|dgit|branch_status)'
# git invocation (optionally with a path prefix) with global options (-C dir, -c k=v, --opt[=v]).
GIT='(^|[^A-Za-z0-9_.-])'"$GITCMD"'([[:space:]]+(-[Cc][[:space:]]+[^[:space:]]+|--[A-Za-z-]+(=[^[:space:]]*)?))*[[:space:]]+'
# Any git invocation, followed by anything up to a whitespace (for options anywhere).
GITANY='(^|[^A-Za-z0-9_.-])'"$GITCMD"'[[:space:]]([^;|&]*[[:space:]])?'
# core.hooksPath in any case (git config keys are case-insensitive).
HOOKSPATH='[Cc][Oo][Rr][Ee]\.[Hh][Oo][Oo][Kk][Ss][Pp][Aa][Tt][Hh]'
# Home-family variables: targets outside the repository wherever they appear in a target word
# (regex text: the $ must stay literal). The trailing boundary keeps $HOMEPAGE clean.
# shellcheck disable=SC2016
OUTVAR='\$\{?(HOME|CODEX_HOME|CLAUDE_CONFIG_DIR|XDG_[A-Z]+_HOME|USERPROFILE|APPDATA|LOCALAPPDATA)([^A-Za-z0-9_]|$)'
# Redirection operator (> >> >|) and optional blanks before the target word.
REDIR='>[>|]?[[:space:]]*'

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

  report network "${P}(curl|wget|nc|ncat|ssh|scp|rsync)(\.exe)?([^A-Za-z0-9_./:-]|\$)" "$f"
  report network "${GIT}(clone|fetch|pull|push|ls-remote)([^A-Za-z0-9_-]|\$)" "$f"
  report network "${GIT}remote([[:space:]]+-[^[:space:]]+)*[[:space:]]+update([^A-Za-z0-9_-]|\$)" "$f"
  report network "${GIT}submodule([[:space:]]+-[^[:space:]]+)*[[:space:]]+(update|add)([^A-Za-z0-9_-]|\$)" "$f"
  report network '/dev/(tcp|udp)/' "$f"
  report eval '(^|[^A-Za-z0-9_])eval([^A-Za-z0-9_]|$)' "$f"
  report git_ops "${GIT}(stash|reset|rebase|clean|filter-branch)([^A-Za-z0-9_-]|\$)" "$f"
  # dcb-ship is the only skill that merges: update.sh brings the integration branch
  # into the unit, merge.sh merges the approved unit into the integration branch.
  case $f in
    */skills/dcb-ship/scripts/update.sh | */skills/dcb-ship/scripts/merge.sh | \
      skills/dcb-ship/scripts/update.sh | skills/dcb-ship/scripts/merge.sh) ;;
    *) report git_ops "${GIT}merge([^A-Za-z0-9_-]|\$)" "$f" ;;
  esac
  report git_ops '--no-verify' "$f"
  # -n is --no-verify for commit (also bundled: -nm, -an); --amend rewrites history.
  report git_ops "${GIT}commit([[:space:]]+[^;|&]*)?[[:space:]](-[A-Za-z]*n[A-Za-z]*|--amend)([[:space:]=]|\$)" "$f"
  report git_ops "${GIT}(checkout|switch)([[:space:]]+[^;|&]*)?[[:space:]](-[A-Za-z]*f[A-Za-z]*|--force|--discard-changes)([[:space:]=]|\$)" "$f"
  # A per-command hooks path override disables the project's hooks.
  report git_ops "${GITANY}(-c[[:space:]]+|--config-env[[:space:]=]+)[\"']?${HOOKSPATH}=" "$f"
  report git_global "${GIT}config[[:space:]]+([^;|&]*[[:space:]])?(--(global|system|file)|-f)([^A-Za-z0-9_-]|\$)" "$f"
  report nonportable '(^|[^A-Za-z0-9_])sed[[:space:]]+([^;|&]*[[:space:]])?(-[A-Za-z]*i[A-Za-z]*|--in-place)([^A-Za-z0-9_-]|$)' "$f"
  report nonportable '(^|[^A-Za-z0-9_])readlink[[:space:]]+-[A-Za-z]*f' "$f"
  # dirname is an external command: scripts run before PATH is sanitized. Use ${0%/*} (or ${x%/*}).
  report no_dirname "${P}dirname([^A-Za-z0-9_]|\$)" "$f"
  report nonportable '(^|[^A-Za-z0-9_])realpath([^A-Za-z0-9_]|$)' "$f"
  report nonportable '(^|[^A-Za-z0-9_])grep([[:space:]]+-[A-Za-z]+)*[[:space:]]+(-[A-Za-z]*P|--perl-regexp)' "$f"
  report nonportable "${P}stat([^A-Za-z0-9_]|\$)" "$f"
  report nonportable '(^|[^A-Za-z0-9_])echo[[:space:]]+-[en]+([[:space:]]|$)' "$f"
  report nonportable '(^[0-9]+:|[[:space:];|&(!])\[\[[[:space:]]' "$f"
  report nonportable "${P}source[[:space:]]" "$f"
  report nonportable '<<<' "$f"
  report nonportable '(^[0-9]+:|[[:space:]=(;|&<>])\$'"'" "$f"
  report nonportable '(^|[^A-Za-z0-9_])find[[:space:]].*-print0' "$f"
  # Redirection target word: a home-family variable anywhere in it, unquoted or inside a
  # double-quoted part (which may hold spaces), or a leading ~/.
  report outside_root "${REDIR}[^[:space:];|&<>]*${OUTVAR}" "$f"
  report outside_root "${REDIR}[^[:space:];|&<>\"]*\"[^\"]*${OUTVAR}" "$f"
  report outside_root "${REDIR}[\"']?~/" "$f"
  report outside_root "${P}(mkdir|cp|mv|touch|tee|ln|install|rm|rmdir|dd)([[:space:]][^;|&]*)?(${OUTVAR}|[[:space:]\"'=]~/)" "$f"
}

# check_bats <file>: a line that starts with "! " must end in "|| false" (or "false; }").
check_bats() {
  f="$1"
  rc=0
  grep -n '' "$f" > "$ALL" || rc=$?
  if [ "$rc" -gt 1 ]; then
    printf 'lint: cannot read: %s\n' "$f" >&2
    exit 3
  fi
  rc=0
  grep -E '^[0-9]+:[[:space:]]*! ' "$ALL" > "$HITS" || rc=$?
  [ "$rc" -le 1 ] || exit 3
  rc=0
  grep -Ev '(\|\| false|false; \})[[:space:]]*$' "$HITS" > "$NUM" || rc=$?
  [ "$rc" -le 1 ] || exit 3
  report bats_negation '^' "$f"
}

sort -u "$LIST" > "$TMP/sorted"
while IFS= read -r file; do
  check_file "$file"
done < "$TMP/sorted"
sort -u "$BLIST" > "$TMP/bsorted"
while IFS= read -r file; do
  check_bats "$file"
done < "$TMP/bsorted"

[ "$FOUND" -eq 0 ] || exit 1
exit 0
