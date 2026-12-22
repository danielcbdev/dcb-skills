#!/bin/sh
# docs/ai/hooks/session-start.sh: prints the current work state at the start of an agent session.
# Managed by dcb-ai-setup; static, it needs no other dcb file and no policy.
#
# Usage: sh docs/ai/hooks/session-start.sh [--json]
#   Plain text (Claude Code), or with --json one line {"additional_context": "<text>"} (Cursor).
#
# Contract (spec 05, threat T12): reads only files inside docs/ai/ (never a symlink), never runs
# project code, no network, no writes, output capped at 4096 bytes, and it always exits 0 so it
# can never block a session. Outside a repository (or when the work tree is not the directory that
# holds .git) it prints nothing ({} with --json).
#
# Caps (the output never floods the agent's context):
#   - each file is read through head -c 65536;
#   - "next step": at most 20 lines; status: at most 40 table rows, then "[dcb] (N more rows
#     omitted)";
#   - everything before the last line is cut at 4096 - (size of the last line) - 2 bytes, so the
#     final line ("[dcb] follow section 3 of AGENTS.md before acting.", the same in every
#     language) always survives and the plain output is at most 4096 bytes. With --json the cut
#     happens on the plain text (4096 bytes), then it is escaped, and an incomplete UTF-8 sequence
#     at the cut is replaced with "?"; the raw JSON line is at most about 8.3 KB (every kept byte
#     escapes to at most two).
#   - both modes remove control bytes other than TAB and newline (NUL..BS, VT..US including ESC
#     and CR, and DEL) before the cut. Both modes replace C1 controls and invalid UTF-8 with "?";
#     no terminal escape reaches the agent and --json never needs a six-byte \u00XX escape.
set -u

# Any exit is status 0, whatever fails below (set -u, a closed pipe, a signal).
trap 'exit 0' EXIT HUP INT TERM PIPE

# PATH hardening, shell builtins only (nothing external has run yet): keep the absolute entries.
# An empty or relative entry would run a program planted in the repository (for example ./git).
# Same logic as dcb_safe_path in the skill's lib/common.sh.
_dcb_new=""
_dcb_oldifs="$IFS"
case "$-" in *f*) _dcb_noglob=1 ;; *) _dcb_noglob=0 ;; esac
set -f
IFS=:
# shellcheck disable=SC2086
for _dcb_p in ${PATH:-}; do
  case "$_dcb_p" in
    /*) _dcb_new="${_dcb_new:+$_dcb_new:}$_dcb_p" ;;
  esac
done
IFS="$_dcb_oldifs"
if [ "$_dcb_noglob" -eq 0 ]; then set +f; fi
PATH="${_dcb_new:-/usr/bin:/bin}"
export PATH

# dcb_hook_slug BRANCH: same result as dcb_slug in lib/common.sh ("/" -> "--", every byte outside
# [A-Za-z0-9._-] -> "-"). A test keeps the two equal.
dcb_hook_slug() {
  printf '%s' "$1" 2> /dev/null | LC_ALL=C tr -c 'A-Za-z0-9._/-' '-' 2> /dev/null | LC_ALL=C sed -e 's#/#--#g' 2> /dev/null
}

# dcb_hook_next_step FILE: the text under "## Next step (exact)" up to the next line starting
# with "#": blank lines dropped, at most 20 lines, the first one prefixed with the label.
dcb_hook_next_step() {
  head -c 65536 < "$1" 2> /dev/null | LC_ALL=C awk '
    { line = $0; sub(/\r$/, "", line); sub(/ +$/, "", line) }
    found == 0 { if (line ~ /^## +Next step \(exact\)$/) found = 1; next }
    line ~ /^#/ { exit }
    line ~ /^ *$/ { next }
    { n++; if (n > 20) exit; printf "%s%s\n", (n == 1 ? "[dcb] next step: " : ""), line }
  ' 2> /dev/null
}

# dcb_hook_status FILE: the table rows (lines starting with "|", indented by up to 3 spaces), at
# most 40, then a line saying how many more there were.
dcb_hook_status() {
  head -c 65536 < "$1" 2> /dev/null | LC_ALL=C awk '
    { line = $0; sub(/\r$/, "", line) }
    line ~ /^ ? ? ?\|/ { n++; if (n <= 40) print line }
    END { if (n > 40) printf "[dcb] (%d more rows omitted)\n", n - 40 }
  ' 2> /dev/null
}

# dcb_hook_strip: remove control bytes other than TAB and newline (NUL..BS, VT..US including ESC
# and CR, and DEL) from stdin.
dcb_hook_strip() {
  LC_ALL=C tr -d '\000-\010\013-\037\177' 2> /dev/null
}

# Replace invalid UTF-8 and C1 controls after the byte cap, preserving valid UTF-8.
dcb_hook_sanitize() {
  LC_ALL=C awk '
    BEGIN { hi = ""; for (i = 128; i < 256; i++) hi = hi sprintf("%c", i) }
    function ord(c) { return 127 + index(hi, c) }
    function seqlen(s, k, n, b, need, lo, up, m, bm) {
      b = ord(substr(s, k, 1))
      if (b < 194 || b > 244) return 0
      need = (b < 224) ? 1 : (b < 240) ? 2 : 3
      lo = 128; up = 191
      if (b == 224) lo = 160
      else if (b == 237) up = 159
      else if (b == 240) lo = 144
      else if (b == 244) up = 143
      for (m = 1; m <= need; m++) {
        if (k + m > n) return -1
        bm = ord(substr(s, k + m, 1))
        if (bm < lo || bm > up) return 0
        lo = 128; up = 191
      }
      return need + 1
    }
    {
      out = ""; n = length($0); k = 1
      while (k <= n) {
        c = substr($0, k, 1)
        if (index(hi, c) == 0) { out = out c; k++; continue }
        len = seqlen($0, k, n)
        if (len < 0) { out = out "?"; break }
        if (len == 0) { out = out "?"; k++; continue }
        if (ord(c) == 194 && ord(substr($0, k + 1, 1)) <= 159) out = out "?"
        else out = out substr($0, k, len)
        k += len
      }
      printf "%s%s", (NR > 1 ? "\n" : ""), out
    }
  ' 2> /dev/null
}

# dcb_hook_json_escape: stdin lines -> one JSON string body (no quotes): \ and " escaped, newline
# as \n, tab as \t, CR as \r, every other control byte as \u00XX (the input holds none: it was
# stripped; the escapes stay as a safety net). A byte that is not part of a
# valid UTF-8 sequence becomes "?". The second to last line is the cut one: an incomplete UTF-8
# sequence at its end is dropped. Bytes are classified by their index in a table (LC_ALL=C).
dcb_hook_json_escape() {
  LC_ALL=C awk '
    BEGIN {
      ctl = ""
      for (i = 1; i < 32; i++) ctl = ctl sprintf("%c", i)
      hi = ""
      for (i = 128; i < 256; i++) hi = hi sprintf("%c", i)
    }
    function ord(c) { return 127 + index(hi, c) }
    # seqlen(s, k, n): length of the valid UTF-8 sequence starting at byte k of s (n bytes), 0 when
    # invalid, -1 when valid so far but cut short by the end of s.
    function seqlen(s, k, n,   b, need, lo, up, m, bm) {
      b = ord(substr(s, k, 1))
      if (b < 194 || b > 244) return 0
      need = (b < 224) ? 1 : (b < 240) ? 2 : 3
      lo = 128; up = 191
      if (b == 224) lo = 160
      else if (b == 237) up = 159
      else if (b == 240) lo = 144
      else if (b == 244) up = 143
      for (m = 1; m <= need; m++) {
        if (k + m > n) return -1
        bm = ord(substr(s, k + m, 1))
        if (bm < lo || bm > up) return 0
        lo = 128; up = 191
      }
      return need + 1
    }
    { rec[NR] = $0 }
    END {
      for (r = 1; r <= NR; r++) {
        s = rec[r]
        n = length(s)
        out = ""
        k = 1
        while (k <= n) {
          c = substr(s, k, 1)
          if (c == "\\") { out = out "\\\\"; k++ }
          else if (c == "\"") { out = out "\\\""; k++ }
          else if (index(hi, c) > 0) {
            len = seqlen(s, k, n)
            if (len > 0) { out = out substr(s, k, len); k += len }
            else if (len < 0 && r == NR - 1) k = n + 1
            else { out = out "?"; k++ }
          } else {
            j = index(ctl, c)
            if (j == 0) out = out c
            else if (j == 9) out = out "\\t"
            else if (j == 13) out = out "\\r"
            else out = out sprintf("\\u%04x", j)
            k++
          }
        }
        printf "%s%s", (r > 1 ? "\\n" : ""), out
      }
    }
  ' 2> /dev/null
}

# dcb_hook_body: the plain-text report without its last line. Runs in the repository root.
dcb_hook_body() {
  printf '[dcb] branch: %s\n' "$branch"
  # docs, docs/ai and docs/ai/work must be real directories, the two files real files: a symlink
  # could point outside docs/ai/.
  if [ -d docs/ai ] && [ ! -L docs ] && [ ! -L docs/ai ]; then
    if [ -n "$branch_slug" ] && [ ! -L docs/ai/work ] &&
      [ -f "docs/ai/work/$branch_slug.md" ] && [ ! -L "docs/ai/work/$branch_slug.md" ]; then
      dcb_hook_next_step "docs/ai/work/$branch_slug.md"
    fi
    if [ -f docs/ai/STATUS.md ] && [ ! -L docs/ai/STATUS.md ]; then
      printf '[dcb] status:\n'
      dcb_hook_status docs/ai/STATUS.md
    fi
  fi
}

json=0
if [ "${1:-}" = "--json" ]; then json=1; fi

# Repository root. fsmonitor and implicit bare repositories are off: both can run code that a
# hostile repository ships. A work tree that is not where .git lives (core.worktree) is refused.
root="$(git -c core.fsmonitor=false -c safe.bareRepository=explicit rev-parse --show-toplevel 2> /dev/null)" || root=""
if [ -z "$root" ] || ! cd "$root" 2> /dev/null || [ ! -e .git ]; then
  if [ "$json" -eq 1 ]; then printf '{}\n' 2> /dev/null; fi
  exit 0
fi

branch="$(git -c core.fsmonitor=false -c safe.bareRepository=explicit symbolic-ref --short -q HEAD 2> /dev/null)" || branch=""
branch_slug=""
if [ -n "$branch" ]; then
  branch_slug="$(dcb_hook_slug "$branch")"
else
  branch="(detached)"
fi

follow='[dcb] follow section 3 of AGENTS.md before acting.'
cap=$((4096 - ${#follow} - 2))

# Strip, then cut the plain text; with --json escape it afterwards, so a cut never splits a JSON
# escape.
body="$(dcb_hook_body 2> /dev/null | dcb_hook_strip | head -c "$cap" 2> /dev/null | dcb_hook_sanitize)"
if [ "$json" -eq 1 ]; then
  escaped="$(printf '%s\n%s\n' "$body" "$follow" | dcb_hook_json_escape)"
  printf '{"additional_context": "%s"}\n' "$escaped" 2> /dev/null
else
  printf '%s\n%s\n' "$body" "$follow" 2> /dev/null
fi
exit 0
