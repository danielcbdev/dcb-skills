# shellcheck shell=sh
# Shared helpers for dcb-ai-setup scripts. POSIX sh. Source with: . "$DCB_LIB/common.sh"
#
# Sourcing defines functions and runs exactly one thing: dcb_safe_path (see "PATH hardening"
# below), which rewrites PATH. No shell option is set and nothing else is executed.
# The escaping and path-safety functions are security controls (format injection,
# symlink, dotdot and .git writes): do not weaken them without updating the spec and tests.
#
# PATH hardening: sourcing this library calls dcb_safe_path, which rebuilds PATH from its absolute
# entries only. An empty entry, ".", or a relative entry would make the shell find a program
# planted in the current directory (for example an executable ./git in a hostile repository), so
# every script that sources this file is covered. If no absolute entry is left, PATH becomes
# /usr/bin:/bin (an empty PATH means the current directory in some shells). Scripts run only
# shell builtins before sourcing this file (the script directory comes from ${0%/*}, never from
# dirname), so nothing external runs before PATH is sanitized. Do not reorder PATH after it.
#
# Failure inside command substitution: $(...) runs in a subshell, so dcb_die (and every
# function that calls it, such as dcb_repo_root) only exits that subshell. Always propagate:
#   root="$(dcb_repo_root "$dir")" || exit 1
# Never write: local root="$(dcb_repo_root "$dir")"  (local returns 0 and hides the failure).
# Declare first instead: local root; root="$(dcb_repo_root "$dir")" || exit 1

# dcb_log LEVEL MSG...: print "dcb: LEVEL: MSG" to stderr.
dcb_log() {
  _dcb_level="$1"
  shift
  printf 'dcb: %s: %s\n' "$_dcb_level" "$*" >&2
}

# dcb_die MSG [CODE]: log MSG as an error and EXIT the calling script with CODE (default 1).
# It terminates the calling shell on purpose: use it in scripts, never interactively.
# Inside $(...) it only exits the subshell: the caller must check the status, e.g.
# x="$(f_that_may_die)" || exit 1 (never local x="$(...)", see the top of this file).
dcb_die() {
  dcb_log error "$1"
  exit "${2:-1}"
}

# dcb_os: print macos|linux|windows|unknown (override uname with DCB_UNAME for tests).
dcb_os() {
  case "${DCB_UNAME:-$(uname -s)}" in
    Darwin) printf 'macos\n' ;;
    Linux) printf 'linux\n' ;;
    MINGW* | MSYS* | CYGWIN*) printf 'windows\n' ;;
    *) printf 'unknown\n' ;;
  esac
}

# dcb_has_cmd NAME: status 0 if NAME is an available command.
dcb_has_cmd() {
  # Normalize the status: some shells (dash) return 127 for a missing command.
  if command -v "$1" > /dev/null 2>&1; then
    return 0
  fi
  return 1
}

# Keep pwd's final newline until we can remove it exactly. Git and the manifest use
# line-oriented output, so reject embedded line terminators.
dcb_physical_dir() (
  resolved=$(CDPATH='' cd -P -- "$1" && pwd -P && printf '.') || return 1
  newline='
'
  resolved=${resolved%?}
  resolved=${resolved%"$newline"}
  cr=$(printf '\r')
  case $resolved in *"$newline"* | *"$cr"*) return 1 ;; esac
  printf '%s\n' "$resolved"
)

# dcb_repo_root [DIR]: print the git toplevel of DIR (default .), in the shell's physical path
# form (cd + pwd -P, so it matches $(pwd -P) on Windows Git Bash too); die if not a repository.
# Normally called as root="$(dcb_repo_root "$dir")" || exit 1: the die only ends the
# $(...) subshell, so the "|| exit 1" is required (never local root="$(dcb_repo_root)").
dcb_repo_root() {
  _dcb_root="$(git -c core.fsmonitor=false -c safe.bareRepository=explicit -C "${1:-.}" rev-parse --show-toplevel 2> /dev/null)" || dcb_die "not a git repository"
  [ -n "$_dcb_root" ] || dcb_die "not a git repository"
  # git for Windows prints C:/dir while the shell uses /c/dir: print the shell's own physical form.
  _dcb_root="$(cd -- "$_dcb_root" && pwd -P)" || dcb_die "not a git repository"
  # A real work tree has ".git" (a directory, or a file in a linked worktree or submodule). A
  # directory that only looks like a bare repository (HEAD, objects, refs) with a config that sets
  # core.worktree is not one: its config, includes and info/attributes come from the repository
  # being inspected, so git must never be run against it. safe.bareRepository=explicit (git 2.38
  # and later) refuses it too; this check covers every git version.
  [ -e "$_dcb_root/.git" ] || dcb_die "not a git repository"
  printf '%s\n' "$_dcb_root"
}

# _dcb_escape_body STR: print STR escaped for a double-quoted JSON/TOML/Starlark string
# (no surrounding quotes, no trailing newline). Byte-wise: \ -> \\, " -> \", bytes
# 0x00-0x1f and 0x7f -> \u00xx, every other byte (including UTF-8) unchanged.
_dcb_escape_body() {
  printf '%s' "$1" | LC_ALL=C od -An -v -tu1 | LC_ALL=C awk '
    BEGIN { bs = sprintf("%c", 92); dq = sprintf("%c", 34) }
    {
      for (i = 1; i <= NF; i++) {
        b = $i + 0
        if (b == 34) printf "%s%s", bs, dq
        else if (b == 92) printf "%s%s", bs, bs
        else if (b < 32 || b == 127) printf "%su%04x", bs, b
        else printf "%c", b
      }
    }'
}

# dcb_json_escape STR: escaped body for a JSON string.
dcb_json_escape() {
  _dcb_escape_body "$1"
}

# dcb_toml_escape STR: escaped body for a TOML basic string (same rule as JSON).
dcb_toml_escape() {
  _dcb_escape_body "$1"
}

# dcb_starlark_escape STR: escaped body for a double-quoted Starlark string (same rule as JSON).
dcb_starlark_escape() {
  _dcb_escape_body "$1"
}

# dcb_md_escape STR: backslash-escape \ ` * _ [ ] < > | (backslash first). No trailing newline.
dcb_md_escape() {
  _dcb_md="$(printf '%s' "$1" | LC_ALL=C sed -e 's/\\/\\\\/g' -e 's/[]`*_[<>|]/\\&/g')"
  printf '%s' "$_dcb_md"
}

# dcb_is_safe_path ROOT REL: status 0 only if ROOT is non-empty and REL is a safe relative
# path below ROOT: at least one real component (not only "." or "/"), not absolute (/... or
# X:...), no backslash, no ".." component, no component that Windows would read as "..",
# "." or ".git" (trailing dots and spaces are ignored there, so "... " and ".git." count),
# no ".git" component in any case (".GIT", ".git:stream", ".git .:stream") nor its 8.3 short
# name "GIT~1", a component starting with ":" (a bare NTFS stream),
# and no existing component below ROOT (including REL itself) is a symlink. ROOT itself may
# be a symlink (e.g. /var -> /private/var).
dcb_is_safe_path() {
  local root="$1" rest="$2" cur comp name real=0 exists=1
  [ -n "$root" ] || return 1
  [ -n "$rest" ] || return 1
  case "$rest" in
    /* | [A-Za-z]:*) return 1 ;;
    *\\*) return 1 ;;
  esac
  case "/$rest/" in
    */../*) return 1 ;;
  esac
  cur="$root"
  while [ -n "$rest" ]; do
    case "$rest" in
      */*)
        comp="${rest%%/*}"
        rest="${rest#*/}"
        ;;
      *)
        comp="$rest"
        rest=""
        ;;
    esac
    case "$comp" in
      '' | .) continue ;;
    esac
    real=1
    # Windows reads "name:stream" as an NTFS stream of "name", then drops trailing dots
    # and spaces from the name: ".git. " and ".git .:x" open ".git". Cut at the first ":"
    # first, then strip.
    name="${comp%%:*}"
    while :; do
      case "$name" in
        *[.\ ]) name="${name%?}" ;;
        *) break ;;
      esac
    done
    # Empty or only dots and spaces (e.g. ":x", "...", ". ", ".. "): "." or ".." on Windows.
    [ -n "$name" ] || return 1
    case "$name" in
      [.][Gg][Ii][Tt] | [Gg][Ii][Tt]'~1') return 1 ;;
    esac
    # Symlinks: check every existing prefix; a missing one cannot be a symlink, and neither
    # can anything below it (the names above are still checked for every component).
    if [ "$exists" -eq 1 ]; then
      cur="$cur/$comp"
      [ -L "$cur" ] && return 1
      [ -e "$cur" ] || exists=0
    fi
  done
  [ "$real" -eq 1 ]
}

# dcb_slug BRANCH: "/" -> "--", every char outside [A-Za-z0-9._-] -> "-".
dcb_slug() {
  _dcb_slug="$(printf '%s' "$1" | LC_ALL=C tr -c 'A-Za-z0-9._/-' '-' | LC_ALL=C sed -e 's#/#--#g')"
  printf '%s\n' "$_dcb_slug"
}

# dcb_tmpdir: print a new private temporary directory.
dcb_tmpdir() {
  mktemp -d "${TMPDIR:-/tmp}/dcb.XXXXXX"
}

# dcb_kv KEY VALUE: print KEY=VALUE with any CR or LF in VALUE replaced by "?".
dcb_kv() {
  _dcb_val="$(printf '%s' "$2" | LC_ALL=C tr '\r\n' '??')"
  printf '%s=%s\n' "$1" "$_dcb_val"
}

# dcb_safe_path: rebuild PATH keeping only absolute entries (starting with /), in order. Drops
# empty, "." and relative entries (a trailing or leading ":" and "::" are empty entries), then
# exports PATH (/usr/bin:/bin when nothing absolute is left). Restores IFS and the glob setting. Called when this library is sourced.
dcb_safe_path() {
  _dcb_new=""
  _dcb_oldifs="$IFS"
  case "$-" in *f*) _dcb_noglob=1 ;; *) _dcb_noglob=0 ;; esac
  set -f
  IFS=:
  for _dcb_p in ${PATH:-}; do
    case "$_dcb_p" in
      /*) _dcb_new="${_dcb_new:+$_dcb_new:}$_dcb_p" ;;
    esac
  done
  IFS="$_dcb_oldifs"
  if [ "$_dcb_noglob" -eq 0 ]; then set +f; fi
  PATH="${_dcb_new:-/usr/bin:/bin}"
  export PATH
}

dcb_safe_path

# dcb_is_artifact_file ROOT REL: 0 for a canonical, safe path whose existing parents are
# directories and whose leaf is missing or regular. 1 otherwise. ROOT must be a physical
# directory. This checks the path without reading the leaf and does not reserve metadata names.
dcb_is_artifact_file() (
  base="$1"
  rest="$2"
  prefix="$1"
  case $rest in
    '' | *[!A-Za-z0-9._/-]*) return 1 ;;
  esac
  case /$rest/ in
    *//* | */./*) return 1 ;;
  esac
  dcb_is_safe_path "$base" "$rest" || return 1
  while [ "${rest#*/}" != "$rest" ]; do
    prefix="$prefix/${rest%%/*}"
    if [ -e "$prefix" ] && ! [ -d "$prefix" ]; then return 1; fi
    rest=${rest#*/}
  done
  [ ! -e "$prefix/$rest" ] || [ -f "$prefix/$rest" ]
)

# dcb_artifact_spelling ROOT REL OS: check the spelling and .exe fallback of a
# pre-validated relative path, allowing paths whose components are still absent.
# Even on a case-sensitive filesystem, do not introduce a spelling that aliases an
# existing component on another supported filesystem.
dcb_artifact_spelling() (
  prefix="$1"
  remaining="$2"
  patterns=$(printf '%s\n' "$2" | awk '{
    for (i = 1; i <= length($0); i++) {
      c = substr($0, i, 1)
      if (c ~ /[A-Za-z]/) printf "[%s%s]", tolower(c), toupper(c)
      else printf "%s", c
    }
  }') || return 1
  IFS=''
  set +f
  while [ -d "$prefix" ]; do
    component=${remaining%%/*}
    pattern=${patterns%%/*}
    if [ "$3" = windows ]; then
      # Git Bash can stat NAME.exe through NAME. The wildcard always enumerates
      # actual directory entries, even when the component contains no letters.
      [ -r "$prefix" ] || return 1
      literal=no
      alias_entry=no
      # shellcheck disable=SC2086,SC2231
      for match in "$prefix"/$pattern*; do
        leaf=${match##*/}
        # The case-folded pattern comes from the validated component.
        # shellcheck disable=SC2254
        case $leaf in
          $pattern)
            [ "$leaf" = "$component" ] || return 1
            literal=yes
            ;;
          $pattern.[Ee][Xx][Ee]) alias_entry=yes ;;
        esac
      done
      if [ "$literal" = no ]; then
        [ "$alias_entry" = no ] && [ ! -e "$prefix/$component" ] &&
          [ ! -L "$prefix/$component" ] || return 1
      fi
    else
      # The unquoted pattern is built only from a validated relative path.
      # shellcheck disable=SC2086
      for match in "$prefix"/$pattern; do
        if [ -e "$match" ] || [ -L "$match" ]; then
          [ "${match##*/}" = "$component" ] || return 1
        fi
      done
    fi
    [ "$remaining" != "$component" ] || break
    prefix="$prefix/$component"
    remaining=${remaining#*/}
    patterns=${patterns#*/}
  done
)
