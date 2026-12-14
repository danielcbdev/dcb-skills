#!/bin/sh
# docs/ai/hooks/session-start.sh: prints the current work state at the start of an agent session.
# Managed by dcb-ai-setup; static, it needs no other dcb file and no policy.
#
# Usage: sh docs/ai/hooks/session-start.sh [--json]
#   Plain text (Claude Code), or with --json one line {"additional_context": "<text>"} (Cursor).
#
# Contract (spec 05, threat T12): reads only files inside docs/ai/ (never a symlink), never runs
# project code, no network, no writes, output capped at 4096 bytes, and it always exits 0 so it
# can never block a session. Outside a repository it prints nothing ({} with --json).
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
  printf '%s' "$1" | LC_ALL=C tr -c 'A-Za-z0-9._/-' '-' | LC_ALL=C sed -e 's#/#--#g'
}

# dcb_hook_next_step FILE: the text under "## Next step (exact)" up to the next line starting
# with "#": blank lines dropped, at most 20 lines, the first one prefixed with the label.
dcb_hook_next_step() {
  LC_ALL=C awk '
    { line = $0; sub(/\r$/, "", line); sub(/ +$/, "", line) }
    found == 0 { if (line ~ /^## +Next step \(exact\)$/) found = 1; next }
    line ~ /^#/ { exit }
    line ~ /^ *$/ { next }
    { n++; if (n > 20) exit; printf "%s%s\n", (n == 1 ? "[dcb] next step: " : ""), line }
  ' < "$1"
}

# dcb_hook_status FILE: the table rows (lines starting with "|"), at most 40.
dcb_hook_status() {
  LC_ALL=C awk '
    { line = $0; sub(/\r$/, "", line) }
    line ~ /^\|/ { n++; if (n > 40) exit; print line }
  ' < "$1"
}

# dcb_hook_json_escape: stdin lines -> one JSON string body (no quotes): \ and " escaped, newline
# as \n, tab as \t, CR as \r, every other control byte as \u00XX.
dcb_hook_json_escape() {
  LC_ALL=C awk '
    BEGIN { ctl = ""; for (i = 1; i < 32; i++) ctl = ctl sprintf("%c", i) }
    {
      out = ""
      n = length($0)
      for (k = 1; k <= n; k++) {
        c = substr($0, k, 1)
        if (c == "\\") out = out "\\\\"
        else if (c == "\"") out = out "\\\""
        else {
          j = index(ctl, c)
          if (j == 0) out = out c
          else if (j == 9) out = out "\\t"
          else if (j == 13) out = out "\\r"
          else out = out sprintf("\\u%04x", j)
        }
      }
      printf "%s%s", (NR > 1 ? "\\n" : ""), out
    }
  '
}

# dcb_hook_text: the plain-text report (before the size cap). Runs in the repository root.
dcb_hook_text() {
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
  printf '[dcb] follow "Every session" in AGENTS.md.\n'
}

json=0
if [ "${1:-}" = "--json" ]; then json=1; fi

# Repository root. fsmonitor and implicit bare repositories are off: both can run code that a
# hostile repository ships.
root="$(git -c core.fsmonitor=false -c safe.bareRepository=explicit rev-parse --show-toplevel 2> /dev/null)" || root=""
if [ -z "$root" ] || ! cd "$root" 2> /dev/null; then
  if [ "$json" -eq 1 ]; then printf '{}\n'; fi
  exit 0
fi

branch="$(git -c core.fsmonitor=false -c safe.bareRepository=explicit symbolic-ref --short -q HEAD 2> /dev/null)" || branch=""
branch_slug=""
if [ -n "$branch" ]; then
  branch_slug="$(dcb_hook_slug "$branch")"
else
  branch="(detached)"
fi

if [ "$json" -eq 1 ]; then
  # Cut the plain text first, then escape it, so a cut never splits a JSON escape.
  text="$(dcb_hook_text 2> /dev/null | head -c 4096 2> /dev/null)"
  escaped="$(printf '%s\n' "$text" | dcb_hook_json_escape 2> /dev/null)"
  printf '{"additional_context": "%s"}\n' "$escaped"
else
  dcb_hook_text 2> /dev/null | head -c 4096 2> /dev/null
fi
exit 0
