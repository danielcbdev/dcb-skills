# shellcheck shell=sh
# Shared helpers for dcb-ai-setup scripts. POSIX sh. Source with: . "$DCB_LIB/common.sh"
#
# Sourcing only defines functions: no options are set and nothing is executed.
# The escaping and path-safety functions are security controls (format injection,
# symlink and dotdot writes): do not weaken them without updating the spec and tests.

# dcb_log LEVEL MSG...: print "dcb: LEVEL: MSG" to stderr.
dcb_log() {
  _dcb_level="$1"
  shift
  printf 'dcb: %s: %s\n' "$_dcb_level" "$*" >&2
}

# dcb_die MSG [CODE]: log MSG as an error and EXIT the calling script with CODE (default 1).
# It terminates the calling shell on purpose: use it in scripts, never interactively.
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

# dcb_repo_root [DIR]: print the git toplevel of DIR (default .); die if not a repository.
dcb_repo_root() {
  _dcb_root="$(git -C "${1:-.}" rev-parse --show-toplevel 2> /dev/null)" || dcb_die "not a git repository"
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

# dcb_is_safe_path ROOT REL: status 0 only if REL is a safe relative path below ROOT:
# non-empty, not absolute (/... or X:...), no backslash, no ".." component, and no
# existing component below ROOT (including REL itself) is a symlink. ROOT itself may
# be a symlink (e.g. /var -> /private/var).
dcb_is_safe_path() {
  local root="$1" rest="$2" cur comp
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
    cur="$cur/$comp"
    [ -L "$cur" ] && return 1
    # A missing prefix cannot be a symlink, and neither can anything below it.
    [ -e "$cur" ] || break
  done
  return 0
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
