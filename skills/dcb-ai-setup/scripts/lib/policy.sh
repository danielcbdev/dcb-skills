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

# _dcb_policy_branch_ok NAME: status 0 if NAME is a valid branch name. Runs outside any
# repository (GIT_DIR points nowhere) so "@{-1}"-style names never resolve against the caller's
# repo; a leading "-" is rejected before git sees it.
_dcb_policy_branch_ok() {
  case "$1" in
    "" | -*) return 1 ;;
  esac
  GIT_DIR=/nonexistent git check-ref-format --branch "$1" > /dev/null 2>&1
}

# dcb_policy_validate FILE: validate FILE against spec 04. Status 0 if valid. Otherwise status 1
# and every error on stderr as "policy.conf:<line>: <message>" (line 0 for file-level errors);
# warnings ("policy.conf:<line>: warning: ...") never change the status. The literal prefix
# "policy.conf" is used whatever the path of FILE is. This is the injection gate (spec 07 T5/T6):
# only values inside the charsets reach the generators. Values are never evaluated or globbed
# and never become part of an awk program (-v for fixed settings, the file on stdin).
dcb_policy_validate() {
  if [ ! -f "$1" ] || [ ! -r "$1" ]; then
    printf 'policy.conf:0: cannot read policy file\n' >&2
    return 1
  fi
  _dcb_pv_out="$(LC_ALL=C awk \
    -v scalars="$DCB_POLICY_SCALARS" -v lists="$DCB_POLICY_LISTS" \
    -v req_s="generator version language owner team mode integration_branch git_hooks" \
    -v req_l="protected_branch forbid_command secret_path agent" \
    -v f_cmd="$(_dcb_policy_data base-forbid-commands.txt)" \
    -v f_branch="$(_dcb_policy_data base-forbid-per-branch.txt)" \
    -v f_sec="$(_dcb_policy_data base-secret-paths.txt)" '
    function err(n, m) { print "E|policy.conf:" n ": " m }
    function warn(n, m) { print "W|policy.conf:" n ": warning: " m }
    function lang_ok(v,   np, p, i) {
      np = split(v, p, "-")
      if (p[1] !~ /^[a-z][a-z][a-z]?$/) return 0
      for (i = 2; i <= np; i++) {
        if (p[i] !~ /^[A-Za-z0-9]+$/ || length(p[i]) < 2 || length(p[i]) > 8) return 0
      }
      return 1
    }
    function expand(t, b,   out, rest, i) {
      out = ""
      rest = t
      while ((i = index(rest, "@BRANCH@")) > 0) {
        out = out substr(rest, 1, i - 1) b
        rest = substr(rest, i + 8)
      }
      return out rest
    }
    function slurp(file, arr,   n, l) {
      n = 0
      while ((getline l < file) > 0) {
        gsub(/ +/, " ", l)
        if (l != "") arr[++n] = l
      }
      close(file)
      return n
    }
    function check(k, v, n,   t) {
      if (k == "generator") {
        if (v !~ /^dcb-ai-setup@[0-9]+\.[0-9]+\.[0-9]+(-[0-9A-Za-z.-]+)?$/) err(n, "invalid generator (expected dcb-ai-setup@MAJOR.MINOR.PATCH)")
      } else if (k == "version") {
        if (v != "1") err(n, "invalid version (expected 1)")
      } else if (k == "language") {
        if (!lang_ok(v)) err(n, "invalid language (expected a BCP-47 tag such as pt-BR)")
      } else if (k == "owner") {
        t = v
        gsub(/[\200-\277]/, "", t)
        if (length(t) > 80) err(n, "owner longer than 80 characters")
      } else if (k == "team") {
        if (v != "solo" && v != "team") err(n, "invalid team (expected solo or team)")
      } else if (k == "mode") {
        if (v != "maintenance" && v != "build") err(n, "invalid mode (expected maintenance or build)")
      } else if (k == "git_hooks") {
        if (v != "yes" && v != "no") err(n, "invalid git_hooks (expected yes or no)")
      } else if (k == "agent") {
        if (v != "claude" && v != "codex" && v != "cursor") err(n, "invalid agent (expected claude, codex or cursor)")
      } else if (k == "verify" || k == "forbid_command") {
        if (v ~ /[^A-Za-z0-9 _.\/:=@+,%-]/) err(n, "invalid character in command")
      } else if (k == "secret_path") {
        if (v !~ /^[A-Za-z0-9_.*\/-]+$/ || v ~ /^\// || index(v, "..") > 0 || index(v, "//") > 0) err(n, "invalid secret_path (letters, digits and - _ . / * only; relative; no .. or //)")
      }
    }
    BEGIN {
      q = "\047"
      n = split(scalars, a, " ")
      for (i = 1; i <= n; i++) kind[a[i]] = "s"
      n = split(lists, a, " ")
      for (i = 1; i <= n; i++) kind[a[i]] = "l"
      nrs = split(req_s, rs, " ")
      nrl = split(req_l, rl, " ")
      nbc = slurp(f_cmd, bc)
      nbt = slurp(f_branch, bt)
      nbs = slurp(f_sec, bsec)
      if (nbc == 0 || nbt == 0 || nbs == 0) err(0, "cannot read fixed-base data files")
    }
    {
      line = $0
      if (index(line, "\r") > 0) { err(NR, "CR line ending; convert to LF"); next }
      if (length(line) > 512) { err(NR, "line longer than 512 bytes"); next }
      if (line ~ /[\001-\010\013-\037\177]/) { err(NR, "control character"); next }
      gsub(/\t/, " ", line)
      sub(/^ +/, "", line)
      if (line == "" || substr(line, 1, 1) == "#") next
      i = index(line, "=")
      if (i == 0) { err(NR, "expected " q "key = value" q); next }
      k = substr(line, 1, i - 1)
      sub(/ +$/, "", k)
      v = substr(line, i + 1)
      sub(/^ +/, "", v)
      sub(/ +$/, "", v)
      if (k !~ /^[a-z][a-z0-9_]*$/) { err(NR, "invalid key syntax"); next }
      if (!(k in kind)) { err(NR, "unknown key " q k q); next }
      have[k] = 1
      if (v == "") { err(NR, "empty value for " q k q); next }
      if (k == "verify" || k == "forbid_command" || k == "allow_missing_base") gsub(/ +/, " ", v)
      if (kind[k] == "s") {
        if (k in sc) { err(NR, "duplicate scalar key " q k q); next }
        sc[k] = 1
      } else {
        if ((k SUBSEP v) in seen) { warn(NR, "duplicate value " q v q " for " q k q); next }
        seen[k SUBSEP v] = 1
      }
      check(k, v, NR)
      if (k == "integration_branch") { integ = v; print "B|" NR "|" k "|" v }
      else if (k == "protected_branch") { pb[++npb] = v; print "B|" NR "|" k "|" v }
      else if (k == "forbid_command") hc[v] = 1
      else if (k == "secret_path") hs[v] = 1
      else if (k == "allow_missing_base") { al[++nal] = v; alline[nal] = NR }
    }
    END {
      for (i = 1; i <= nrs; i++) if (!(rs[i] in have)) err(0, "missing required key " q rs[i] q)
      for (i = 1; i <= nrl; i++) if (!(rl[i] in have)) err(0, "missing required key " q rl[i] q)
      for (i = 1; i <= npb; i++) if (pb[i] == integ) { err(0, "integration_branch is also protected"); break }
      nb = 0
      for (i = 1; i <= nbc; i++) if (!(bc[i] in isb)) { isb[bc[i]] = 1; bo[++nb] = bc[i] }
      for (j = 1; j <= npb; j++)
        for (i = 1; i <= nbt; i++) {
          t = expand(bt[i], pb[j])
          if (!(t in isb)) { isb[t] = 1; bo[++nb] = t }
        }
      for (i = 1; i <= nbs; i++) iss[bsec[i]] = 1
      for (i = 1; i <= nal; i++) {
        if ((al[i] in isb) || (al[i] in iss)) alw[al[i]] = 1
        else err(alline[i], "allow_missing_base is not a base item: " al[i])
      }
      if ("forbid_command" in have)
        for (i = 1; i <= nb; i++) if (!(bo[i] in hc) && !(bo[i] in alw)) err(0, "base forbid_command missing: " bo[i])
      if ("secret_path" in have)
        for (i = 1; i <= nbs; i++) if (!(bsec[i] in hs) && !(bsec[i] in alw)) err(0, "base secret_path missing: " bsec[i])
    }
  ' < "$1")" || return 1
  _dcb_pv_rc=0
  while IFS= read -r _dcb_pv_rec; do
    case "$_dcb_pv_rec" in
      "E|"*)
        printf '%s\n' "${_dcb_pv_rec#E|}" >&2
        _dcb_pv_rc=1
        ;;
      "W|"*)
        printf '%s\n' "${_dcb_pv_rec#W|}" >&2
        ;;
      "B|"*)
        _dcb_pv_rest="${_dcb_pv_rec#B|}"
        _dcb_pv_n="${_dcb_pv_rest%%|*}"
        _dcb_pv_rest="${_dcb_pv_rest#*|}"
        _dcb_pv_k="${_dcb_pv_rest%%|*}"
        _dcb_pv_v="${_dcb_pv_rest#*|}"
        if ! _dcb_policy_branch_ok "$_dcb_pv_v"; then
          printf 'policy.conf:%s: invalid branch name for %s\n' "$_dcb_pv_n" "$_dcb_pv_k" >&2
          _dcb_pv_rc=1
        fi
        ;;
    esac
  done <<EOF
$_dcb_pv_out
EOF
  return "$_dcb_pv_rc"
}
