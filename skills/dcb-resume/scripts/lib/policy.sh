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
#
# Reader contract: readers assume an already-validated FILE. For any FILE that passed
# dcb_policy_validate, the readers return exactly the values it checked (command values
# space-normalized: runs of spaces in verify, forbid_command and allow_missing_base collapse to
# one space, before the duplicate check). FILE is fed on stdin, never as an awk operand, so a
# path such as "a=b/policy.conf" or "-" is read as a file. A missing or unreadable FILE makes a
# reader print a message on stderr and return 1.

# Used by the scripts that source this library (validation, generators).
# shellcheck disable=SC2034
DCB_POLICY_SCALARS="generator version language owner team mode verify integration_branch git_hooks"
DCB_POLICY_LISTS="protected_branch production forbid_command forbid_rule secret_path allow_missing_base agent"

# dcb_policy_get FILE KEY: print the value of scalar KEY (first occurrence; empty if absent).
dcb_policy_get() {
  if [ ! -f "$1" ] || [ ! -r "$1" ]; then
    printf 'dcb_policy_get: cannot read policy file\n' >&2
    return 1
  fi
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
      if (k == "verify" || k == "forbid_command" || k == "allow_missing_base") gsub(/ +/, " ", v)
      print v
      exit
    }
  ' < "$1"
}

# dcb_policy_list FILE KEY: print every value of KEY, one per line, in file order, exact
# duplicates removed (first occurrence kept; command values are space-normalized first).
dcb_policy_list() {
  if [ ! -f "$1" ] || [ ! -r "$1" ]; then
    printf 'dcb_policy_list: cannot read policy file\n' >&2
    return 1
  fi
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
      if (k == "verify" || k == "forbid_command" || k == "allow_missing_base") gsub(/ +/, " ", v)
      if (!(v in seen)) {
        seen[v] = 1
        print v
      }
    }
  ' < "$1"
}

# _dcb_policy_data NAME: print the path of a data file next to the library.
_dcb_policy_data() {
  printf '%s\n' "$DCB_LIB/../data/$1"
}

# dcb_policy_base_commands [BRANCH...]: print the fixed forbid_command base, then for each
# BRANCH the two per-branch push rules (template in data/base-forbid-per-branch.txt).
dcb_policy_base_commands() {
  cat -- "$(_dcb_policy_data base-forbid-commands.txt)" || return 1
  for _dcb_b in "$@"; do
    DCB_BRANCH="$_dcb_b" LC_ALL=C awk '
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
    ' < "$(_dcb_policy_data base-forbid-per-branch.txt)" || return 1
  done
}

# dcb_policy_base_secrets: print the fixed secret_path base.
dcb_policy_base_secrets() {
  cat -- "$(_dcb_policy_data base-secret-paths.txt)"
}

# dcb_policy_read_exceptions: print the default read exceptions (secret-free templates).
dcb_policy_read_exceptions() {
  cat -- "$(_dcb_policy_data secret-read-exceptions.txt)"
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
  # CR and NUL are mapped to the control bytes 034/035 before awk sees the file: awk may read in
  # text mode (strips CR on Git for Windows) or truncate at NUL, so it must never see either.
  _dcb_pv_out="$(LC_ALL=C tr '\015\000' '\034\035' < "$1" | LC_ALL=C awk \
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
        gsub(re_cont, "", t)
        if (length(t) > 80) err(n, "owner longer than 80 characters")
        # length(v) counts bytes here (LC_ALL=C): the byte cap also bounds bare continuation bytes.
        if (length(v) > 160) err(n, "owner longer than 160 bytes")
      } else if (k == "production" || k == "forbid_rule") {
        # Characters: continuation bytes (0x80-0xBF) are not counted. Bytes are capped as well.
        t = v
        gsub(re_cont, "", t)
        if (length(t) > 120) err(n, k " value longer than 120 characters")
        if (length(v) > 240) err(n, k " value longer than 240 bytes")
      } else if (k == "team") {
        if (v != "solo" && v != "team") err(n, "invalid team (expected solo or team)")
      } else if (k == "mode") {
        if (v != "maintenance" && v != "build") err(n, "invalid mode (expected maintenance or build)")
      } else if (k == "git_hooks") {
        if (v != "yes" && v != "no") err(n, "invalid git_hooks (expected yes or no)")
      } else if (k == "agent") {
        if (v != "claude" && v != "codex" && v != "cursor") err(n, "invalid agent (expected claude, codex or cursor)")
      } else if (k == "verify" || k == "forbid_command") {
        if (v ~ re_cmd_bad) err(n, "invalid character in command")
      } else if (k == "secret_path") {
        if (v !~ re_path || (substr(v, 1, 1) == "/" && substr(v, 2, 1) != "/")) err(n, "invalid secret_path (letters, digits and - _ . / * only; relative)")
        else if (!canonical_path(v)) err(n, "secret_path must be a canonical relative path: " v)
      }
    }
    # A canonical path has no "." component (so no leading "./"), no ".." component (a ".."
    # inside a longer component, as in "a..b", is fine) and no empty component, which covers "//"
    # and a trailing "/".
    function canonical_path(v,   np, p, i) {
      np = split(v, p, "/")
      for (i = 1; i <= np; i++) {
        if (p[i] == "" || p[i] == "." || p[i] == "..") return 0
      }
      return 1
    }
    function branch_ok(v) {
      return (v ~ re_branch && v != "@" && substr(v, 1, 1) != "-")
    }
    BEGIN {
      # Charset regexes are fixed string constants with no backslash escapes inside brackets
      # (busybox awk reads "\/" in a bracket as two literal characters).
      re_cmd_bad = "[^A-Za-z0-9 _./:=@+,%-]"
      re_path = "^[A-Za-z0-9_./*-]+$"
      re_branch = "^[A-Za-z0-9._/-]+$"
      re_cont = "[\200-\277]"
      re_ctrl = "[\001-\010\013-\037\177]"
      # UTF-8 bytes for U+061C, U+180E, U+200B–200F, U+202A–202E, U+2060–2064,
      # U+2066–2069 and U+FEFF. Match the full sequence in the byte-oriented locale.
      re_format = "\330\234|\341\240\216|\342\200[\213-\217\252-\256]|\342\201[\240-\244\246-\251]|\357\273\277"
      q = "\047"
      bom = "\357\273\277"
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
      if (NR == 1 && substr(line, 1, 3) == bom) { err(1, "UTF-8 BOM; remove it"); line = substr(line, 4) }
      if (index(line, "\034") > 0) { err(NR, "CR line ending; convert to LF"); next }
      if (index(line, "\035") > 0) { err(NR, "control character (NUL)"); next }
      if (length(line) > 512) { err(NR, "line longer than 512 bytes"); next }
      if (line ~ re_ctrl) { err(NR, "control character"); next }
      gsub("\011", " ", line)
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
      if ((k == "owner" || k == "production" || k == "forbid_rule") && v ~ re_format) {
        err(NR, "Unicode format control in " k)
        next
      }
      if (k == "verify" || k == "forbid_command" || k == "allow_missing_base") gsub(/ +/, " ", v)
      if (kind[k] == "s") {
        if (k in sc) { err(NR, "duplicate scalar key " q k q); next }
        sc[k] = 1
      } else {
        if ((k SUBSEP v) in seen) { warn(NR, "duplicate value " q v q " for " q k q); next }
        seen[k SUBSEP v] = 1
        if ((k == "production" || k == "forbid_rule") && ++nfree[k] == 11) err(NR, "more than 10 " k " values")
      }
      check(k, v, NR)
      if (k == "integration_branch" || k == "protected_branch") {
        if (!branch_ok(v)) err(NR, "invalid branch name: " v)
        else {
          if (k == "integration_branch") integ = v
          else pb[++npb] = v
          print "B|" NR "|" k "|" v
        }
      }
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
  ')" || return 1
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
          printf 'policy.conf:%s: invalid branch name: %s\n' "$_dcb_pv_n" "$_dcb_pv_v" >&2
          _dcb_pv_rc=1
        fi
        ;;
    esac
  done <<EOF
$_dcb_pv_out
EOF
  return "$_dcb_pv_rc"
}
