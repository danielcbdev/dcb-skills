#!/bin/sh
# render.sh TEMPLATE POLICY
#
# Renders one Markdown template (templates/en or templates/pt-BR) with the values of a project
# policy and prints the result on stdout. Text outside markers is copied verbatim. The template
# is trusted text; the policy is untrusted input, so the renderer fails closed: it validates the
# policy first and then treats every value strictly as data.
#
# Markers (exact grammar; spec 05):
#   @@key@@            a scalar of the policy, or a derived value, Markdown-escaped. A list key is
#                      only allowed inside the @@each@@ block of that same key.
#   @@each key@@       a line that is exactly this marker (surrounding blanks are trimmed): the
#                      NEXT line is emitted once per value of the list "key", with @@key@@ (and
#                      any scalar marker or @@if prefix) expanded; an empty list drops that line.
#                      The next line must exist and must not be another @@each@@ line.
#   @@if cond@@REST    at the very start of a line: REST (copied verbatim, blanks included) is
#                      emitted only if cond holds. Conditions: build (mode = build), team
#                      (team = team), git_hooks (git_hooks = yes), has_production,
#                      has_forbid_rule (non-empty list), claude, codex, cursor (that agent is in
#                      the agent list). Any other condition is an error.
#   Derived values:    protected_branches_inline  protected_branch names in backticks, joined by
#                      ", " (verbatim: a backslash in a code span is literal, and the branch
#                      and command charsets hold no backtick);
#                      verify_or_none             `verify` in backticks (verbatim), or the
#                      text "the project's checks (none configured yet: ask)". When the
#                      template's parent directory is named pt-BR, that fallback text is
#                      "as verificações do projeto (nenhuma configurada ainda: pergunte)".
#   Any other "@@...@@", and any "@@" left unpaired, is "unknown marker".
#
# Values are data. Each value is cleaned (C0 controls, DEL and C1 controls U+0080-U+009F become a
# space; other bytes, including invalid UTF-8, pass through) and then Markdown-escaped:
#   - the dcb_md_escape set (R3): a backslash before each of \ ] ` * _ [ < > |;
#   - block starters (R10): a leading # - + = (after any spaces) and the . or ) that follows a
#     leading run of digits, so a value cannot start a heading, rule or list;
#   - ~ everywhere (strikethrough).
# Code spans (R11): a marker written directly between backticks in the template (`@@k@@`) inserts
# the value verbatim for restricted-charset keys (none of their charsets can hold a backtick) and
# is an error for owner, production and forbid_rule ("free-text key inside code span"). The
# derived values protected_branches_inline and verify_or_none are verbatim too.
# Values are never re-scanned: the output is built left to right from the template text, so a
# value that contains "@@owner@@" is printed literally. Values never reach a shell or an awk
# program: they travel through a temporary file read by awk.
#
# Output: the rendered text on stdout, one LF per line (a template without a final newline gets
# one). Every error is "render: <file>:<line>: <message>" on stderr (line 0 for file-level
# errors), exit 1, and NOTHING on stdout: the output is built in memory and printed only when the
# whole template rendered. A template line with CR (CRLF files) or NUL is refused. A policy that
# fails dcb_policy_validate is refused (its messages are printed first, then
# "render: POLICY:0: invalid policy"). Wrong argument count and unreadable template: same format.
#
# The script runs only shell builtins before sourcing lib/common.sh, which sanitizes PATH.
set -eu

case $0 in
  */*) _d=${0%/*} ;;
  *) _d=. ;;
esac
# A relative directory gets "./" so cd never consults CDPATH (which would also print the path).
case $_d in
  /*) ;;
  *) _d=./$_d ;;
esac
script_dir=$(cd -- "$_d" && pwd -P)
DCB_LIB="$script_dir/lib"
export DCB_LIB
# shellcheck source=lib/common.sh
# shellcheck disable=SC1091
. "$DCB_LIB/common.sh"
# shellcheck source=lib/policy.sh
# shellcheck disable=SC1091
. "$DCB_LIB/policy.sh"

LC_ALL=C
export LC_ALL

# render_die FILE LINE MESSAGE: print "render: FILE:LINE: MESSAGE" on stderr and exit 1.
render_die() {
  printf 'render: %s:%s: %s\n' "$1" "$2" "$3" >&2
  exit 1
}

if [ "$#" -ne 2 ]; then
  printf 'render: usage: render.sh TEMPLATE POLICY\n' >&2
  exit 1
fi
template=$1
policy=$2

if [ ! -f "$template" ] || [ ! -r "$template" ]; then
  render_die "$template" 0 'cannot read template'
fi

tmp=$(dcb_tmpdir) || exit 1
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM

# The policy is copied once; the copy is what gets validated and read, so the file cannot change
# between validation and use (TOCTOU).
{ cat < "$policy" > "$tmp/policy.conf"; } 2> /dev/null || render_die "$policy" 0 'cannot read policy'
policy_copy="$tmp/policy.conf"
dcb_policy_validate "$policy_copy" || render_die "$policy" 0 'invalid policy'

# Values file, one record per line: "S<TAB>key<TAB>value" (scalars; empty when unset) and
# "L<TAB>key<TAB>value" (one per list value). The readers return validated values without TAB
# or newline.
data="$tmp/data"
: > "$data"
for _k in $DCB_POLICY_SCALARS; do
  _v=$(dcb_policy_get "$policy_copy" "$_k") || exit 1
  printf 'S\t%s\t%s\n' "$_k" "$_v" >> "$data"
done
for _k in $DCB_POLICY_LISTS; do
  dcb_policy_list "$policy_copy" "$_k" > "$tmp/list" || exit 1
  while IFS= read -r _v; do
    printf 'L\t%s\t%s\n' "$_k" "$_v" >> "$data"
  done < "$tmp/list"
done

# CR becomes 034; NUL and real 034 bytes become 035 (so 034 means exactly CR; 035 and the other
# control bytes are reported as "control character"). awk may read in text mode (strips CR on
# Git for Windows) or truncate at NUL, so it must never see either. The mapped template goes to
# a temp file first, so a failing tr can never produce a truncated render.
# The verify_or_none fallback follows the template language: parent directory named pt-BR.
render_lang=en
case $template in
  */*)
    _tp=${template%/*}
    _tp=${_tp##*/}
    if [ "$_tp" = pt-BR ]; then render_lang=pt-BR; fi
    ;;
esac

tr '\034\015\000' '\035\034\035' < "$template" > "$tmp/template" || exit 1
DCB_RENDER_LANG="$render_lang" DCB_RENDER_NAME="$template" DCB_RENDER_DATA="$data" \
  DCB_RENDER_SCALARS="$DCB_POLICY_SCALARS" DCB_RENDER_LISTS="$DCB_POLICY_LISTS" awk '
  function fail(n, m) {
    printf "render: %s:%d: %s\n", name, n, m > "/dev/stderr"
    failed = 1
    exit 1
  }
  function is_ident(s) { return (s ~ /^[a-z][a-z0-9_]*$/) }
  function trim(s) {
    gsub(/^[ \t]+/, "", s)
    gsub(/[ \t]+$/, "", s)
    return s
  }
  # Markdown escape, byte-wise. Base set (R3): a backslash before each of \ ] ` * _ [ < > | (one
  # pass; the added backslashes are not escaped again). On top of that (R10): a leading # - + =
  # (after any spaces) and the . or ) after a leading run of digits are escaped so a value cannot
  # start a heading, rule, list or setext line; ~ is escaped everywhere (strikethrough).
  function esc(v,   i, c, out, n, p0, d) {
    out = ""
    n = length(v)
    p0 = 1
    while (substr(v, p0, 1) == " ") p0++
    d = p0
    while (substr(v, d, 1) ~ /^[0-9]$/) d++
    for (i = 1; i <= n; i++) {
      c = substr(v, i, 1)
      if (index(special, c) > 0) out = out "\\" c
      else if (c == "~") out = out "\\" c
      else if (i == p0 && index("#-+=", c) > 0) out = out "\\" c
      else if (i == d && d > p0 && (c == "." || c == ")")) out = out "\\" c
      else out = out c
    }
    return out
  }
  function load(   l, p, t, rest, k, v, r) {
    while ((r = (getline l < data)) > 0) {
      p = index(l, "\t")
      t = substr(l, 1, p - 1)
      rest = substr(l, p + 1)
      p = index(rest, "\t")
      k = substr(rest, 1, p - 1)
      v = substr(rest, p + 1)
      gsub(re_c0, " ", v)
      gsub(re_c1, " ", v)
      if (t == "S") sv[k] = v
      else {
        ln[k]++
        lv[k, ln[k]] = v
        if (k == "agent") ag[v] = 1
      }
    }
    if (r < 0) fail(0, "cannot read values")
    close(data)
  }
  function branches(   i, out) {
    out = ""
    for (i = 1; i <= ln["protected_branch"]; i++)
      out = out (i > 1 ? ", " : "") "`" lv["protected_branch", i] "`"
    return out
  }
  function verify_or_none() {
    if (sv["verify"] != "") return "`" sv["verify"] "`"
    if (lang == "pt-BR") return "as verifica\303\247\303\265es do projeto (nenhuma configurada ainda: pergunte)"
    return "the project" q "s checks (none configured yet: ask)"
  }
  function cond_holds(c, n) {
    if (c == "build") return (sv["mode"] == "build")
    if (c == "team") return (sv["team"] == "team")
    if (c == "git_hooks") return (sv["git_hooks"] == "yes")
    if (c == "has_production") return (ln["production"] > 0)
    if (c == "has_forbid_rule") return (ln["forbid_rule"] > 0)
    if (c == "claude" || c == "codex" || c == "cursor") return (c in ag)
    fail(n, "unknown condition" (is_ident(c) ? " " c : ""))
  }
  # verbatim(v, m, n): a value directly inside backticks in the template. Free-text keys are an
  # error; the other charsets cannot hold a backtick (checked again here).
  function verbatim(v, m, n) {
    if (m in freetext) fail(n, "free-text key inside code span")
    if (index(v, "`") > 0) fail(n, "backtick in a code-span value")
    return v
  }
  function value_of(m, n, ck, cv, wrapped) {
    if (!is_ident(m)) fail(n, "unknown marker")
    if (m in isscalar) return wrapped ? verbatim(sv[m], m, n) : esc(sv[m])
    if (m == "protected_branches_inline") return branches()
    if (m == "verify_or_none") return verify_or_none()
    if (m in islist) {
      if (m == ck) return wrapped ? verbatim(cv, m, n) : esc(cv)
      fail(n, "list key @@" m "@@ used outside @@each " m "@@")
    }
    fail(n, "unknown marker @@" m "@@")
  }
  # expand(s): replace each @@key@@; the output is built left to right and never rescanned.
  # A marker written directly between backticks in the template (`@@k@@`) is a code-span value.
  function expand(s, n, ck, cv,   out, rest, i, j, m, wrapped) {
    out = ""
    rest = s
    while ((i = index(rest, "@@")) > 0) {
      out = out substr(rest, 1, i - 1)
      wrapped = (i > 1 && substr(rest, i - 1, 1) == "`")
      rest = substr(rest, i + 2)
      j = index(rest, "@@")
      if (j == 0) fail(n, "unknown marker")
      m = substr(rest, 1, j - 1)
      rest = substr(rest, j + 2)
      wrapped = (wrapped && substr(rest, 1, 1) == "`")
      out = out value_of(m, n, ck, cv, wrapped)
    }
    return out rest
  }
  # process_line(s): set outline to the expanded line; return 1 if it is to be emitted.
  function process_line(s, n, ck, cv,   keep, rest, j) {
    keep = 1
    if (substr(s, 1, 5) == "@@if ") {
      rest = substr(s, 6)
      j = index(rest, "@@")
      if (j == 0) fail(n, "unknown marker")
      keep = cond_holds(substr(rest, 1, j - 1), n)
      s = substr(rest, j + 2)
    }
    outline = expand(s, n, ck, cv)
    return keep
  }
  function is_each(t) {
    return (length(t) > 9 && substr(t, 1, 7) == "@@each " && substr(t, length(t) - 1) == "@@" \
      && index(substr(t, 3, length(t) - 4), "@@") == 0)
  }
  function push(s) { buf[++nbuf] = s }
  BEGIN {
    name = ENVIRON["DCB_RENDER_NAME"]
    lang = ENVIRON["DCB_RENDER_LANG"]
    data = ENVIRON["DCB_RENDER_DATA"]
    q = "\047"
    special = "\\]`*_[<>|"
    re_c0 = "[\001-\037\177]"
    re_tctl = "[\001-\010\013-\037\177]"
    re_c1 = "\302[\200-\237]"
    n = split(ENVIRON["DCB_RENDER_SCALARS"], a, " ")
    for (i = 1; i <= n; i++) isscalar[a[i]] = 1
    n = split(ENVIRON["DCB_RENDER_LISTS"], a, " ")
    for (i = 1; i <= n; i++) islist[a[i]] = 1
    freetext["owner"] = 1
    freetext["production"] = 1
    freetext["forbid_rule"] = 1
    load()
  }
  {
    if (index($0, "\034") > 0) fail(NR, "CR in template; convert to LF")
    if ($0 ~ re_tctl) fail(NR, "control character in template")
    t = trim($0)
    if (pending != "") {
      if (is_each(t)) fail(NR, "@@each@@ cannot be the line after @@each@@")
      if (ln[pending] > 0) {
        for (i = 1; i <= ln[pending]; i++)
          if (process_line($0, NR, pending, lv[pending, i])) push(outline)
      } else {
        # Zero values: the line is dropped, but it is still checked for errors.
        process_line($0, NR, pending, "")
      }
      pending = ""
      next
    }
    if (is_each(t)) {
      key = substr(t, 8, length(t) - 9)
      if (!is_ident(key)) fail(NR, "unknown marker")
      if (!(key in islist)) {
        if ((key in isscalar) || key == "protected_branches_inline" || key == "verify_or_none")
          fail(NR, "@@each " key "@@ needs a list key")
        fail(NR, "unknown marker @@each " key "@@")
      }
      pending = key
      each_nr = NR
      next
    }
    if (process_line($0, NR, "", "")) push(outline)
  }
  END {
    if (!failed && pending != "") fail(each_nr, "@@each@@ has no next line")
    if (failed) exit 1
    for (i = 1; i <= nbuf; i++) print buf[i]
  }
' < "$tmp/template" || exit 1
