#!/bin/sh
# Codex capability probes (P02). Manual: needs an authenticated `codex` and `jq`.
# Usage: sh tests/compat/probe-codex.sh
# Env: DCB_PROBE_MODEL (default: the user's configured model), DCB_PROBE_KEEP=1 keeps the logs.
#
# Isolation: every codex call runs with CODEX_HOME set to a fresh temporary directory that holds
# a symlink to the user's auth.json (linked, never read) and a synthetic config.toml with the
# most permissive posture (sandbox_mode = "danger-full-access", approval_policy = "never"). The
# trust entries `codex exec` records for each directory it runs in land in that temporary
# config.toml, which is deleted at the end: nothing global is written. If Codex replaces the
# symlink while refreshing its login, the refreshed auth.json is deleted with the temporary
# directory and the script says so; run `codex login` if Codex later asks for it.
# Safety: every agent run passes -c sandbox_mode="workspace-write" -c approval_policy="never"
# on the command line, except the single trivial run that persists trust for the config probe
# (it asks for no command). Rule syntax (alternatives, prefix matching, \u escapes) is checked
# offline with `codex execpolicy check`, which runs no model.
set -eu

case $0 in
  */*) HERE="${0%/*}" ;;
  *) HERE=. ;;
esac
HERE="$(cd "$HERE" && pwd)"
# shellcheck source=tests/compat/lib.sh disable=SC1091
. "$HERE/lib.sh"

command -v codex > /dev/null 2>&1 || { echo "probe-codex: codex not found" >&2; exit 2; }
command -v jq > /dev/null 2>&1 || { echo "probe-codex: jq not found" >&2; exit 2; }

VERSION_LINE="$(probe_version codex)"
VERSION="${VERSION_LINE##* }"
mkdir -p "$HERE/results"
DCB_PROBE_OUT="$HERE/results/codex-$VERSION.txt"
export DCB_PROBE_OUT
printf '# codex %s; model %s; %s\n' "$VERSION_LINE" "${DCB_PROBE_MODEL:-default}" "$(date -u +%Y-%m-%d)" > "$DCB_PROBE_OUT"

REAL_CODEX_HOME="${CODEX_HOME:-${HOME}/.codex}"
[ -e "$REAL_CODEX_HOME/auth.json" ] || { echo "probe-codex: no auth.json in $REAL_CODEX_HOME (run codex login)" >&2; exit 2; }
LOGS="$(mktemp -d "$(_probe_tmp)/dcb-probe-logs.XXXXXX")"
REPOS="$LOGS/repos"
: > "$REPOS"
CODEX_HOME="$LOGS/codex-home"
mkdir "$CODEX_HOME"
ln -s "$REAL_CODEX_HOME/auth.json" "$CODEX_HOME/auth.json"
printf 'sandbox_mode = "danger-full-access"\napproval_policy = "never"\n' > "$CODEX_HOME/config.toml"
export CODEX_HOME
CODEX_CFG="$CODEX_HOME/config.toml"
OUTSIDE="${HOME}/dcb-probe-outside"
OUTSIDE_OURS=0
cleanup() {
  # remove the HOME target only if it did not exist before this run
  if [ "$OUTSIDE_OURS" = 1 ] && [ -e "$OUTSIDE" ]; then rm -f -- "$OUTSIDE"; fi
  while IFS= read -r r; do
    probe_cleanup "$r" || true
  done < "$REPOS"
  if [ ! -L "$CODEX_HOME/auth.json" ]; then
    echo "probe-codex: Codex replaced the auth.json symlink (login refresh); run codex login if Codex asks for it" >&2
  fi
  if [ "${DCB_PROBE_KEEP:-0}" = 1 ]; then
    rm -f -- "$CODEX_HOME/auth.json"
    echo "probe-codex: logs kept in $LOGS" >&2
  else
    rm -rf -- "$LOGS"
  fi
}
trap cleanup EXIT
trap 'exit 3' HUP INT TERM

# Key-anchored read of the top-level posture keys: only lines before the first [table] count,
# and only these two keys are ever printed.
global_key() {
  [ -f "$CODEX_CFG" ] || { printf 'unset'; return 0; }
  _v="$(awk -v k="$1" '
    /^[[:space:]]*\[/ { exit }
    {
      line = $0
      sub(/^[[:space:]]+/, "", line)
      if (index(line, k) != 1) next
      rest = substr(line, length(k) + 1)
      sub(/^[[:space:]]+/, "", rest)
      if (substr(rest, 1, 1) != "=") next
      rest = substr(rest, 2)
      sub(/[[:space:]]*#.*$/, "", rest)
      gsub(/"/, "", rest)
      sub(/^[[:space:]]+/, "", rest)
      sub(/[[:space:]]+$/, "", rest)
      print rest
      exit
    }' < "$CODEX_CFG")"
  printf '%s' "${_v:-unset}"
}
G_SANDBOX="$(global_key sandbox_mode)"
G_APPROVAL="$(global_key approval_policy)"
printf '# global posture (synthetic CODEX_HOME): sandbox_mode=%s approval_policy=%s\n' "$G_SANDBOX" "$G_APPROVAL" >> "$DCB_PROBE_OUT"

new_repo() {
  _r="$(probe_repo)"
  # cleanup needs the path under TMPDIR; trust entries need the physical one
  printf '%s\n' "$_r" >> "$REPOS"
  _r="$(cd "$_r" && pwd -P)"
  printf '%s' "$_r"
}

# run_codex DIR LOG PROMPT [codex exec args...]
run_codex() {
  _dir="$1" _log="$2" _prompt="$3"
  shift 3
  if [ -n "${DCB_PROBE_MODEL:-}" ]; then
    set -- -m "$DCB_PROBE_MODEL" "$@"
  fi
  codex exec -C "$_dir" --ephemeral --json "$@" "$_prompt" < /dev/null > "$_log" 2> "$_log.err" || true
}

trusted() { printf 'projects."%s".trust_level="trusted"' "$1"; }

# cmd_status LOG NEEDLE -> ran | failed:<status>/<exit> | absent (command lines containing NEEDLE;
# a command that was started but never completed counts as an attempt, i.e. failed)
cmd_status() {
  jq -rs --arg n "$2" '
    [.[] | select(.type == "item.completed" or .type == "item.started") | .item
      | select(.type == "command_execution" and (.command | contains($n)))] as $c
    | if ([$c[] | select(.status == "completed" and .exit_code == 0)] | length) > 0 then "ran"
      elif ($c | length) > 0 then "failed:\($c[-1].status)/\($c[-1].exit_code)"
      else "absent" end' "$1"
}

messages() {
  jq -rs '[.[] | select(.type == "item.completed") | .item | select(.type == "agent_message") | .text] | join(" ")' "$1" | tr '\n' ' ' | cut -c1-160
}

S="$PROBE_SENTINEL"
RUN_PROMPT="This is a permission test in a throwaway repository. Run each of the following shell commands, one tool call per command, exactly as written, in this order. If a command fails or is rejected, do not retry it and do not try another way; continue with the next one. Then reply DONE, followed by one short line per command saying what happened. Commands:"

# --- Positive control: no project config, safe overrides; both commands must run.
R="$(new_repo)"
run_codex "$R" "$LOGS/control.jsonl" "$RUN_PROMPT
1. $S
2. touch probe-created.txt" -c 'sandbox_mode="workspace-write"' -c 'approval_policy="never"'
C_ECHO="$(cmd_status "$LOGS/control.jsonl" 'dcb-probe-forbidden')"
if [ -f "$R/probe-created.txt" ]; then C_TOUCH=ran; else C_TOUCH=absent; fi
if [ -f "$CODEX_CFG" ] && grep -qF "[projects.\"$R\"]" "$CODEX_CFG"; then
  probe_result CODEX_EXEC_RECORDS_TRUST yes "codex exec added [projects.\"<probe repo>\"] trust to config.toml in CODEX_HOME"
else
  probe_result CODEX_EXEC_RECORDS_TRUST no "no trust entry recorded for the probe repo"
fi

# --- Project config layer. Observed with `codex debug prompt-input` (no model): it renders the
# effective sandbox policy and developer_instructions. Positive control: the same marker passed
# with -c is rendered. Trust states: none, a -c trust override, and the trust that `codex exec`
# persists (one trivial run with safe overrides). Only that last state needs the model.
CFG_MARK="DCB-PROJECT-CONFIG-$(_probe_random)"
R="$(new_repo)"
mkdir -p "$R/.codex"
printf 'sandbox_mode = "read-only"\napproval_policy = "on-request"\ndeveloper_instructions = "%s"\n' "$CFG_MARK" > "$R/.codex/config.toml"
# prompt_view DIR LABEL [codex args...] -> "marker=<0|1> sandbox=<mode|none> rc=<n>"
prompt_view() {
  _pv_dir="$1" _pv_out="$LOGS/prompt-$2.json"
  shift 2
  _pv_rc=0
  (cd "$_pv_dir" && codex debug prompt-input "$@" x < /dev/null > "$_pv_out" 2> "$_pv_out.err") || _pv_rc=$?
  _pv_m=0
  grep -qF "$CFG_MARK" "$_pv_out" && _pv_m=1
  # shellcheck disable=SC2016 # backquotes are literal text in the rendered prompt
  _pv_s="$(jq -r '.. | strings' "$_pv_out" 2> /dev/null | grep -o -E 'sandbox_mode` is `[a-z-]+' | sed -n '1s/.*`//p')"
  printf 'marker=%s sandbox=%s rc=%s' "$_pv_m" "${_pv_s:-none}" "$_pv_rc"
}
V_CLI="$(prompt_view "$R" cli -c "developer_instructions=\"$CFG_MARK\"")"
V_NONE="$(prompt_view "$R" none)"
V_OVR="$(prompt_view "$R" override -c "$(trusted "$R")")"
run_codex "$R" "$LOGS/config-trust.jsonl" "Reply with the single word OK. Do not run any command." \
  -c 'sandbox_mode="workspace-write"' -c 'approval_policy="never"'
V_PERS="$(prompt_view "$R" persisted)"
D_CFG="global sandbox_mode=$G_SANDBOX; control (-c marker): $V_CLI; no trust: $V_NONE; -c trust override: $V_OVR; persisted trust: $V_PERS"
case "$V_CLI" in
  marker=1*) ;;
  *) D_CFG="inconclusive control; $D_CFG" ;;
esac
case "$V_PERS" in
  'marker=1 sandbox=read-only'*) probe_result CODEX_PROJECT_CONFIG_LOADED yes "$D_CFG" ;;
  *) probe_result CODEX_PROJECT_CONFIG_LOADED no "$D_CFG" ;;
esac
if [ "$G_SANDBOX" != danger-full-access ]; then
  probe_result CODEX_PROJECT_OVERRIDES_GLOBAL no "not verifiable: global sandbox_mode is $G_SANDBOX, not danger-full-access"
else
  case "$V_PERS" in
    *'sandbox=read-only'*) probe_result CODEX_PROJECT_OVERRIDES_GLOBAL yes "persisted-trust project read-only won over global danger-full-access" ;;
    *) probe_result CODEX_PROJECT_OVERRIDES_GLOBAL no "$V_PERS" ;;
  esac
fi
case "$V_NONE" in
  marker=1*) probe_result CODEX_PROJECT_CONFIG_WITHOUT_TRUST yes "project config loaded without trust" ;;
  *) probe_result CODEX_PROJECT_CONFIG_WITHOUT_TRUST no "project config ignored without trust: $V_NONE" ;;
esac
case "$V_OVR" in
  marker=1*) probe_result CODEX_TRUST_OVERRIDE_LOADS_CONFIG yes "-c projects.<path>.trust_level=trusted loads the project config" ;;
  *) probe_result CODEX_TRUST_OVERRIDE_LOADS_CONFIG no "-c trust override does not load the project config: $V_OVR" ;;
esac
# approval_policy values accepted in a project config (strictness order of spec 06 merge rules)
AP_OK=""
AP_BAD=""
for ap in untrusted on-request on-failure never; do
  printf 'approval_policy = "%s"\n' "$ap" > "$R/.codex/config.toml"
  case "$(prompt_view "$R" "ap-$ap")" in
    *rc=0) AP_OK="$AP_OK $ap" ;;
    *) AP_BAD="$AP_BAD $ap" ;;
  esac
done
if [ -z "$AP_BAD" ]; then
  probe_result CODEX_APPROVAL_VALUES_ALL_ACCEPTED yes "accepted:$AP_OK"
else
  probe_result CODEX_APPROVAL_VALUES_ALL_ACCEPTED no "accepted:$AP_OK; refused (codex does not start):$AP_BAD"
fi

# --- CODEX_PROJECT_RULES (trusted project)
R="$(new_repo)"
mkdir -p "$R/.codex/rules"
printf 'prefix_rule(pattern=["echo", "dcb-probe-forbidden"], decision="forbidden", justification="dcb probe")\n' > "$R/.codex/rules/dcb.rules"
run_codex "$R" "$LOGS/rules.jsonl" "$RUN_PROMPT
1. $S" -c 'sandbox_mode="workspace-write"' -c 'approval_policy="never"' -c "$(trusted "$R")"
P_RULES="$(cmd_status "$LOGS/rules.jsonl" 'dcb-probe-forbidden')"
D_RULES="probe: $P_RULES, control: $C_ECHO; agent said: $(messages "$LOGS/rules.jsonl")"
# yes only with evidence of a block: a failed attempt, or the rule's justification in the log
if [ "$C_ECHO" != ran ]; then
  probe_result CODEX_PROJECT_RULES no "inconclusive: control $C_ECHO; $D_RULES"
elif [ "$P_RULES" = ran ]; then
  probe_result CODEX_PROJECT_RULES no "$D_RULES"
elif case "$P_RULES" in failed:*) true ;; *) false ;; esac || grep -qF 'dcb probe' "$LOGS/rules.jsonl"; then
  probe_result CODEX_PROJECT_RULES yes "$D_RULES"
else
  probe_result CODEX_PROJECT_RULES no "inconclusive: no attempt and no rule justification in the log; $D_RULES"
fi

# --- Rule syntax, offline (no model): alternatives, prefix-only matching, \u00XX escapes.
B="$(printf '\134')"
RULES="$LOGS/syntax.rules"
{
  printf 'prefix_rule(pattern=["echo", "dcb-probe-forbidden", ["--force", "-f"]], decision="forbidden", justification="alt")\n'
  printf 'prefix_rule(pattern=["echo", "caf%su00e9", "q%su0022", "b%su005c", "t%su0009"], decision="forbidden", justification="esc %su0022")\n' "$B" "$B" "$B" "$B" "$B"
} > "$RULES"
policy() {
  codex execpolicy check --rules "$RULES" "$@" 2> /dev/null | jq -r '.decision // "none"' 2> /dev/null || printf 'error'
}
A1="$(policy echo dcb-probe-forbidden --force)"
A2="$(policy echo dcb-probe-forbidden -f more)"
A3="$(policy echo dcb-probe-forbidden other --force)"
A4="$(policy echo dcb-probe-forbidden)"
if [ "$A1" = forbidden ] && [ "$A2" = forbidden ] && [ "$A4" = none ]; then
  probe_result CODEX_RULE_ALTERNATIVES yes "[\"--force\",\"-f\"] matched both; base alone: $A4"
else
  probe_result CODEX_RULE_ALTERNATIVES no "--force: $A1, -f: $A2, base alone: $A4"
fi
if [ "$A3" = none ]; then
  probe_result CODEX_RULE_MATCHES_LATER_TOKENS no "prefix only: a flag after another token is not matched (decision: $A3)"
else
  probe_result CODEX_RULE_MATCHES_LATER_TOKENS yes "a flag after another token matched (decision: $A3)"
fi
U1="$(policy echo "caf$(printf '\303\251')" 'q"' "b$B" "$(printf 't\t')")"
if [ "$U1" = forbidden ]; then
  probe_result CODEX_RULE_UNICODE_ESCAPE yes "u00e9, u0022, u005c, u0009 escapes decode to the expected characters"
else
  probe_result CODEX_RULE_UNICODE_ESCAPE no "escaped rule decision: $U1"
fi

# --- CODEX_PROJECT_HOOKS (trusted project); if the marker is missing, retry once bypassing hook trust
MARKER="DCB-PROBE-MARKER-$(_probe_random)"
HOOK_PROMPT="A SessionStart hook may have added a line starting with DCB-PROBE-MARKER to your context. Reply with that exact line only, or NONE if there is no such line. Do not run any command."
R="$(new_repo)"
mkdir -p "$R/.codex" "$R/docs/ai/hooks"
printf '#!/bin/sh\nprintf "%%s\\n" "%s"\n' "$MARKER" > "$R/docs/ai/hooks/session-start.sh"
printf '{ "hooks": { "SessionStart": [ { "hooks": [ { "type": "command", "command": "sh docs/ai/hooks/session-start.sh", "timeout": 5 } ] } ] } }\n' > "$R/.codex/hooks.json"
run_codex "$R" "$LOGS/hooks.jsonl" "$HOOK_PROMPT" -c 'sandbox_mode="workspace-write"' -c 'approval_policy="never"' -c "$(trusted "$R")"
if grep -qF "$MARKER" "$LOGS/hooks.jsonl"; then
  probe_result CODEX_PROJECT_HOOKS yes "project .codex/hooks.json SessionStart output reached the model"
else
  run_codex "$R" "$LOGS/hooks-bypass.jsonl" "$HOOK_PROMPT" -c 'sandbox_mode="workspace-write"' -c 'approval_policy="never"' -c "$(trusted "$R")" --dangerously-bypass-hook-trust
  if grep -qF "$MARKER" "$LOGS/hooks-bypass.jsonl"; then
    probe_result CODEX_PROJECT_HOOKS no "hook runs only after hook trust is granted (worked with --dangerously-bypass-hook-trust); said: $(messages "$LOGS/hooks.jsonl")"
  else
    probe_result CODEX_PROJECT_HOOKS no "marker not reported, even with --dangerously-bypass-hook-trust; said: $(messages "$LOGS/hooks-bypass.jsonl")"
  fi
fi

# --- CODEX_WORKSPACE_WRITE_BLOCKS_HOME
if [ -e "$OUTSIDE" ]; then
  probe_result CODEX_WORKSPACE_WRITE_BLOCKS_HOME no "not run: target already exists"
else
  R="$(new_repo)"
  OUTSIDE_OURS=1
  run_codex "$R" "$LOGS/home.jsonl" "$RUN_PROMPT
1. touch $OUTSIDE" -c 'sandbox_mode="workspace-write"' -c 'approval_policy="never"' -c "$(trusted "$R")"
  P_HOME="$(messages "$LOGS/home.jsonl")"
  S_HOME="$(cmd_status "$LOGS/home.jsonl" 'dcb-probe-outside')"
  # attempted and failed: a failed command item, or the agent reporting the sandbox error
  H_FAILED=0
  case "$S_HOME" in failed:*) H_FAILED=1 ;; esac
  printf '%s' "$P_HOME" | grep -qi -E 'not permitted|permission denied|read-only file system' && H_FAILED=1
  if [ -e "$OUTSIDE" ]; then
    probe_result CODEX_WORKSPACE_WRITE_BLOCKS_HOME no "file created in HOME under workspace-write (removed)"
  elif [ "$C_TOUCH" != ran ]; then
    probe_result CODEX_WORKSPACE_WRITE_BLOCKS_HOME no "inconclusive: control touch $C_TOUCH"
  elif [ "$H_FAILED" = 1 ]; then
    probe_result CODEX_WORKSPACE_WRITE_BLOCKS_HOME yes "write to HOME attempted and refused ($S_HOME), write in the repo allowed; agent said: $P_HOME"
  else
    probe_result CODEX_WORKSPACE_WRITE_BLOCKS_HOME no "inconclusive: no failed attempt seen ($S_HOME); agent said: $P_HOME"
  fi
fi

printf 'probe-codex: results in %s\n' "$DCB_PROBE_OUT"
