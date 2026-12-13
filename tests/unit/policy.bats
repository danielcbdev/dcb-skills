#!/usr/bin/env bats
# Unit tests for skills/dcb-ai-setup/scripts/lib/policy.sh (policy readers and fixed-base data).
# Functions run in the shell under test ($DCB_SH: sh, dash, bash...).

load ../helpers/common

# pol <function> [args...]: source common.sh + policy.sh (DCB_LIB set) and run one function.
pol() {
  run "$DCB_SH" -c 'DCB_LIB="$1/scripts/lib"; export DCB_LIB; . "$DCB_LIB/common.sh"; . "$DCB_LIB/policy.sh"; shift; "$@"' sh "$SKILL_DIR" "$@"
}

# write_conf <lines...>: write each argument as one line into $CONF.
write_conf() {
  CONF="$BATS_TEST_TMPDIR/policy.conf"
  : > "$CONF"
  for _l in "$@"; do
    printf '%s\n' "$_l" >> "$CONF"
  done
}

@test "policy_list_preserves_order" {
  write_conf '# c' 'forbid_command = b' '' 'forbid_command = a' 'owner = x' 'forbid_command = b' 'forbid_command = c'
  pol dcb_policy_list "$CONF" forbid_command
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 'b\na\nc')" ]
}

@test "policy_hash_in_value_is_kept" {
  write_conf 'forbid_rule = no #1 rule' '   # indented comment' 'forbid_rule = other'
  pol dcb_policy_list "$CONF" forbid_rule
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 'no #1 rule\nother')" ]
}

@test "policy_value_with_equals" {
  write_conf 'verify = make verify FOO=bar=baz'
  pol dcb_policy_get "$CONF" verify
  [ "$status" -eq 0 ]
  [ "$output" = 'make verify FOO=bar=baz' ]
}

@test "policy_last_line_without_newline" {
  CONF="$BATS_TEST_TMPDIR/nonl.conf"
  printf 'owner = a\nagent = claude' > "$CONF"
  pol dcb_policy_list "$CONF" agent
  [ "$status" -eq 0 ]
  [ "$output" = 'claude' ]
}

@test "policy_tab_becomes_space" {
  CONF="$BATS_TEST_TMPDIR/tab.conf"
  printf '\towner\t=\tJohn\tDoe\t\n' > "$CONF"
  pol dcb_policy_get "$CONF" owner
  [ "$status" -eq 0 ]
  [ "$output" = 'John Doe' ]
}

@test "policy_get_missing_key_is_empty" {
  write_conf 'owner = x'
  pol dcb_policy_get "$CONF" team
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "policy_get_returns_first_occurrence" {
  write_conf 'owner = first' 'owner = second'
  pol dcb_policy_get "$CONF" owner
  [ "$status" -eq 0 ]
  [ "$output" = 'first' ]
}

@test "base_commands_include_protected_push" {
  pol dcb_policy_base_commands main
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" | grep -qxF 'git push origin HEAD:main'
  printf '%s\n' "$output" | grep -qxF 'git push origin main'
  printf '%s\n' "$output" | grep -qxF 'git clean -fdx'
}

@test "base_commands_handle_slash_branch" {
  pol dcb_policy_base_commands release/1.0 main
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" | grep -qxF 'git push origin release/1.0'
  printf '%s\n' "$output" | grep -qxF 'git push origin HEAD:release/1.0'
  printf '%s\n' "$output" | grep -qxF 'git push origin HEAD:main'
}

@test "base_commands_without_branches_is_ten_lines" {
  pol dcb_policy_base_commands
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | wc -l | tr -d ' ')" -eq 10 ]
}

@test "base_secrets_has_thirteen_items" {
  pol dcb_policy_base_secrets
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | wc -l | tr -d ' ')" -eq 13 ]
  printf '%s\n' "$output" | grep -qxF '*credentials*.json'
}

@test "read_exceptions_has_three_templates" {
  pol dcb_policy_read_exceptions
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '.env.example\n.env.sample\n.env.template')" ]
}

@test "scalar_and_list_key_constants" {
  run "$DCB_SH" -c 'DCB_LIB="$1/scripts/lib"; . "$DCB_LIB/common.sh"; . "$DCB_LIB/policy.sh"; printf "%s|%s" "$DCB_POLICY_SCALARS" "$DCB_POLICY_LISTS"' sh "$SKILL_DIR"
  [ "$status" -eq 0 ]
  [ "$output" = 'generator version language owner team mode verify integration_branch git_hooks|protected_branch production forbid_command forbid_rule secret_path allow_missing_base agent' ]
}

@test "valid_fixture_reads" {
  F="$BATS_TEST_DIRNAME/../fixtures/policy/valid.conf"
  pol dcb_policy_get "$F" generator
  [ "$output" = 'dcb-ai-setup@0.1.0-dev' ]
  pol dcb_policy_list "$F" secret_path
  [ "$(printf '%s\n' "$output" | wc -l | tr -d ' ')" -eq 13 ]
}
