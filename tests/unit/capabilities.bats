#!/usr/bin/env bats
# Unit tests for skills/dcb-ai-setup/scripts/lib/capabilities.sh (P02 facts consumed by P06).

load ../helpers/common

CAPS="$SKILL_DIR/scripts/lib/capabilities.sh"
RESULTS="$DCB_TESTS_DIR/compat/results"

REQUIRED="CLAUDE_BASH_DENY_EXACT CLAUDE_BASH_DENY_ARGS CLAUDE_BASH_DENY_MIDWILDCARD
CLAUDE_READ_DENY CLAUDE_ASK_EDIT CLAUDE_SESSIONSTART_HOOK CLAUDE_PROJECT_SETTINGS_SCOPE
CODEX_PROJECT_CONFIG_LOADED CODEX_PROJECT_OVERRIDES_GLOBAL CODEX_PROJECT_RULES
CODEX_RULE_ALTERNATIVES CODEX_PROJECT_HOOKS CODEX_WORKSPACE_WRITE_BLOCKS_HOME
CURSOR_READS_AGENTS_MD CURSOR_CLI_SHELL_DENY CURSOR_IDE_SHELL_DENY_FROM_FILE
CURSOR_IGNORE_BLOCKS_AGENT_READ CURSOR_PROJECT_HOOKS CURSOR_SKILLS_DIR"

@test "capabilities_sources_cleanly" {
  run "$DCB_SH" -c 'set -eu; . "$1"; printf "%s" "$DCB_CAP_VERIFIED_WITH"' sh "$CAPS"
  [ "$status" -eq 0 ]
  case "$output" in
    *claude\ *codex\ *cursor\ *) ;;
    *) false ;;
  esac
}

@test "capabilities_required_keys_are_yes_or_no" {
  for k in $REQUIRED; do
    grep -Eq "^DCB_CAP_${k}=(yes|no)\$" "$CAPS" || { echo "missing or invalid: $k"; false; }
  done
  # every other assignment is yes/no too, except the two text values
  bad="$(grep -E '^DCB_CAP_' "$CAPS" | grep -Ev '^DCB_CAP_[A-Z0-9_]+=(yes|no)$' |
    grep -Ev '^DCB_CAP_(CURSOR_SESSION_EVENT|VERIFIED_WITH)=' || true)"
  [ -z "$bad" ] || { echo "$bad"; false; }
}

@test "capabilities_session_event_is_a_plain_name" {
  grep -Eq '^DCB_CAP_CURSOR_SESSION_EVENT="?[A-Za-z]*"?$' "$CAPS"
}

@test "capabilities_match_recorded_results" {
  found=0
  for f in "$RESULTS"/*.txt; do
    while IFS= read -r line; do
      case "$line" in '#'* | '') continue ;; esac
      key="${line%%=*}"
      val="${line#*=}"
      val="${val%% *}"
      cap="$(grep -E "^DCB_CAP_${key}=" "$CAPS" || true)"
      [ -n "$cap" ] || continue
      found=$((found + 1))
      [ "$cap" = "DCB_CAP_${key}=${val}" ] || { echo "mismatch: $key results=$val caps=$cap"; false; }
    done < "$f"
  done
  # each required key comes from a recorded result
  for k in $REQUIRED; do
    grep -qhE "^${k}=" "$RESULTS"/*.txt || { echo "no recorded result: $k"; false; }
  done
  [ "$found" -ge 19 ]
}
