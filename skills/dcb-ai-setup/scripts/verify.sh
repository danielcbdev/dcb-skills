#!/bin/sh
# Verify the Stage Generator manifest after apply and any proposed merges.
set -eu

case $0 in
  */*) script_dir=${0%/*} ;;
  *) script_dir=. ;;
esac
script_dir=$(CDPATH='' cd -P -- "$script_dir" && pwd -P) || exit 1
DCB_LIB="$script_dir/lib"
export DCB_LIB
# shellcheck disable=SC1091
. "$DCB_LIB/common.sh"
# shellcheck disable=SC1091
. "$DCB_LIB/policy.sh"
# shellcheck disable=SC1091
. "$DCB_LIB/secret-paths.sh"
# shellcheck disable=SC1091
. "$DCB_LIB/git-ops.sh"

LC_ALL=C
export LC_ALL
umask 077
[ "$#" -eq 2 ] || dcb_die 'verify: usage: verify.sh ROOT STAGING'

# Utilities can report private values or absolute paths. Keep their diagnostics private.
exec 2>/dev/null
checks='policy expected_files no_leftovers generated_present nothing_removed no_new_permissions
posture_not_weaker hookspath lf_only agents_md_size json_valid inside_root'

refuse() {
  for check in $checks; do
    if [ "$check" = "$1" ]; then
      printf 'fail %s %s\n' "$check" "$2"
    else
      printf 'fail %s verification preflight failed\n' "$check"
    fi
  done
  exit 1
}

root=$(dcb_git_physical_dir "$1") || refuse inside_root 'invalid project root'
stage=$(dcb_git_physical_dir "$2") || refuse inside_root 'invalid staging directory'
cr=$(printf '\r')
case $root:$stage in *"$cr"*) refuse inside_root 'unsafe directory name' ;; esac
case "$stage/" in "$root/"*) refuse inside_root 'staging overlaps project root' ;; esac
case "$root/" in "$stage/"*) refuse inside_root 'project root overlaps staging' ;; esac
[ "$root" != / ] && [ "$stage" != / ] || refuse inside_root 'staging overlaps project root'

# Preserve command-scope config, which apply included in its effective hooks path.
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_CONFIG
unset GIT_TRACE_PACK_ACCESS GIT_TRACE_PACKET GIT_TRACE_PACKFILE
unset GIT_TRACE_PERFORMANCE GIT_TRACE_SHALLOW GIT_TRACE_REFS GIT_TRACE_FSMONITOR
unset GIT_TRACE GIT_TRACE_SETUP GIT_TRACE2 GIT_TRACE2_EVENT GIT_TRACE2_PERF
export DCB_GIT_ROOT="$root"
if ! { [ ! -L "$root/.git" ] && { [ -d "$root/.git" ] || [ -f "$root/.git" ]; }; }; then
  refuse inside_root 'invalid project worktree'
fi
git_root=$(dcb_repo_root "$root") || refuse inside_root 'invalid project worktree'
[ "$root" = "$git_root" ] || refuse inside_root 'ROOT is not the worktree top level'

work=$(mktemp -d "$stage/.dcb-verify.XXXXXX") || refuse inside_root 'cannot create private staging scratch space'
trap 'rm -rf -- "$work"' EXIT
trap 'exit 1' HUP INT TERM
cd "$work" || refuse inside_root 'cannot enter private staging scratch space'
TMPDIR=$work
export TMPDIR

policy=docs/ai/policy.conf
manifest=.dcb-manifest
orig="$stage/.orig"

safe_regular() {
  dcb_is_artifact_file "$1" "$2" && [ -f "$1/$2" ] && [ -r "$1/$2" ]
}

safe_to_read() {
  secret_status=0
  dcb_is_secret_path "$1" "$work/secrets" "$work/exceptions" || secret_status=$?
  [ "$secret_status" -eq 1 ]
}

file_has_no_byte() {
  od -An -v -tu1 < "$1" > "$work/byte-scan" &&
    awk -v byte="$2" '{ for (i = 1; i <= NF; i++) if ($i == byte) exit 1 }' "$work/byte-scan"
}

# The validated staged policy bootstraps the read guard for all other data.
safe_regular "$stage" "$policy" || refuse inside_root 'unsafe or missing staged policy'
if ! { cat "$stage/$policy" > "$work/policy" &&
       dcb_policy_validate "$work/policy" > /dev/null &&
       dcb_policy_list "$work/policy" secret_path > "$work/secrets" &&
       dcb_policy_read_exceptions > "$work/default-exceptions" &&
       dcb_effective_read_exceptions "$work/secrets" "$work/default-exceptions" > "$work/exceptions"; }; then
  refuse policy 'invalid or unreadable staged policy'
fi

if ! { safe_regular "$stage" "$manifest" && safe_to_read "$manifest" &&
       file_has_no_byte "$stage/$manifest" 0; }; then
  refuse inside_root 'unsafe or missing artifact manifest'
fi
[ -d "$orig" ] && [ ! -L "$orig" ] || refuse inside_root 'unsafe or missing originals directory'

# Reject reserved paths, ownership mismatches and case or prefix aliases.
awk '
  !/^(managed|seed|block) [A-Za-z0-9._\/-]+$/ { exit 1 }
  {
    n = split($2, part, "/")
    if (tolower(part[1]) ~ /^(\.dcb-.*|\.orig|\.hookspath|\.hooks-enabled)$/ ||
        tolower($2) ~ /\.dcb-new(\/|$)/) exit 1
    prefix = ""
    for (i = 1; i <= n; i++) {
      prefix = prefix (i == 1 ? "" : "/") part[i]
      key = tolower(prefix)
      kind = (i == n ? "file" : "dir")
      if (key in seen && (seen[key] != prefix || types[key] != kind || kind == "file")) exit 1
      seen[key] = prefix
      types[key] = kind
    }
    block = ($2 == ".gitattributes" || $2 == ".cursorignore")
    if (($1 == "block") != block) exit 1
    print
  }
' "$stage/$manifest" > "$work/manifest" ||
  refuse inside_root 'invalid or unreadable artifact manifest'
grep -qxF "managed $policy" "$work/manifest" || refuse policy 'policy missing from artifact manifest'
grep -qxF 'managed AGENTS.md' "$work/manifest" || refuse expected_files 'AGENTS.md missing from artifact manifest'

if ! { safe_regular "$stage" .dcb-applied && safe_to_read .dcb-applied &&
       file_has_no_byte "$stage/.dcb-applied" 0; }; then
  refuse inside_root 'unsafe or missing apply completion inventory'
fi
awk '
  FILENAME == ARGV[1] { owner[$2] = $1; next }
  !/^(block|create|keep|merge|migrate|unchanged) [A-Za-z0-9._\/-]+$/ { exit 1 }
  {
    if (!($2 in owner) || seen[$2]++) exit 1
    if ($1 == "keep" && owner[$2] != "seed") exit 1
    if ($1 == "block" && owner[$2] != "block") exit 1
    if ($1 ~ /^(merge|migrate)$/ && owner[$2] != "managed") exit 1
    if ($1 == "unchanged" && owner[$2] == "seed") exit 1
    if ($1 == "migrate" && $2 !~ /^(AGENTS|CLAUDE)\.md$/) exit 1
    if ($1 == "merge" && $2 ~ /^(AGENTS|CLAUDE)\.md$/) exit 1
    print
  }
  END { for (path in owner) if (!seen[path]) exit 1 }
' "$work/manifest" "$stage/.dcb-applied" > "$work/applied" ||
  refuse inside_root 'apply completion inventory differs from the artifact manifest'

missing=no
while read -r class rel; do
  if ! { safe_regular "$stage" "$rel" &&
         dcb_is_artifact_file "$root" "$rel" &&
         dcb_is_artifact_file "$stage" ".orig/$rel" &&
         safe_to_read "$rel"; }; then
    refuse inside_root 'unsafe, secret-matched, or unreadable artifact'
  fi
  case $class:$rel in
    block:* | merge:* | migrate:* | unchanged:.cursorignore | unchanged:.gitattributes)
      if ! { [ -f "$orig/$rel" ] && [ -r "$orig/$rel" ] && safe_to_read ".orig/$rel"; }; then
        refuse inside_root 'missing, unsafe, or secret-matched original'
      fi
      ;;
    *) [ ! -e "$orig/$rel" ] || refuse inside_root 'unexpected original snapshot' ;;
  esac
  if [ ! -f "$root/$rel" ] || [ ! -r "$root/$rel" ]; then missing=yes; fi
done < "$work/applied"

result_code=0
emit() {
  printf '%s %s %s\n' "$1" "$2" "$3"
  if [ "$1" = fail ]; then result_code=1; fi
}

check_result() {
  if [ "$1" = yes ]; then
    emit ok "$2" "$3"
  else
    emit fail "$2" "$4"
  fi
}

verify_hookspath() {
  snapshot="$orig/.hookspath"
  marker="$orig/.hooks-enabled"
  safe_regular "$stage" .orig/.hookspath &&
    safe_to_read .orig/.hookspath &&
    dcb_is_artifact_file "$stage" .orig/.hooks-enabled || return 1
  hook_status=0
  dcb_git config --get core.hooksPath > "$work/hookspath" 2> "$work/git-error" || hook_status=$?
  case $hook_status in
    0) [ -s "$work/hookspath" ] || return 1 ;;
    1) [ ! -s "$work/git-error" ] && [ ! -s "$work/hookspath" ] || return 1 ;;
    *) return 1 ;;
  esac
  if [ ! -e "$marker" ]; then
    cmp -s "$snapshot" "$work/hookspath"
    return
  fi
  safe_to_read .orig/.hooks-enabled && [ -r "$marker" ] && [ ! -s "$marker" ] || return 1
  printf '\n' > "$work/empty-hookspath" && printf '.githooks\n' > "$work/enabled-hookspath" || return 1
  { [ ! -s "$snapshot" ] || cmp -s "$snapshot" "$work/empty-hookspath"; } &&
    cmp -s "$work/hookspath" "$work/enabled-hookspath" &&
    dcb_git config --local --get core.hooksPath > "$work/local-hookspath" &&
    cmp -s "$work/local-hookspath" "$work/enabled-hookspath" &&
    [ "$(dcb_policy_get "$work/policy" git_hooks)" = yes ] || return 1
  for hook in pre-commit pre-push pre-merge-commit dcb-protected-branches dcb-secret-paths dcb-secret-exceptions; do
    grep -qxF "managed .githooks/$hook" "$work/manifest" &&
      cmp -s "$stage/.githooks/$hook" "$root/.githooks/$hook" || return 1
  done
}

# Use byte offsets so comparisons preserve CRLF and incomplete lines outside the block.
block_offsets() {
  od -An -v -tu1 < "$1" > "$work/block-bytes" || return 1
  awk -v begin="$begin" -v end="$end" '
    function marker(terminated, text) {
      text = line
      if (terminated) sub(/\r$/, "", text)
      if (text == begin) {
        if (seen) bad = 1
        seen = 1
        start = offset
      } else if (text == end) {
        if (!seen || stopped) bad = 1
        stopped = 1
        stop = bytes
      }
      offset = bytes
      line = ""
    }
    BEGIN { longest = (length(begin) > length(end) ? length(begin) : length(end)) + 1 }
    {
      for (i = 1; i <= NF; i++) {
        bytes++
        last = $i
        if (last == 10) marker(1)
        else if (length(line) <= longest) line = line (last == 0 ? "|" : sprintf("%c", last))
      }
    }
    END {
      if (bytes > offset) marker(0)
      if (bad || seen != stopped) exit 1
      printf "%d %d %d %d\n", (seen ? start : -1), (seen ? stop : -1), bytes, (last == 10)
    }
  ' "$work/block-bytes"
}

verify_block() {
  staged=$1
  original=$2
  final=$3
  {
    IFS= read -r begin && IFS= read -r end && [ -n "$begin" ] && [ -n "$end" ] && [ "$begin" != "$end" ]
  } < "$script_dir/data/block-markers.txt" || return 1
  block_offsets "$staged" > "$work/offsets" &&
    read -r start stop length file_lf < "$work/offsets" &&
    [ "$start" -eq 0 ] && [ "$stop" -eq "$length" ] && [ "$file_lf" -eq 1 ] || return 1
  block_offsets "$final" > "$work/offsets" &&
    read -r start stop length file_lf < "$work/offsets" && [ "$start" -ge 0 ] || return 1
  dd bs=1 skip="$start" count="$((stop - start))" < "$final" > "$work/installed-block" &&
    cmp -s "$staged" "$work/installed-block" || return 1

  [ -f "$original" ] || return 0
  if ! block_offsets "$original" > "$work/offsets" ||
     ! read -r start stop length file_lf < "$work/offsets"; then
    retained=no
    return 0
  fi
  if ! {
    if [ "$start" -ge 0 ]; then
      dd bs=1 count="$start" < "$original" &&
        cat "$staged" && dd bs=1 skip="$stop" < "$original"
    elif [ "$rel" = .cursorignore ]; then
      cat "$staged" "$original"
    else
      cat "$original" &&
        { [ "$length" -eq 0 ] || [ "$file_lf" -eq 1 ] || printf '\n'; } &&
        cat "$staged"
    fi
  } > "$work/expected-block" || ! cmp -s "$work/expected-block" "$final"; then
    retained=no
    return 0
  fi

  if [ "$rel" = .cursorignore ]; then
    # Stage already reports the unverified glob capability. Detect user negations.
    if [ "$start" -ge 0 ]; then
      dd bs=1 count="$start" < "$original" > "$work/outside" &&
        dd bs=1 skip="$stop" < "$original" >> "$work/outside" || return 1
    else
      cat "$original" > "$work/outside" || return 1
    fi
    grep_status=0
    grep -a -q '^!' "$work/outside" || grep_status=$?
    case $grep_status in
      0) cursor_negations=yes ;;
      1) ;;
      *) return 1 ;;
    esac
  fi
}

# Extract records scoped by permission kind or hook event. In Codex rules,
# accept only literal prefix_rule calls. The input is data and is never run.
# Unsupported shapes fail closed. This extractor does not certify JSON syntax.
extract_config() {
  file_has_no_byte "$1" 0 || return 1
  awk -v format="$2" '
    function bad() { exit 1 }
    function char() { return substr(input, pos, 1) }
    function space(    c) {
      while (pos <= size) {
        c = char()
        if (c ~ /[ \t\r\n]/) pos++
        else if (format == "rules" && c == "#") {
          while (pos <= size && char() != "\n") pos++
        } else break
      }
    }
    function accept(token) {
      space()
      if (substr(input, pos, length(token)) != token) return 0
      pos += length(token)
      return 1
    }
    function need(token) { if (!accept(token)) bad() }
    function hex(count,    c, i, value) {
      for (i = 0; i < count; i++) {
        c = index("0123456789abcdef", tolower(char())) - 1
        if (c < 0 || pos > size) bad()
        value = value * 16 + c
        pos++
      }
      return value
    }
    function utf8(n) {
      if (n >= 65536) return sprintf("%c%c%c%c", 240 + int(n / 262144),
                                    128 + int(n / 4096) % 64, 128 + int(n / 64) % 64, 128 + n % 64)
      if (n >= 2048) return sprintf("%c%c%c", 224 + int(n / 4096), 128 + int(n / 64) % 64, 128 + n % 64)
      if (n >= 128) return sprintf("%c%c", 192 + int(n / 64), 128 + n % 64)
      return sprintf("%c", n)
    }
    function string(    q, c, n, low, out, escaped) {
      space()
      q = char()
      if (q != "\"" && !(format == "rules" && q == single)) bad()
      pos++
      while (pos <= size) {
        c = char()
        pos++
        if (c == q) return out
        if (c ~ /[\001-\037]/) bad()
        if (c == "\\") {
          escaped = char()
          pos++
          if (escaped == "u") {
            n = hex(4)
            if (n >= 55296 && n <= 56319) {
              if (substr(input, pos, 2) != "\\u") bad()
              pos += 2
              low = hex(4)
              if (low < 56320 || low > 57343) bad()
              n = 65536 + (n - 55296) * 1024 + low - 56320
            } else if (n >= 56320 && n <= 57343) bad()
            if (!n) bad()
            c = utf8(n)
          } else if (escaped == "\\" || escaped == "\"" || (format == "rules" && escaped == single)) c = escaped
          else if (escaped == "/" && format != "rules") c = escaped
          else if (escaped in controls) c = controls[escaped]
          else bad()
        }
        out = out c
      }
      bad()
    }
    # Canonical strings keep records line-delimited, even for escaped newlines.
    function quote(s,    i, c, out) {
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (c == "\"" || c == "\\") out = out "\\" c
        else if (c in encoded) out = out encoded[c]
        else out = out c
      }
      return "\"" out "\""
    }
    function object(scope, depth,    id, key, child, item, i, j, k, count, out) {
      need("{")
      if (accept("}")) return "{}"
      id = ++objects
      do {
        key = string()
        if ((id, key) in member) bad()
        need(":")
        child = ""
        if (scope == "root" && key == "permissions" && format == "claude") child = "permissions"
        if (scope == "root" && key == "hooks") child = "hooks"
        if (scope == "permissions" && key ~ /^(allow|ask|deny)$/) child = key
        if (scope == "hooks") child = "event " quote(key)
        item = value(child, depth + 1)
        if (child != "") print "scope " child
        if (scope == "root" && child == "") {
          if (key == "version" && format == "cursor") print "version " item
          else print "setting " quote(key) " " item
          if (key == "disableAllHooks" && item != "false") print "allow disableAllHooks " item
        }
        if (scope == "permissions" && key !~ /^(allow|ask|deny)$/) print "allow option " quote(key) " " item
        member[id, key] = item
        # Canonicalize object key order inside hook entries.
        for (i = count; i > 0 && quote(keys[id, i]) > quote(key); i--) keys[id, i+1] = keys[id, i]
        keys[id, i+1] = key
        count++
      } while (accept(","))
      need("}")
      out = "{"
      for (j = 1; j <= count; j++) {
        k = keys[id, j]
        out = out (j > 1 ? "," : "") quote(k) ":" member[id, k]
        delete member[id, k]
        delete keys[id, j]
      }
      return out "}"
    }
    function list(scope, depth,    item, out, separator) {
      need("[")
      out = "["
      if (accept("]")) return "[]"
      do {
        item = value("", depth + 1)
        if (scope ~ /^(allow|ask|deny)$/ && substr(item, 1, 1) != "\"") bad()
        if (scope ~ /^event / && substr(item, 1, 1) != "{") bad()
        if (scope != "") print scope " " item
        out = out separator item
        separator = ","
      } while (accept(","))
      need("]")
      return out "]"
    }
    function value(scope, depth,    c, scalar) {
      if (depth > 64) bad()
      space()
      c = char()
      if (scope ~ /^(root|permissions|hooks)$/ && c != "{") bad()
      if (scope ~ /^(allow|ask|deny|event )/ && c != "[") bad()
      if (c == "{") return object(scope, depth)
      if (c == "[") return list(scope, depth)
      if (c == "\"") return quote(string())
      if (!match(substr(input, pos), /^(true|false|null|-?(0|[1-9][0-9]*)(\.[0-9]+)?([Ee][-+]?[0-9]+)?)/)) bad()
      scalar = substr(input, pos, RLENGTH)
      pos += RLENGTH
      return scalar
    }
    function rule_list(level,    out, separator, item) {
      need("[")
      out = "["
      if (accept("]")) {
        if (level) bad()
        return "[]"
      }
      for (;;) {
        space()
        if (char() == "[" && level == 1) item = rule_list(2)
        else item = quote(string())
        out = out separator item
        separator = ","
        if (accept("]")) return out "]"
        need(",")
        if (accept("]")) return out "]"
      }
    }
    function rule(    key, decision, pattern, justification, example, counterexample, id) {
      need("prefix_rule")
      while (pos <= size && char() ~ /[ \t]/) pos++
      if (char() != "(") bad()
      pos++
      id = ++rules
      for (;;) {
        space()
        if (!match(substr(input, pos), /^(decision|pattern|justification|match|not_match)/)) bad()
        key = substr(input, pos, RLENGTH)
        pos += RLENGTH
        if (seen[id, key]++) bad()
        need("=")
        if (key == "pattern") pattern = rule_list(1)
        else if (key == "decision") decision = string()
        else if (key == "justification") justification = quote(string())
        else if (key == "match") example = rule_list(0)
        else counterexample = rule_list(0)
        if (accept(")")) break
        need(",")
        if (accept(")")) break
      }
      if (pattern == "" || decision !~ /^(allow|prompt|forbidden)$/) bad()
      while (pos <= size && char() ~ /[ \t\r]/) pos++
      if (pos <= size && char() != "\n" && char() != "#") bad()
      print decision " " pattern " " justification " " example " " counterexample
    }
    BEGIN {
      single = sprintf("%c", 39)
      controls["n"] = "\n"; controls["r"] = "\r"; controls["t"] = "\t"
      controls["b"] = "\b"; controls["f"] = "\f"
      for (i = 1; i < 32; i++) encoded[sprintf("%c", i)] = sprintf("\\u%04x", i)
    }
    { input = input $0 "\n" }
    END {
      pos = 1
      size = length(input)
      space()
      if (format == "rules") {
        while (pos <= size) { rule(); space() }
      } else {
        value("root", 0)
        space()
        if (pos <= size) bad()
      }
    }
  ' < "$1"
}

compare_entries() {
  awk '
    $1 == "posture" {
      # Posture values may change within their strictness order, but the
      # merge cannot introduce a posture field absent from both inputs.
      if (FILENAME == ARGV[3] && !($2 in posture)) print "permissions"
      else if (FILENAME != ARGV[3]) posture[$2] = 1
      next
    }
    FILENAME == ARGV[1] {
      staged[$0] = 1
      next
    }
    FILENAME == ARGV[2] { original[$0]++; next }
    { final[$0]++ }
    END {
      # Generated schema metadata is optional. Preserve any original schema.
      for (record in staged)
        if (record !~ /^setting "\$schema" / && !(record in final)) print "generated"
      for (record in original)
        if (final[record] < original[record]) print "retained"
      for (record in final) {
        limit = original[record] + 0
        if (record !~ /^allow / && !limit && (record in staged)) limit = 1
        if (final[record] > limit) print "permissions"
      }
    }
  ' "$1" "$2" "$3" > "$work/config-findings" || return 1
  while IFS= read -r finding; do
    case $finding in
      generated) generated=no ;;
      retained) retained=no ;;
      permissions) permissions=no ;;
    esac
  done < "$work/config-findings"
}

verify_config() {
  : > "$work/original-config" || return 1
  extract_config "$1" "$4" > "$work/staged-config" &&
    extract_config "$3" "$4" > "$work/final-config" || return 1
  if [ -f "$2" ]; then
    extract_config "$2" "$4" > "$work/original-config" || return 1
  fi
  compare_entries "$work/staged-config" "$work/original-config" "$work/final-config"
}

# Read unambiguous TOML assignments and their table scopes. Posture keys have
# their own comparison, while all other named assignments retain their values.
extract_toml() {
  file_has_no_byte "$1" 0 || return 1
  awk '
    function trim(s) { sub(/^[ \t]*/, "", s); sub(/[ \t]*$/, "", s); return s }
    function uncomment(s,    i, c, q) {
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (q == "" && c == "#") return substr(s, 1, i-1)
        if (q == "" && (c == double || c == single)) {
          q = c
          if (substr(s, i, 3) == q q q) exit 1
        } else if (c == q) q = ""
        else if (q == double && c == "\\") i++
      }
      if (q != "") exit 1
      return s
    }
    function bare(s,    q) {
      q = substr(s, 1, 1)
      if ((q == single || q == double) && substr(s, length(s), 1) == q)
        return substr(s, 2, length(s)-2)
      return s
    }
    function scope(path) {
      if (kind[path] == "value") exit 1
      if (!(path in scopes)) print "scope " path
      scopes[path] = 1
    }
    # Length-prefix each key component so a quoted literal dot stays distinct
    # from a dotted path. Array table instances retain their order and scope.
    function key_path(s, base, declaration,    path, part) {
      path = base
      for (;;) {
        if (!match(s, "^" atom)) exit 1
        part = bare(substr(s, 1, RLENGTH))
        path = path length(part) ":" part
        s = trim(substr(s, RLENGTH + 1))
        if (s == "") break
        if (substr(s, 1, 1) != ".") exit 1
        s = trim(substr(s, 2))
        if (kind[path] == "array") {
          if (declaration == "value") exit 1
          path = path "@" instances[path] ";"
        } else if (declaration == "value") dotted[path] = 1
        scope(path)
      }
      if (declaration == "array") {
        if ((path in scopes) || (kind[path] != "" && kind[path] != "array")) exit 1
        kind[path] = "array"
        path = path "@" (++instances[path]) ";"
        scope(path)
      } else if (declaration == "table") {
        if (kind[path] != "" || dotted[path]) exit 1
        scope(path)
        kind[path] = "table"
      } else {
        if (kind[path] != "" || (path in scopes)) exit 1
        kind[path] = "value"
      }
      return path
    }
    function canonical_value(s,    i, c, q, depth, pending, previous, out) {
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (q != "") {
          if (c == q) q = ""
          else if (q == double && c == "\\") c = c substr(s, ++i, 1)
        } else {
          if (c ~ /[ \t]/) { pending = 1; continue }
          if (pending && out != "" && !index("[]{}=,", previous) && !index("[]{}=,", c)) out = out " "
          pending = 0
          if (c == double || c == single) q = c
          if (c == "[" || c == "{") stack[++depth] = c
          else if ((c == "]" && stack[depth] == "[") || (c == "}" && stack[depth] == "{")) depth--
          else if (c == "]" || c == "}") exit 1
        }
        out = out c
        previous = c
      }
      if (depth || q != "") exit 1
      return out
    }
    BEGIN {
      single = sprintf("%c", 39)
      double = "\""
      atom = "([A-Za-z0-9_-]+|\"[^\"\\\\]*\"|" single "[^" single "]*" single ")"
      keyre = atom "([ \t]*\\.[ \t]*" atom ")*"
    }
    {
      sub(/\r$/, "")
      line = trim(uncomment($0))
      if (line == "") next
      if (line ~ /^\[/) {
        if (line ~ ("^\\[\\[[ \t]*" keyre "[ \t]*\\]\\]$")) {
          table = trim(substr(line, 3, length(line)-4))
          declaration = "array"
        } else {
          if (line !~ ("^\\[[ \t]*" keyre "[ \t]*\\]$")) exit 1
          table = trim(substr(line, 2, length(line)-2))
          declaration = "table"
        }
        if (bare(table) ~ /^(sandbox_mode|approval_policy)$/) exit 1
        if (bare(table) == "sandbox_workspace_write" && declaration != "table") exit 1
        area = key_path(table, "", declaration)
        workspace = (bare(table) == "sandbox_workspace_write")
        next
      }
      if (!match(line, "^" keyre "[ \t]*=")) exit 1
      key = trim(substr(line, 1, RLENGTH-1))
      val = trim(substr(line, RLENGTH+1))
      if (val == "") exit 1
      if (!match(key, "^" atom)) exit 1
      head = bare(substr(key, 1, RLENGTH))
      path = key_path(key, area, "value")
      if (area == "" && head ~ /^(sandbox_mode|approval_policy|sandbox_workspace_write)$/) {
        if (head == "sandbox_workspace_write" || bare(key) != head) exit 1
        if (val !~ /^"[A-Za-z-]+"$/ && val !~ ("^" single "[A-Za-z-]+" single "$")) exit 1
        print "posture", head, bare(val)
      } else if (workspace && head == "network_access") {
        if (bare(key) != head || val !~ /^(true|false)$/) exit 1
        print "posture", head, val
      } else print "setting " path " " canonical_value(val)
    }
  ' < "$1"
}

verify_posture() {
  : > "$work/original-posture" || return 1
  extract_toml "$1" > "$work/staged-posture" &&
    extract_toml "$3" > "$work/final-posture" || return 1
  if [ -f "$2" ]; then
    extract_toml "$2" > "$work/original-posture" || return 1
  fi
  compare_entries "$work/staged-posture" "$work/original-posture" "$work/final-posture" || return 1
  if ! awk '
    BEGIN {
      rank["sandbox_mode", "danger-full-access"] = 1
      rank["sandbox_mode", "workspace-write"] = 2
      rank["sandbox_mode", "read-only"] = 3
      rank["approval_policy", "never"] = 1
      rank["approval_policy", "on-failure"] = 2
      rank["approval_policy", "on-request"] = 3
      rank["approval_policy", "untrusted"] = 4
      rank["network_access", "true"] = 1
      rank["network_access", "false"] = 2
    }
    $1 != "posture" { next }
    !($2 SUBSEP $3 in rank) { bad = 1 }
    FILENAME == ARGV[1] { staged[$2] = $3; next }
    FILENAME == ARGV[2] { original[$2] = $3; next }
    { final[$2] = $3 }
    END {
      if (bad || staged["approval_policy"] == "untrusted") exit 1
      if (final["approval_policy"] == "untrusted" && original["approval_policy"] != "untrusted") exit 1
      for (key in staged) if (rank[key, final[key]] < rank[key, staged[key]]) exit 1
      for (key in original) if (rank[key, final[key]] < rank[key, original[key]]) exit 1
      if (final["approval_policy"] == "untrusted") print "untrusted"
    }
  ' "$work/staged-posture" "$work/original-posture" "$work/final-posture" > "$work/posture-finding"; then
    posture=no
  elif [ -s "$work/posture-finding" ]; then
    untrusted=yes
  fi
}

json_validates() (
  case $validator in
    jq) jq -s -e 'length == 1' < "$1" > /dev/null ;;
    python3)
      python3 -I -S -B -c 'import json, sys
def invalid_constant(value):
    raise ValueError()
json.load(sys.stdin.buffer, parse_constant=invalid_constant)' < "$1" > /dev/null
      ;;
    node)
      unset NODE_OPTIONS NODE_PATH NODE_REDIRECT_WARNINGS NODE_V8_COVERAGE NODE_COMPILE_CACHE
      node -e 'JSON.parse(require("fs").readFileSync(0, "utf8"))' < "$1" > /dev/null
      ;;
  esac
)

generated=yes
retained=yes
permissions=yes
posture=yes
untrusted=no
cursor_negations=no
lf=yes
json=yes
json_present=no
validator=
for tool in jq python3 node; do
  if dcb_has_cmd "$tool"; then validator=$tool; break; fi
done
os=$(dcb_os)

while read -r _ rel; do
  staged="$stage/$rel"
  original="$orig/$rel"
  final="$root/$rel"
  case $rel in
    *.json)
      json_present=yes
      if [ -n "$validator" ]; then
        json_validates "$staged" && json_validates "$final" || json=no
      fi
      ;;
  esac
  case $rel in
    .claude/settings.json) kind=claude ;;
    .cursor/hooks.json) kind=cursor ;;
    .codex/rules/dcb.rules) kind=rules ;;
    *) kind= ;;
  esac
  if [ -n "$kind" ] && ! verify_config "$staged" "$original" "$final" "$kind"; then
    generated=no
    retained=no
    permissions=no
  fi
  case $rel in
    .codex/config.toml)
      if ! verify_posture "$staged" "$original" "$final"; then
        posture=no
        generated=no
        retained=no
        permissions=no
      fi
      ;;
    .cursorignore | .gitattributes) verify_block "$staged" "$original" "$final" || generated=no ;;
    .githooks/* | docs/ai/hooks/*.sh) cmp -s "$staged" "$final" || generated=no ;;
  esac
  case $rel in
    .githooks/* | docs/ai/hooks/*.sh | docs/ai/policy.conf) file_has_no_byte "$final" 13 || lf=no ;;
  esac
  case $rel in
    .githooks/pre-commit | .githooks/pre-push | .githooks/pre-merge-commit | docs/ai/hooks/*.sh)
      [ "$os" = windows ] || [ -x "$final" ] || lf=no
      ;;
  esac
done < "$work/manifest"

if dcb_policy_validate "$root/$policy" > /dev/null && cmp -s "$work/policy" "$root/$policy"; then
  emit ok policy 'installed policy matches the validated staging policy'
else
  emit fail policy 'installed policy is invalid, unreadable, or differs from staging'
fi
if [ "$missing" = no ]; then
  emit ok expected_files 'manifest artifacts exist and are readable'
else
  emit fail expected_files 'a manifest artifact is missing or unreadable'
fi
if ! find "$root" -name '.[Gg][Ii][Tt]' -prune -o -name '*.dcb-new' -print > "$work/leftovers"; then
  emit fail no_leftovers 'project tree scan failed'
elif [ -s "$work/leftovers" ]; then
  emit fail no_leftovers 'a pending .dcb-new proposal remains'
else
  emit ok no_leftovers 'no pending .dcb-new proposals'
fi
if [ "$generated" = no ]; then
  emit fail generated_present 'generated entries are missing or could not be verified'
elif [ "$cursor_negations" = yes ]; then
  emit warn generated_present 'generated entries present and user .cursorignore negations retained with unverified behavior'
else
  emit ok generated_present 'generated entries present in their intended scopes'
fi
check_result "$retained" nothing_removed 'snapshotted entries and block surroundings retained' 'original entries were removed or could not be verified'
check_result "$permissions" no_new_permissions 'checked additions are within the staged and original configurations' 'unauthorized additions found or comparison failed'
if [ "$posture" = no ]; then
  emit fail posture_not_weaker 'posture weakened or could not be verified'
elif [ "$untrusted" = yes ]; then
  emit warn posture_not_weaker 'original untrusted approval setting retained (unsupported by Codex)'
else
  emit ok posture_not_weaker 'checked posture retains staged and original minimums'
fi
if verify_hookspath; then
  emit ok hookspath 'effective hooks path preserved or activated by apply'
else
  emit fail hookspath 'effective hooks path or activation metadata differs from the apply baseline'
fi
check_result "$lf" lf_only 'checked hook and policy files use LF and required modes' 'line endings, executable mode, or file read failed'
if size=$(wc -c < "$root/AGENTS.md") && [ "$size" -le 6144 ]; then
  emit ok agents_md_size 'AGENTS.md is within 6144 bytes'
else
  emit fail agents_md_size 'AGENTS.md is unreadable or exceeds 6144 bytes'
fi
if [ "$json_present" = no ]; then
  emit ok json_valid 'no JSON artifacts in manifest'
elif [ -z "$validator" ]; then
  emit warn json_unvalidated 'jq, python3 and node are unavailable'
else
  check_result "$json" json_valid 'staged and installed JSON artifacts are valid' 'a staged or installed JSON artifact failed syntax validation'
fi
emit ok inside_root 'manifest destinations have safe paths within the project root'
exit "$result_code"
