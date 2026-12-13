# shellcheck shell=sh
# Policy readers and fixed-base data for dcb-ai-setup. POSIX sh. Source with:
#   . "$DCB_LIB/common.sh"; . "$DCB_LIB/policy.sh"
#
# Contract: callers set DCB_LIB to the directory holding this file (scripts/lib). The fixed-base
# data files live in "$DCB_LIB/../data" (scripts/data). Sourcing only defines functions and
# constants: no options are set and nothing is executed.
#
# Reader syntax (spec 04): one "key = value" per line, split at the FIRST "="; spaces and TABs
# around key and value are trimmed; a TAB inside a value becomes a space; blank lines and lines
# whose first non-blank char is "#" are skipped; "#" inside a value is kept; a last line without
# a newline is still read. Readers do not validate (dcb_policy_validate does).

# Used by the scripts that source this library (validation, generators).
# shellcheck disable=SC2034
DCB_POLICY_SCALARS="generator version language owner team mode verify integration_branch git_hooks"
DCB_POLICY_LISTS="protected_branch production forbid_command forbid_rule secret_path allow_missing_base agent"

# dcb_policy_get FILE KEY: print the value of scalar KEY (first occurrence; empty if absent).
dcb_policy_get() {
  LC_ALL=C awk -v want="$2" '
    {
      line = $0
      gsub(/\t/, " ", line)
      sub(/^ +/, "", line)
      if (line == "" || substr(line, 1, 1) == "#") next
      i = index(line, "=")
      if (i == 0) next
      k = substr(line, 1, i - 1)
      sub(/ +$/, "", k)
      if (k != want) next
      v = substr(line, i + 1)
      sub(/^ +/, "", v)
      sub(/ +$/, "", v)
      print v
      exit
    }
  ' "$1"
}

# dcb_policy_list FILE KEY: print every value of KEY, one per line, in file order, exact
# duplicates removed (first occurrence kept).
dcb_policy_list() {
  LC_ALL=C awk -v want="$2" '
    {
      line = $0
      gsub(/\t/, " ", line)
      sub(/^ +/, "", line)
      if (line == "" || substr(line, 1, 1) == "#") next
      i = index(line, "=")
      if (i == 0) next
      k = substr(line, 1, i - 1)
      sub(/ +$/, "", k)
      if (k != want) next
      v = substr(line, i + 1)
      sub(/^ +/, "", v)
      sub(/ +$/, "", v)
      if (!(v in seen)) {
        seen[v] = 1
        print v
      }
    }
  ' "$1"
}

# _dcb_policy_data NAME: print the path of a data file next to the library.
_dcb_policy_data() {
  printf '%s\n' "$DCB_LIB/../data/$1"
}

# dcb_policy_base_commands [BRANCH...]: print the fixed forbid_command base, then for each
# BRANCH the two per-branch push rules (template in data/base-forbid-per-branch.txt).
dcb_policy_base_commands() {
  cat "$(_dcb_policy_data base-forbid-commands.txt)" || return 1
  for _dcb_b in "$@"; do
    DCB_BRANCH="$_dcb_b" awk '
      BEGIN { b = ENVIRON["DCB_BRANCH"] }
      {
        out = ""
        rest = $0
        while ((i = index(rest, "@BRANCH@")) > 0) {
          out = out substr(rest, 1, i - 1) b
          rest = substr(rest, i + 8)
        }
        print out rest
      }
    ' "$(_dcb_policy_data base-forbid-per-branch.txt)" || return 1
  done
}

# dcb_policy_base_secrets: print the fixed secret_path base.
dcb_policy_base_secrets() {
  cat "$(_dcb_policy_data base-secret-paths.txt)"
}

# dcb_policy_read_exceptions: print the default read exceptions (secret-free templates).
dcb_policy_read_exceptions() {
  cat "$(_dcb_policy_data secret-read-exceptions.txt)"
}
