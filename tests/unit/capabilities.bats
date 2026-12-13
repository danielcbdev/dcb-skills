#!/usr/bin/env bats
# Unit tests for skills/dcb-ai-setup/scripts/lib/capabilities.sh (P02 facts consumed by P06).

load ../helpers/common

CAPS="$SKILL_DIR/scripts/lib/capabilities.sh"
RESULTS="$DCB_TESTS_DIR/compat/results"

# Keys that must be present (file gates and facts).
REQUIRED="CLAUDE_BASH_DENY_EXACT CLAUDE_BASH_DENY_ARGS CLAUDE_BASH_DENY_MIDWILDCARD
CLAUDE_READ_DENY CLAUDE_ASK_EDIT CLAUDE_SESSIONSTART_HOOK
CODEX_PROJECT_CONFIG_LOADED CODEX_PROJECT_RULES CODEX_PROJECT_HOOKS
CURSOR_CLI_SHELL_DENY CURSOR_IGNORE_BLOCKS_AGENT_READ CURSOR_PROJECT_HOOKS
CLAUDE_READ_DENY_GLOB CLAUDE_SETTINGS_FROM_SUBDIR
CODEX_PROJECT_CONFIG_WITHOUT_TRUST CODEX_PROJECT_OVERRIDES_GLOBAL CODEX_APPROVAL_VALUES_ALL_ACCEPTED
CODEX_RULE_ALTERNATIVES CODEX_RULE_MATCHES_LATER_TOKENS CODEX_RULE_UNICODE_ESCAPE
CODEX_WORKSPACE_WRITE_BLOCKS_HOME
CURSOR_READS_AGENTS_MD CURSOR_IDE_SHELL_DENY_FROM_FILE CURSOR_IGNORE_GLOB CURSOR_SKILLS_DIR"

# Recorded results that capabilities.sh deliberately does not carry.
RESULTS_ONLY="CLAUDE_SESSIONSTART_HOOK_FROM_SUBDIR CODEX_EXEC_RECORDS_TRUST CODEX_TRUST_OVERRIDE_LOADS_CONFIG"

# Metadata assignments: not yes/no and not backed by a single result line.
METADATA="VERIFIED_WITH UNVERIFIED CURSOR_SESSION_EVENT"

in_list() {
  for _w in $2; do [ "$_w" = "$1" ] && return 0; done
  return 1
}

# results files named by DCB_CAP_VERIFIED_WITH ("claude 2.1.325; codex 0.167.0; ...")
verified_files() {
  "$DCB_SH" -c '. "$1"; printf "%s\n" "$DCB_CAP_VERIFIED_WITH"' sh "$CAPS" | tr ';' '\n' |
    while read -r agent version; do
      [ -n "$agent" ] && printf '%s/%s-%s.txt\n' "$RESULTS" "$agent" "$version"
    done
}

cap_keys() {
  sed -n 's/^DCB_CAP_\([A-Z0-9_]*\)=.*/\1/p' "$CAPS"
}

@test "capabilities_sources_cleanly" {
  run "$DCB_SH" -c 'set -eu; . "$1"; printf "%s" "$DCB_CAP_VERIFIED_WITH"' sh "$CAPS"
  [ "$status" -eq 0 ]
  case "$output" in
    *claude\ *codex\ *cursor\ *) ;;
    *) false ;;
  esac
}

@test "capabilities_has_gate_and_fact_sections" {
  gates="$(grep -n '^# --- File gates' "$CAPS" | cut -d: -f1)"
  facts="$(grep -n '^# --- Facts' "$CAPS" | cut -d: -f1)"
  [ -n "$gates" ] && [ -n "$facts" ] && [ "$gates" -lt "$facts" ]
  # facts never gate a file: every key named in the facts section is a fact key
  for k in CLAUDE_SETTINGS_FROM_SUBDIR CODEX_PROJECT_CONFIG_WITHOUT_TRUST CODEX_APPROVAL_VALUES_ALL_ACCEPTED \
    CURSOR_IDE_SHELL_DENY_FROM_FILE CODEX_RULE_MATCHES_LATER_TOKENS; do
    line="$(grep -n "^DCB_CAP_${k}=" "$CAPS" | cut -d: -f1)"
    [ -n "$line" ] && [ "$line" -gt "$facts" ] || { echo "not in facts: $k"; false; }
  done
}

@test "capabilities_required_keys_are_yes_or_no" {
  for k in $REQUIRED; do
    grep -Eq "^DCB_CAP_${k}=(yes|no)\$" "$CAPS" || { echo "missing or invalid: $k"; false; }
  done
  for k in $(cap_keys); do
    in_list "$k" "$METADATA" && continue
    grep -Eq "^DCB_CAP_${k}=(yes|no)\$" "$CAPS" || { echo "not yes/no: $k"; false; }
  done
}

@test "capabilities_session_event_is_a_plain_name" {
  grep -Eq '^DCB_CAP_CURSOR_SESSION_EVENT="?[A-Za-z]*"?$' "$CAPS"
}

@test "capabilities_unverified_keys_are_no" {
  run "$DCB_SH" -c '. "$1"; printf "%s" "$DCB_CAP_UNVERIFIED"' sh "$CAPS"
  [ "$status" -eq 0 ]
  [ -n "$output" ]
  for k in $output; do
    grep -q "^DCB_CAP_${k}=no\$" "$CAPS" || { echo "unverified key not no: $k"; false; }
  done
}

@test "capabilities_match_recorded_results" {
  files="$(verified_files)"
  [ "$(printf '%s\n' "$files" | grep -c .)" -eq 3 ]
  for f in $files; do
    [ -f "$f" ] || { echo "missing results file: $f"; false; }
  done
  # every recorded line is carried by capabilities.sh with the same value, or allowlisted
  for f in $files; do
    while IFS= read -r line; do
      case "$line" in '#'* | '') continue ;; esac
      key="${line%%=*}"
      val="${line#*=}"
      val="${val%% *}"
      if grep -q "^DCB_CAP_${key}=" "$CAPS"; then
        grep -q "^DCB_CAP_${key}=${val}\$" "$CAPS" || { echo "mismatch: $key results=$val"; false; }
      else
        in_list "$key" "$RESULTS_ONLY" || { echo "result not in capabilities.sh nor allowlisted: $key"; false; }
      fi
    done < "$f"
  done
  # every capability (except metadata) has a recorded result in a verified file
  for k in $(cap_keys); do
    in_list "$k" "$METADATA" && continue
    # shellcheck disable=SC2086 # word splitting of the file list is intended
    grep -qhE "^${k}=" $files || { echo "no recorded result: $k"; false; }
  done
}

@test "capabilities_every_no_has_a_gap_line" {
  ref="$SKILL_DIR/references/agents.md"
  for k in $(sed -n 's/^DCB_CAP_\([A-Z0-9_]*\)=no$/\1/p' "$CAPS"); do
    grep -Eq "^- \`${k}=no\`: \"" "$ref" || { echo "no verbatim gap line for: $k"; false; }
  done
}
