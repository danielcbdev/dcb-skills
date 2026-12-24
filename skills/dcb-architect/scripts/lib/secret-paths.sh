# shellcheck shell=sh
# Shared policy-path matching. Inputs are files containing one validated pattern per line.

# dcb_matches_path_list REL LIST: 0 matched, 1 unmatched, 2 unreadable list.
# Patterns use shell matching on the full path, basename and any nested suffix.
dcb_matches_path_list() (
  rel="$1"
  list="$2"
  [ -f "$list" ] && [ -r "$list" ] || return 2
  # Check the complete read before matching. Unchecked read EOF also signals
  # I/O errors and could otherwise turn a partial list into a false absence.
  patterns=$(cat < "$list") || return 2
  while IFS= read -r pattern; do
    [ -n "$pattern" ] || continue
    bare=${pattern#\*\*/}
    # Patterns come from the validated policy and must retain shell wildcard semantics.
    # shellcheck disable=SC2254
    case $rel in
      $pattern | */$pattern | $bare | */$bare) return 0 ;;
    esac
    # shellcheck disable=SC2254
    case ${rel##*/} in
      $pattern | $bare) return 0 ;;
    esac
  done <<EOF_PATTERNS
$patterns
EOF_PATTERNS
  return 1
)

# dcb_effective_read_exceptions SECRETS DEFAULTS: one effective exception per stdout line.
# Exact or suffix secret entries suppress that exception everywhere. 0 success, nonzero I/O error.
dcb_effective_read_exceptions() {
  LC_ALL=C awk '
    FILENAME == ARGV[1] { if (NF) secrets[$0] = 1; next }
    NF && !seen[$0]++ {
      skip = $0 in secrets
      suffix = "/" $0
      for (secret in secrets) {
        if (length(secret) >= length(suffix) &&
            substr(secret, length(secret) - length(suffix) + 1) == suffix) skip = 1
      }
      if (!skip) print
    }
  ' "$1" "$2"
}

# dcb_is_secret_path REL SECRETS EFFECTIVE_EXCEPTIONS: 0 blocked, 1 allowed, 2 I/O error.
dcb_is_secret_path() (
  rc=0
  dcb_matches_path_list "$1" "$2" || rc=$?
  if [ "$rc" -ne 0 ]; then return "$rc"; fi
  dcb_matches_path_list "$1" "$3" && return 1
  [ "$?" -eq 1 ] || return 2
  return 0
)
