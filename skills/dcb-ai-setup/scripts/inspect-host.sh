#!/bin/sh
# inspect-host.sh
#
# Reports facts about the user's machine as "key=value" lines: which agents are installed, the
# agents' global security posture and which cloud/CLI credentials exist. The skill turns the
# warnings into advice about what only the user can fix. Takes no arguments.
#
# Output keys, in this order (list keys repeat, sorted; empty lists print nothing):
#   host.os                 macos|linux|windows|unknown
#   host.agent*             claude|codex|cursor: ~/.claude, ~/.codex ($CODEX_HOME when set) or
#                           ~/.cursor exists
#   host.agent_version*     "<agent> <first line of --version>": only claude, codex and cursor,
#                           only when the binary is on PATH
#   host.credential*        ids from data/host-credentials.txt whose file or directory exists
#   host.posture*           codex.approval_policy=V, codex.sandbox_mode=V, claude.defaultMode=V,
#                           claude.bypassPermissions=present, cursor.approvalMode=V
#   warning*                "<high|medium|info> <id> <one-line message>"
#
# Exit: 0 even with no agent or credential; 1 with "dcb: error: ..." on stderr when HOME is unset
# or the data file is missing. Environment: HOME (required), APPDATA, CODEX_HOME, DCB_UNAME
# (tests), PATH (reduced to its absolute entries by lib/common.sh).
#
# Known limits: the top-level Codex "profile" key is not followed (spec limit); multi-line
# strings and arrays in config.toml are not parsed; `cursor --version` may report the IDE
# launcher rather than the agent CLI; a posture file that cannot be read gives
# "warning=info config-unreadable <file>".
#
# Security properties (spec 07 T2: secret leak; no network; no writes):
#   - Credential files are checked by existence only ([ -e ] or [ -L ]) and are never opened.
#   - Config files are read only through stdin, with key-anchored greps and awk: Codex
#     config.toml (top-level keys only: lines before the first "[" line, so a profile or an
#     [mcp_servers.*.env] table is never reached), ~/.claude/settings.json and
#     ~/.cursor/cli-config.json. Only a value made of [A-Za-z-] is printed, never a line.
#   - Every output line is "key=" plus a value filtered to printable ASCII, so no file content or
#     environment value can inject a line.
#   - The only programs started are `claude --version`, `codex --version` and `cursor --version`,
#     and only when found on PATH, with stdin from /dev/null and stderr discarded. Accepted
#     risk: there is no portable timeout utility, so a binary that hangs on --version hangs
#     this script. The first line is kept, filtered to printable ASCII, at most 80 characters.
#   - Nothing is written anywhere.
# PATH: the prologue below uses shell builtins only, so no external command runs before
# lib/common.sh sanitizes PATH (dcb_safe_path); never add one before the source line.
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

LC_ALL=C
export LC_ALL

data_file="$script_dir/data/host-credentials.txt"
[ -f "$data_file" ] || dcb_die "missing data file: $data_file"
[ -n "${HOME:-}" ] || dcb_die "HOME is not set"

# clean TEXT: keep printable ASCII only (this also drops every newline).
clean() {
  printf '%s' "$1" | LC_ALL=C tr -cd '\040-\176'
}

# emit KEY VALUE: print one fact line, value filtered.
emit() {
  printf '%s=%s\n' "$1" "$(clean "$2")"
}

# json_value FILE KEY: print the [A-Za-z-] value of "KEY": "value" (first match), or nothing.
json_value() {
  [ -f "$1" ] && [ -r "$1" ] || return 0
  grep -o -E "\"$2\"[[:space:]]*:[[:space:]]*\"[A-Za-z-]+\"" < "$1" | sed -n 1p |
    sed -e 's/^.*:[[:space:]]*"//' -e 's/"$//' || true
}

# codex_value FILE KEY: print the value of a top-level KEY in a Codex config.toml, or nothing.
# Only lines before the first line whose first non-blank character is "[" are considered, and
# only a value made of [A-Za-z-] (optionally quoted, optional trailing comment) is accepted.
codex_value() {
  [ -f "$1" ] && [ -r "$1" ] || return 0
  awk -v want="$2" -v sq="'" '
    BEGIN {
      q = "[\"" sq "]?"
      perm = (want == "approval_policy") ? "never" : "danger-full-access"
    }
    /^[[:space:]]*\[/ { exit }
    {
      re = "^[[:space:]]*" q "(approval_policy|sandbox_mode)" q "[[:space:]]*=[[:space:]]*" q "[A-Za-z-]+" q "[[:space:]]*(#.*)?$"
      if (match($0, re)) {
        key = $0
        sub(/^[[:space:]]*/, "", key)
        sub(/[[:space:]]*=.*$/, "", key)
        gsub(q, "", key)
        val = $0
        sub(/^[^=]*=[[:space:]]*/, "", val)
        sub(/[[:space:]]*(#.*)?$/, "", val)
        gsub(q, "", val)
        if (key == want) {
          if (first == "") first = val
          if (val == perm) found = val
        }
      }
    }
    END {
      if (found != "") print found
      else if (first != "") print first
    }' < "$1" || true
}

os="$(dcb_os)"
emit host.os "$os"

# --- Agents.
codex_dir="${CODEX_HOME:-$HOME/.codex}"
claude_settings="$HOME/.claude/settings.json"
cursor_config="$HOME/.cursor/cli-config.json"
codex_config="$codex_dir/config.toml"

if [ -e "$HOME/.claude" ]; then emit host.agent claude; fi
if [ -e "$codex_dir" ]; then emit host.agent codex; fi
if [ -e "$HOME/.cursor" ]; then emit host.agent cursor; fi

for bin in claude codex cursor; do
  if dcb_has_cmd "$bin"; then
    ver="$(cd / && "$bin" --version < /dev/null 2> /dev/null | sed -n 1p)" || ver=""
    ver="$(clean "$ver" | cut -c1-80)"
    if [ -n "$ver" ]; then emit host.agent_version "$bin $ver"; fi
  fi
done

# --- Credentials (existence only; the file is never opened).
found=""
while read -r id cos cpath; do
  case "$id" in '' | '#'*) continue ;; esac
  [ -n "$cpath" ] || continue
  if [ "$cos" != any ] && [ "$cos" != "$os" ]; then
    continue
  fi
  case "$cpath" in
    APPDATA/*)
      [ -n "${APPDATA:-}" ] || continue
      full="$APPDATA/${cpath#APPDATA/}"
      ;;
    *) full="$HOME/$cpath" ;;
  esac
  if [ -e "$full" ] || [ -L "$full" ]; then
    found="$found$id
"
  fi
done < "$data_file"
creds="$(printf '%s' "$found" | sort -u)"
if [ -n "$creds" ]; then
  while IFS= read -r id; do
    if [ -n "$id" ]; then emit host.credential "$id"; fi
  done << EOF
$creds
EOF
fi

# --- Posture.
cx_approval="$(codex_value "$codex_config" approval_policy)"
cx_sandbox="$(codex_value "$codex_config" sandbox_mode)"
cl_mode="$(json_value "$claude_settings" defaultMode)"
cu_mode="$(json_value "$cursor_config" approvalMode)"
cl_bypass=0
if [ -f "$claude_settings" ] && [ -r "$claude_settings" ]; then
  cnt="$(grep -c -F '"bypassPermissions"' < "$claude_settings")" || cnt=0
  if [ "${cnt:-0}" -gt 0 ] 2> /dev/null; then cl_bypass=1; fi
fi
if [ "$cl_mode" = bypassPermissions ]; then cl_bypass=1; fi

if [ -n "$cx_approval" ]; then emit host.posture "codex.approval_policy=$cx_approval"; fi
if [ -n "$cx_sandbox" ]; then emit host.posture "codex.sandbox_mode=$cx_sandbox"; fi
if [ -n "$cl_mode" ]; then emit host.posture "claude.defaultMode=$cl_mode"; fi
if [ "$cl_bypass" -eq 1 ]; then emit host.posture "claude.bypassPermissions=present"; fi
if [ -n "$cu_mode" ]; then emit host.posture "cursor.approvalMode=$cu_mode"; fi

# --- Warnings: credentials (sorted by id), then Codex, then Claude.
if [ -n "$creds" ]; then
  while IFS= read -r id; do
    [ -n "$id" ] || continue
    case "$id" in
      gcloud-adc | aws | firebase-cli | kube | azure) sev=high ;;
      *) sev=medium ;;
    esac
    emit warning "$sev credential-$id credentials for $id exist on this machine: an agent running as you can use them, so only you can limit what it reaches"
  done << EOF
$creds
EOF
fi

cx_never=0
cx_full=0
if [ "$cx_approval" = never ]; then cx_never=1; fi
if [ "$cx_sandbox" = danger-full-access ]; then cx_full=1; fi
if [ "$cx_never" -eq 1 ] && [ "$cx_full" -eq 1 ]; then
  emit warning "high codex-unrestricted global Codex config sets approval_policy=never and sandbox_mode=danger-full-access: until you trust the project in Codex its project config is ignored and this global posture applies, so trust the project in Codex or tighten the global config"
elif [ "$cx_never" -eq 1 ] || [ "$cx_full" -eq 1 ]; then
  emit warning "medium codex-permissive global Codex config sets a permissive value (approval_policy=never or sandbox_mode=danger-full-access): until you trust the project in Codex this global posture applies, so review it"
fi

if [ "$cl_bypass" -eq 1 ]; then
  emit warning "high claude-bypass Claude settings use bypassPermissions: permission prompts and deny rules may be skipped, so only you can remove it from your global settings"
fi

# --- Posture files that exist but cannot be read: say so, never with content.
for f in "$codex_config" "$claude_settings" "$cursor_config"; do
  if [ -f "$f" ] && [ ! -r "$f" ]; then
    rel="${f#"$HOME"/}"
    if [ "$rel" = "$f" ]; then rel="${f##*/}"; fi
    emit warning "info config-unreadable $rel"
  fi
done
exit 0
