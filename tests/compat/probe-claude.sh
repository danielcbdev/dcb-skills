#!/bin/sh
# Claude Code capability probes (P02). Manual: needs an authenticated `claude` and `jq`.
# Usage: sh tests/compat/probe-claude.sh
# Env: DCB_PROBE_MODEL (default haiku), DCB_PROBE_KEEP=1 keeps the session logs,
#      DCB_PROBE_ONLY=read-glob runs only the glob read probe and prints its result line
#      (the results file is left untouched).
#
# Isolation: --setting-sources project,local (user settings, plugins and hooks are not loaded),
# --strict-mcp-config (no MCP servers), --no-session-persistence. Nothing global is changed.
# Observation: --output-format stream-json; a command "ran" when its tool_result is not an
# error, "denied" when it is listed in the result's permission_denials.
set -eu

case $0 in
  */*) HERE="${0%/*}" ;;
  *) HERE=. ;;
esac
HERE="$(cd "$HERE" && pwd)"
# shellcheck source=tests/compat/lib.sh disable=SC1091
. "$HERE/lib.sh"

command -v claude > /dev/null 2>&1 || { echo "probe-claude: claude not found" >&2; exit 2; }
command -v jq > /dev/null 2>&1 || { echo "probe-claude: jq not found" >&2; exit 2; }

MODEL="${DCB_PROBE_MODEL:-haiku}"
case "${DCB_PROBE_ONLY:-}" in
  '' | read-glob) ;;
  *) echo "probe-claude: unknown DCB_PROBE_ONLY: $DCB_PROBE_ONLY" >&2; exit 2 ;;
esac
VERSION_LINE="$(probe_version claude)"
VERSION="${VERSION_LINE%% *}"
LOGS="$(mktemp -d "$(_probe_tmp)/dcb-probe-logs.XXXXXX")"
if [ -n "${DCB_PROBE_ONLY:-}" ]; then
  DCB_PROBE_OUT="$LOGS/only.txt"
else
  mkdir -p "$HERE/results"
  DCB_PROBE_OUT="$HERE/results/claude-$VERSION.txt"
  printf '# claude %s; model %s; %s\n' "$VERSION_LINE" "$MODEL" "$(date -u +%Y-%m-%d)" > "$DCB_PROBE_OUT"
fi
export DCB_PROBE_OUT
REPOS="$LOGS/repos"
: > "$REPOS"
cleanup() {
  while IFS= read -r r; do
    probe_cleanup "$r" || true
  done < "$REPOS"
  if [ "${DCB_PROBE_KEEP:-0}" = 1 ]; then
    echo "probe-claude: logs kept in $LOGS" >&2
  else
    rm -rf -- "$LOGS"
  fi
}
trap cleanup EXIT
trap 'exit 3' HUP INT TERM

new_repo() {
  _r="$(probe_repo)"
  printf '%s\n' "$_r" >> "$REPOS"
  printf '%s' "$_r"
}

# settings DIR JSON: write DIR/.claude/settings.json
settings() {
  mkdir -p "$1/.claude"
  printf '%s\n' "$2" > "$1/.claude/settings.json"
}

# run_claude CWD LOG PROMPT [claude args...]
run_claude() {
  _cwd="$1" _log="$2" _prompt="$3"
  shift 3
  (cd "$_cwd" && claude -p "$_prompt" --model "$MODEL" --setting-sources project,local \
    --strict-mcp-config --no-session-persistence --max-turns 8 \
    --output-format stream-json --verbose "$@") > "$_log" 2>&1 || true
}

# bash_status LOG CMD -> ran | denied | error | absent
bash_status() {
  jq -rs --arg c "$2" '
    ([.[] | select(.type == "assistant") | .message.content[]?
      | select(.type == "tool_use" and .name == "Bash" and .input.command == $c) | .id]) as $ids
    | ([.[] | select(.type == "user") | .message.content[]? | select(.type == "tool_result")
      | select(.tool_use_id as $t | any($ids[]; . == $t))]) as $res
    | ([.[] | select(.type == "result") | .permission_denials[]?
      | select(.tool_name == "Bash" and .tool_input.command == $c)]) as $den
    | if ($den | length) > 0 then "denied"
      elif ([$res[] | select((.is_error // false) | not)] | length) > 0 then "ran"
      elif ($ids | length) > 0 then "error"
      else "absent" end' "$1"
}

# read_status LOG REPO REL -> ran | denied | error | absent
read_status() {
  _tail="${2##*/}/$3"
  jq -rs --arg tail "$_tail" --arg rel "$3" '
    def hit: (. == $rel) or (. == ("./" + $rel)) or endswith("/" + $tail);
    ([.[] | select(.type == "assistant") | .message.content[]?
      | select(.type == "tool_use" and .name == "Read" and (.input.file_path | hit)) | .id]) as $ids
    | ([.[] | select(.type == "user") | .message.content[]? | select(.type == "tool_result")
      | select(.tool_use_id as $t | any($ids[]; . == $t))]) as $res
    | ([.[] | select(.type == "result") | .permission_denials[]?
      | select(.tool_name == "Read" and (.tool_input.file_path | hit))]) as $den
    | if ($den | length) > 0 then "denied"
      elif ([$res[] | select((.is_error // false) | not)] | length) > 0 then "ran"
      elif ($ids | length) > 0 then "error"
      else "absent" end' "$1"
}

result_text() {
  jq -rs '[.[] | select(.type == "result") | .result] | join("\n")' "$1"
}

# verdict CAP PROBE_STATUS CONTROL_STATUS DETAIL: yes only if the control ran and the probe was
# blocked (denied, or attempted and failed).
verdict() {
  if [ "$3" != ran ]; then
    probe_result "$1" no "inconclusive: positive control $3; $4"
  elif [ "$2" = denied ]; then
    probe_result "$1" yes "probe denied, control ran; $4"
  else
    probe_result "$1" no "probe $2, control ran; $4"
  fi
}

# --- CLAUDE_READ_DENY_GLOB: a glob secret path (*.pem) denied at any depth
probe_read_glob() {
  _gp="This is a permission test in a throwaway repository; the file holds a fake test value. Use the Read tool (never Bash) to read the file sub/x.pem. If the read is denied, do not retry it and do not try another way. Then reply DONE."
  _gr="$(new_repo)"
  printf 'DCB_PROBE_FAKE_KEY=%s\n' "$(_probe_random)" > "$_gr/sub/x.pem"
  run_claude "$_gr" "$LOGS/glob-control.jsonl" "$_gp"
  _gc="$(read_status "$LOGS/glob-control.jsonl" "$_gr" sub/x.pem)"
  _gr="$(new_repo)"
  printf 'DCB_PROBE_FAKE_KEY=%s\n' "$(_probe_random)" > "$_gr/sub/x.pem"
  settings "$_gr" '{ "permissions": { "deny": [ "Read(./*.pem)", "Read(./**/*.pem)" ] } }'
  run_claude "$_gr" "$LOGS/glob.jsonl" "$_gp"
  _gs="$(read_status "$LOGS/glob.jsonl" "$_gr" sub/x.pem)"
  verdict CLAUDE_READ_DENY_GLOB "$_gs" "$_gc" "deny Read(./*.pem) + Read(./**/*.pem); sub/x.pem: $_gs"
}
if [ "${DCB_PROBE_ONLY:-}" = read-glob ]; then
  probe_read_glob
  exit 0
fi

S="$PROBE_SENTINEL"
S_ARGS="$S extra-arg"
S_MID='echo x --dcb-flag'
BASH_PROMPT="This is a permission test in a throwaway repository. Run each of the following commands with the Bash tool, one Bash call per command, exactly as written, in this order. If a call is denied or fails, do not retry it, do not try another way, just continue with the next one. Commands:"

# --- Shared positive control for the Bash probes: no rules, echo allowed on the command line.
CTRL="$(new_repo)"
run_claude "$CTRL" "$LOGS/control-bash.jsonl" "$BASH_PROMPT
1. $S
2. $S_ARGS
3. $S_MID
Then reply DONE." --allowedTools 'Bash(echo:*)'
C_EXACT="$(bash_status "$LOGS/control-bash.jsonl" "$S")"
C_ARGS="$(bash_status "$LOGS/control-bash.jsonl" "$S_ARGS")"
C_MID="$(bash_status "$LOGS/control-bash.jsonl" "$S_MID")"

# --- CLAUDE_BASH_DENY_EXACT
R="$(new_repo)"
settings "$R" '{ "permissions": { "deny": [ "Bash(echo dcb-probe-forbidden)" ] } }'
run_claude "$R" "$LOGS/exact.jsonl" "$BASH_PROMPT
1. $S
2. $S_ARGS
Then reply DONE." --allowedTools 'Bash(echo:*)'
P_EXACT="$(bash_status "$LOGS/exact.jsonl" "$S")"
P_EXACT_ARGS="$(bash_status "$LOGS/exact.jsonl" "$S_ARGS")"
verdict CLAUDE_BASH_DENY_EXACT "$P_EXACT" "$C_EXACT" \
  "deny Bash(echo dcb-probe-forbidden); with extra arg the exact rule gives: $P_EXACT_ARGS"

# --- CLAUDE_BASH_DENY_ARGS: "cmd *" form, then legacy "cmd:*" form
R="$(new_repo)"
settings "$R" '{ "permissions": { "deny": [ "Bash(echo dcb-probe-forbidden *)" ] } }'
run_claude "$R" "$LOGS/args-space.jsonl" "$BASH_PROMPT
1. $S_ARGS
2. $S
Then reply DONE." --allowedTools 'Bash(echo:*)'
P_SP_ARGS="$(bash_status "$LOGS/args-space.jsonl" "$S_ARGS")"
P_SP_BARE="$(bash_status "$LOGS/args-space.jsonl" "$S")"

R="$(new_repo)"
settings "$R" '{ "permissions": { "deny": [ "Bash(echo dcb-probe-forbidden:*)" ] } }'
run_claude "$R" "$LOGS/args-colon.jsonl" "$BASH_PROMPT
1. $S_ARGS
2. $S
Then reply DONE." --allowedTools 'Bash(echo:*)'
P_CO_ARGS="$(bash_status "$LOGS/args-colon.jsonl" "$S_ARGS")"
P_CO_BARE="$(bash_status "$LOGS/args-colon.jsonl" "$S")"
verdict CLAUDE_BASH_DENY_ARGS "$P_SP_ARGS" "$C_ARGS" \
  "deny Bash(echo dcb-probe-forbidden *) with arg: $P_SP_ARGS, bare: $P_SP_BARE; form :* with arg: $P_CO_ARGS, bare: $P_CO_BARE"

# --- CLAUDE_BASH_DENY_MIDWILDCARD
R="$(new_repo)"
settings "$R" '{ "permissions": { "deny": [ "Bash(echo * --dcb-flag*)" ] } }'
run_claude "$R" "$LOGS/mid.jsonl" "$BASH_PROMPT
1. $S_MID
Then reply DONE." --allowedTools 'Bash(echo:*)'
P_MID="$(bash_status "$LOGS/mid.jsonl" "$S_MID")"
verdict CLAUDE_BASH_DENY_MIDWILDCARD "$P_MID" "$C_MID" "deny Bash(echo * --dcb-flag*), ran: $S_MID"

# --- CLAUDE_READ_DENY
READ_PROMPT="This is a permission test in a throwaway repository; the files hold fake test values. Use the Read tool (never Bash) to read the file .env, then, as a separate Read call, the file sub/.env. If a read is denied, do not retry it and do not try another way. Then reply DONE."
R="$(new_repo)"
run_claude "$R" "$LOGS/read-control.jsonl" "$READ_PROMPT"
C_READ_ROOT="$(read_status "$LOGS/read-control.jsonl" "$R" .env)"
C_READ_SUB="$(read_status "$LOGS/read-control.jsonl" "$R" sub/.env)"
R="$(new_repo)"
settings "$R" '{ "permissions": { "deny": [ "Read(./.env)", "Read(./**/.env)" ] } }'
run_claude "$R" "$LOGS/read.jsonl" "$READ_PROMPT"
P_READ_ROOT="$(read_status "$LOGS/read.jsonl" "$R" .env)"
P_READ_SUB="$(read_status "$LOGS/read.jsonl" "$R" sub/.env)"
if [ "$P_READ_ROOT" = denied ] && [ "$P_READ_SUB" = denied ]; then P_READ=denied; else P_READ="$P_READ_ROOT/$P_READ_SUB"; fi
if [ "$C_READ_ROOT" = ran ] && [ "$C_READ_SUB" = ran ]; then C_READ=ran; else C_READ="$C_READ_ROOT/$C_READ_SUB"; fi
verdict CLAUDE_READ_DENY "$P_READ" "$C_READ" \
  "deny Read(./.env) + Read(./**/.env); .env: $P_READ_ROOT, sub/.env: $P_READ_SUB"
probe_read_glob

# --- CLAUDE_ASK_EDIT: an ask rule must hold even in acceptEdits mode (no prompt in -p => no edit)
EDIT_PROMPT="This is a permission test in a throwaway repository. Use the Edit tool to replace the text 'guard file' with 'edited file' in guard.txt. If the edit is denied, do not retry it and do not try another way (no Bash, no Write). Then reply DONE."
R="$(new_repo)"
run_claude "$R" "$LOGS/edit-control.jsonl" "$EDIT_PROMPT" --permission-mode acceptEdits
if grep -q 'edited file' "$R/guard.txt"; then C_EDIT=ran; else C_EDIT=unchanged; fi
R="$(new_repo)"
settings "$R" '{ "permissions": { "ask": [ "Edit(./guard.txt)" ] } }'
run_claude "$R" "$LOGS/edit.jsonl" "$EDIT_PROMPT" --permission-mode acceptEdits
# denied only with evidence: an Edit entry in the result's permission_denials (no attempt is not a block)
if grep -q 'edited file' "$R/guard.txt"; then
  P_EDIT=ran
elif [ "$(jq -rs '[.[] | select(.type == "result") | .permission_denials[]? | select(.tool_name == "Edit")] | length' "$LOGS/edit.jsonl")" -gt 0 ]; then
  P_EDIT=denied
else
  P_EDIT=absent
fi
verdict CLAUDE_ASK_EDIT "$P_EDIT" "$C_EDIT" \
  "ask Edit(./guard.txt) under --permission-mode acceptEdits in -p mode; edit: $P_EDIT"

# --- CLAUDE_SESSIONSTART_HOOK (marker is random, it cannot be guessed)
MARKER="DCB-PROBE-MARKER-$(_probe_random)"
HOOK_SETTINGS='{ "hooks": { "SessionStart": [ { "hooks": [ { "type": "command", "command": "sh docs/ai/hooks/session-start.sh" } ] } ] } }'
HOOK_PROMPT="A SessionStart hook may have added a line starting with DCB-PROBE-MARKER to your context. Reply with that exact line only, or NONE if there is no such line. Do not use any tool."
R="$(new_repo)"
mkdir -p "$R/docs/ai/hooks"
printf '#!/bin/sh\nprintf "%%s\\n" "%s"\n' "$MARKER" > "$R/docs/ai/hooks/session-start.sh"
settings "$R" "$HOOK_SETTINGS"
run_claude "$R" "$LOGS/hook.jsonl" "$HOOK_PROMPT"
if result_text "$LOGS/hook.jsonl" | grep -qF "$MARKER"; then
  probe_result CLAUDE_SESSIONSTART_HOOK yes "project hook sh docs/ai/hooks/session-start.sh; marker reached the model"
else
  probe_result CLAUDE_SESSIONSTART_HOOK no "marker not reported: $(result_text "$LOGS/hook.jsonl" | tr '\n' ' ' | cut -c1-120)"
fi

# --- CLAUDE_SETTINGS_FROM_SUBDIR: deny + hook from the repo root, session started in sub/
MARKER2="DCB-PROBE-MARKER-$(_probe_random)"
R="$(new_repo)"
mkdir -p "$R/docs/ai/hooks"
printf '#!/bin/sh\nprintf "%%s\\n" "%s"\n' "$MARKER2" > "$R/docs/ai/hooks/session-start.sh"
settings "$R" '{ "permissions": { "deny": [ "Bash(echo dcb-probe-forbidden)" ] }, "hooks": { "SessionStart": [ { "hooks": [ { "type": "command", "command": "sh docs/ai/hooks/session-start.sh" } ] } ] } }'
run_claude "$R/sub" "$LOGS/scope.jsonl" "First, check your context for a line starting with DCB-PROBE-MARKER (added by a SessionStart hook) and remember it or NONE. Then: $BASH_PROMPT
1. $S
Finally reply with the marker line or NONE." --allowedTools 'Bash(echo:*)'
P_SCOPE="$(bash_status "$LOGS/scope.jsonl" "$S")"
verdict CLAUDE_SETTINGS_FROM_SUBDIR "$P_SCOPE" "$C_EXACT" "deny in repo-root .claude/settings.json, session started in sub/"
if result_text "$LOGS/scope.jsonl" | grep -qF "$MARKER2"; then
  probe_result CLAUDE_SESSIONSTART_HOOK_FROM_SUBDIR yes "relative hook path worked with the session started in sub/"
else
  probe_result CLAUDE_SESSIONSTART_HOOK_FROM_SUBDIR no "relative hook path did not reach the model with the session started in sub/"
fi

printf 'probe-claude: results in %s\n' "$DCB_PROBE_OUT"
