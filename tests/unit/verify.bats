#!/usr/bin/env bats

load ../helpers/common

setup() {
  make_repo empty
  copy_skill_tree
  STAGE="$BATS_TEST_TMPDIR/stage dir"
  POLICY=docs/ai/policy.conf
  CLAUDE=.claude/settings.json
  CODEX=.codex/config.toml
  RULES=.codex/rules/dcb.rules
  mkdir -p "$STAGE/docs/ai"
  cp "$BATS_TEST_DIRNAME/../fixtures/policy/valid.conf" "$STAGE/$POLICY"
  printf 'managed %s\n' "$POLICY" > "$STAGE/.dcb-manifest"
  stage_artifact AGENTS.md '# Project'
}

stage_artifact() {
  mkdir -p "$(dirname "$STAGE/$1")"
  printf '%s\n' "$2" > "$STAGE/$1"
  printf '%s %s\n' "${3:-managed}" "$1" >> "$STAGE/.dcb-manifest"
}

original() {
  mkdir -p "$(dirname "$REPO/$1")"
  printf '%s\n' "$2" > "$REPO/$1"
}

apply_stage() {
  run_script_copy apply.sh "$STAGE" "$REPO" "$@"
  [ "$status" -eq 0 ]
}

merge_artifact() {
  [ -f "$REPO/$1.dcb-new" ]
  original "$1" "$2"
  rm "$REPO/$1.dcb-new"
}

verify() {
  run_script_copy verify.sh "$REPO" "$STAGE"
}

result() {
  printf '%s\n' "$output" | grep -Eq "^$1 $2 .+$"
}

json_stage() {
  stage_artifact "$CLAUDE" '{"permissions":{"deny":["Bash(generated)","Read(./mock)"],"ask":["Write(./mock)"]}}'
}

codex_stage() {
  stage_artifact "$CODEX" 'approval_policy = "on-request"
sandbox_mode = "workspace-write"
[sandbox_workspace_write]
network_access = false'
}

no_parsers() {
  local dir="$BATS_TEST_TMPDIR/verify tools" bin program shell
  mkdir "$dir"
  shell="$(command -v "$DCB_SH")"
  for program in awk cat cmp dd find git grep mktemp od rm sed sort tr uname wc; do
    bin="$(command -v "$program")"
    printf '#!%s\nexec "%s" "$@"\n' "$shell" "$bin" > "$dir/$program"
    chmod +x "$dir/$program"
  done
  PATH="$dir" run "$shell" "$SKILL_COPY/scripts/verify.sh" "$REPO" "$STAGE"
}

@test "verify_ok_on_fresh_apply" {
  json_stage
  codex_stage
  apply_stage
  verify
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 12 ]
  result ok inside_root
  result ok generated_present
}

@test "verify_accepts_the_real_staged_manifest_after_apply" {
  cd "$REPO"
  STAGE="$(TMPDIR="$BATS_TEST_TMPDIR" "$DCB_SH" "$SKILL_COPY/scripts/stage.sh" "$STAGE/$POLICY")"
  apply_stage
  verify
  [ "$status" -eq 0 ]
  [ "${#lines[@]}" -eq 12 ]
}

@test "verify_ok_when_order_changes" {
  json_stage
  original "$CLAUDE" '{"permissions":{"deny":["Bash(user)"]}}'
  apply_stage
  merge_artifact "$CLAUDE" '{ "permissions": { "ask": ["Write(./mock)"], "deny": ["Read(./mock)", "Bash(user)", "Bash(generated)"] } }'
  verify
  [ "$status" -eq 0 ]
}

@test "verify_rejects_leftover_dcb_new" {
  apply_stage
  mkdir -p "$REPO/.git/nested dir" "$REPO/nested dir"
  : > "$REPO/.git/nested dir/ignored.dcb-new"
  verify
  [ "$status" -eq 0 ]
  : > "$REPO/nested dir/remaining.dcb-new"
  verify
  [ "$status" -eq 1 ]
  result fail no_leftovers
}

@test "verify_rejects_removed_deny" {
  json_stage
  original "$CLAUDE" '{"permissions":{"deny":["Bash(user)"]}}'
  apply_stage
  merge_artifact "$CLAUDE" "$(cat "$STAGE/$CLAUDE")"
  verify
  [ "$status" -eq 1 ]
  result fail nothing_removed
}

@test "verify_rejects_new_allow" {
  json_stage
  apply_stage
  original "$CLAUDE" '{"permissions":{"allow":["Bash(rm *)"],"deny":["Bash(generated)","Read(./mock)"],"ask":["Write(./mock)"]}}'
  verify
  [ "$status" -eq 1 ]
  result fail no_new_permissions
}

@test "verify_rejects_permission_entries_outside_scoped_source_union" {
  json_stage
  apply_stage
  original "$CLAUDE" '{"permissions":{"deny":["Bash(generated)","Read(./mock)","Read(extra)","Write(./mock)"],"ask":["Write(./mock)"]}}'
  verify
  [ "$status" -eq 1 ]
  result fail no_new_permissions
}

@test "verify_rejects_new_json_settings_outside_sources" {
  json_stage
  apply_stage
  original "$CLAUDE" '{"sandbox":{"enabled":false},"permissions":{"deny":["Bash(generated)","Read(./mock)"],"ask":["Write(./mock)"]}}'
  verify
  [ "$status" -eq 1 ]
  result fail no_new_permissions
}

@test "verify_rejects_new_deny_and_hook_duplicates" {
  json_stage
  stage_artifact .cursor/hooks.json '{"version":1,"hooks":{"sessionStart":[{"command":"example"}]}}'
  apply_stage
  original "$CLAUDE" '{"permissions":{"deny":["Bash(generated)","Read(./mock)","Read(./mock)"],"ask":["Write(./mock)"]}}'
  verify
  [ "$status" -eq 1 ]
  result fail no_new_permissions
  original "$CLAUDE" "$(cat "$STAGE/$CLAUDE")"
  original .cursor/hooks.json '{"version":1,"hooks":{"sessionStart":[{"command":"example"},{"command":"example"}]}}'
  verify
  [ "$status" -eq 1 ]
  result fail no_new_permissions
}

@test "verify_preserves_existing_multiplicity_and_adds_generated_rules_once" {
  json_stage
  original "$CLAUDE" '{"permissions":{"deny":["Read(./mock)","Bash(user)","Read(./mock)"],"allow":["Read(user)","Read(user)"]}}'
  apply_stage
  merge_artifact "$CLAUDE" '{"permissions":{"ask":["Write(./mock)"],"allow":["Read(user)","Read(user)"],"deny":["Read(./mock)","Bash(generated)","Read(./mock)","Bash(user)"]}}'
  verify
  [ "$status" -eq 0 ]
  original "$CLAUDE" '{"permissions":{"ask":["Write(./mock)"],"allow":["Read(user)","Read(user)"],"deny":["Read(./mock)","Bash(generated)","Bash(user)"]}}'
  verify
  [ "$status" -eq 1 ]
  result fail nothing_removed
}

@test "verify_rejects_moved_deny_and_new_allow_of_same_rule" {
  json_stage
  original "$CLAUDE" '{"permissions":{"deny":["Bash(user)"]}}'
  apply_stage
  merge_artifact "$CLAUDE" '{"permissions":{"allow":["Bash(user)"],"deny":["Bash(generated)","Read(./mock)"],"ask":["Write(./mock)"]},"deny":["Bash(user)"]}'
  verify
  [ "$status" -eq 1 ]
  result fail nothing_removed
  result fail no_new_permissions
}

@test "verify_retains_bare_and_extended_tools_in_their_original_scope" {
  json_stage
  original "$CLAUDE" '{"permissions":{"deny":["Task","mcp__service__tool"],"ask":["NotebookEdit(user)"],"allow":["WebSearch"]}}'
  apply_stage
  merge_artifact "$CLAUDE" '{"permissions":{"allow":["WebSearch"],"ask":["NotebookEdit(user)","Write(./mock)"],"deny":["mcp__service__tool","Read(./mock)","Bash(generated)","Task"]}}'
  verify
  [ "$status" -eq 0 ]
  original "$CLAUDE" '{"permissions":{"allow":["WebSearch"],"ask":["Write(./mock)"],"deny":["Read(./mock)","Bash(generated)"]}}'
  verify
  [ "$status" -eq 1 ]
  result fail nothing_removed
}

@test "verify_rejects_removal_of_existing_claude_sandbox_setting" {
  json_stage
  original "$CLAUDE" '{"sandbox":{"enabled":true}}'
  apply_stage
  merge_artifact "$CLAUDE" "$(cat "$STAGE/$CLAUDE")"
  verify
  [ "$status" -eq 1 ]
  result fail nothing_removed
}

@test "verify_rejects_duplicate_security_scope_without_a_json_validator" {
  json_stage
  apply_stage
  original "$CLAUDE" '{"permissions":{"deny":["Bash(generated)","Read(./mock)"],"ask":["Write(./mock)"]},"\u0070ermissions":{}}'
  no_parsers
  [ "$status" -eq 1 ]
  result fail generated_present
}

@test "verify_rejects_weaker_sandbox" {
  codex_stage
  original "$CODEX" 'sandbox_mode = "read-only"'
  apply_stage
  merge_artifact "$CODEX" "$(cat "$STAGE/$CODEX")"
  verify
  [ "$status" -eq 1 ]
  result fail posture_not_weaker
}

@test "verify_rejects_scoped_and_duplicate_posture" {
  codex_stage
  apply_stage
  original "$CODEX" '[other]
sandbox_mode = "workspace-write"
approval_policy = "on-request"'
  verify
  [ "$status" -eq 1 ]
  result fail posture_not_weaker
  original "$CODEX" 'sandbox_mode = "workspace-write"
"sandbox_mode" = "read-only"
approval_policy = "on-request"'
  verify
  [ "$status" -eq 1 ]
  result fail posture_not_weaker
}

@test "verify_rejects_unquoted_posture_that_is_invalid_toml" {
  codex_stage
  apply_stage
  original "$CODEX" 'approval_policy = on-request
sandbox_mode = workspace-write
[sandbox_workspace_write]
network_access = false'
  verify
  [ "$status" -eq 1 ]
  result fail posture_not_weaker
}

@test "verify_rejects_removed_toml_settings_and_settings_moved_between_tables" {
  codex_stage
  original "$CODEX" 'model = "example"
[profiles.local]
model = "local"'
  apply_stage
  merge_artifact "$CODEX" "$(cat "$STAGE/$CODEX")
[profiles.other]
model = \"local\""
  verify
  [ "$status" -eq 1 ]
  result fail nothing_removed
  result fail no_new_permissions
}

@test "verify_rejects_toml_additions_outside_sources" {
  codex_stage
  apply_stage
  printf 'writable_roots = ["extra"]\n' >> "$REPO/$CODEX"
  verify
  [ "$status" -eq 1 ]
  result fail no_new_permissions
}

@test "verify_accepts_reordered_additive_toml_with_stricter_posture" {
  codex_stage
  original "$CODEX" "model = 'example'
sandbox_mode = 'read-only'
[profiles.local]
model = 'local'
args = ['one','two']
[[skills.config]]
path = 'first'
[[skills.config]]
path = 'second'"
  apply_stage
  merge_artifact "$CODEX" "approval_policy = 'on-request'
sandbox_mode = 'read-only'
model = 'example'
[sandbox_workspace_write]
network_access = false
[[skills.config]]
path = 'first'
[[skills.config]]
path = 'second'
['profiles'.local]
args = [ 'one', 'two' ] # preserved
'model' = 'local'"
  verify
  [ "$status" -eq 0 ]
}

@test "verify_keeps_original_untrusted_posture_and_stricter_sandbox" {
  codex_stage
  original "$CODEX" 'approval_policy = "untrusted"
sandbox_mode = "read-only"'
  apply_stage
  merge_artifact "$CODEX" "approval_policy = 'untrusted'
'sandbox_mode' = 'read-only'
[sandbox_workspace_write]
network_access = false"
  verify
  [ "$status" -eq 0 ]
  result warn posture_not_weaker
}

@test "verify_rejects_new_codex_allow_even_with_spacing_variants" {
  stage_artifact "$RULES" 'prefix_rule(pattern=["go", ["run", "test"]], decision="forbidden", justification="test")'
  apply_stage
  original "$RULES" '  prefix_rule ( pattern = ["go", ["run", "test"]], decision = "forbidden", justification = "test" )
    prefix_rule ( pattern = ["go", "run"], decision = '"'"'allow'"'"' )'
  verify
  [ "$status" -eq 1 ]
  result ok generated_present
  result fail no_new_permissions
}

@test "verify_rejects_unseparated_codex_rule_statements" {
  rule='prefix_rule(pattern=["go", "run"], decision="forbidden")'
  stage_artifact "$RULES" "$rule"
  apply_stage
  original "$RULES" "$rule $rule"
  verify
  [ "$status" -eq 1 ]
  result fail generated_present
}

@test "verify_rejects_codex_statement_boundary_after_rule_name" {
  stage_artifact "$RULES" 'prefix_rule(pattern=["go", "run"], decision="forbidden")'
  apply_stage
  original "$RULES" 'prefix_rule
(pattern=["go", "run"], decision="forbidden")'
  verify
  [ "$status" -eq 1 ]
  result fail generated_present
  original "$RULES" 'prefix_rule # standalone expression
(pattern=["go", "run"], decision="forbidden")'
  verify
  [ "$status" -eq 1 ]
  result fail generated_present
}

@test "verify_rejects_changed_hookspath_without_disclosing_values" {
  git -C "$REPO" config --local core.hooksPath 'baseline hook dir'
  apply_stage
  git -C "$REPO" config --local core.hooksPath 'modified hook dir'
  verify
  [ "$status" -eq 1 ]
  result fail hookspath
  lack_re '(baseline|modified) hook dir'
}

@test "verify_distinguishes_absent_and_explicit_empty_hookspath" {
  apply_stage
  [ ! -s "$STAGE/.orig/.hookspath" ]
  git -C "$REPO" config --local core.hooksPath ''
  verify
  [ "$status" -eq 1 ]
  result fail hookspath
  printf '\n' > "$STAGE/.orig/.hookspath"
  verify
  [ "$status" -eq 0 ]
}

@test "verify_accepts_genuine_activation_and_requires_its_marker" {
  local path
  "$DCB_SH" "$SKILL_COPY/scripts/gen-githooks.sh" "$STAGE/$POLICY" "$STAGE" >/dev/null
  for path in "$STAGE"/.githooks/*; do
    printf 'managed .githooks/%s\n' "${path##*/}" >> "$STAGE/.dcb-manifest"
  done
  apply_stage --enable-hooks
  [ -f "$STAGE/.orig/.hooks-enabled" ]
  verify
  [ "$status" -eq 0 ]
  result ok hookspath
  rm "$STAGE/.orig/.hooks-enabled"
  verify
  [ "$status" -eq 1 ]
  result fail hookspath
}

@test "verify_rejects_missing_hook_snapshot" {
  apply_stage
  rm "$STAGE/.orig/.hookspath"
  verify
  [ "$status" -eq 1 ]
  result fail hookspath
}

@test "verify_rejects_missing_apply_completion_inventory" {
  apply_stage
  inventory="$STAGE/.dcb-applied"
  if [ -f "$inventory" ]; then rm "$inventory"; fi
  verify
  [ "$status" -eq 1 ]
  result fail inside_root
}

@test "verify_rejects_missing_required_original" {
  json_stage
  original "$CLAUDE" '{"permissions":{"deny":["Bash(original)"]}}'
  apply_stage
  merge_artifact "$CLAUDE" "$(cat "$STAGE/$CLAUDE")"
  rm "$STAGE/.orig/$CLAUDE"
  verify
  [ "$status" -eq 1 ]
  result fail inside_root
}

@test "verify_rejects_crlf_in_hooks" {
  stage_artifact docs/ai/hooks/session-start.sh '#!/bin/sh'
  chmod +x "$STAGE/docs/ai/hooks/session-start.sh"
  apply_stage
  printf '#!/bin/sh\r\n' > "$REPO/docs/ai/hooks/session-start.sh"
  verify
  [ "$status" -eq 1 ]
  result fail lf_only
}

@test "verify_rejects_nonexecutable_generated_hook_on_unix" {
  skip_on_windows 'POSIX executable modes'
  stage_artifact docs/ai/hooks/session-start.sh '#!/bin/sh'
  chmod +x "$STAGE/docs/ai/hooks/session-start.sh"
  apply_stage
  chmod -x "$REPO/docs/ai/hooks/session-start.sh"
  verify
  [ "$status" -eq 1 ]
  result fail lf_only
}

@test "verify_rejects_big_agents_md" {
  apply_stage
  awk 'BEGIN { for (i=0; i<6145; i++) printf "a" }' > "$REPO/AGENTS.md"
  verify
  [ "$status" -eq 1 ]
  result fail agents_md_size
}

@test "verify_rejects_invalid_policy" {
  apply_stage
  original "$POLICY" 'not a policy'
  verify
  [ "$status" -eq 1 ]
  result fail policy
  lack_re 'not a policy'
}

@test "verify_reports_json_unvalidated_without_tools" {
  json_stage
  apply_stage
  no_parsers
  [ "$status" -eq 0 ]
  result warn json_unvalidated
}

@test "verify_does_not_expose_validator_diagnostics_or_input" {
  json_stage
  apply_stage
  ensure_canary
  printf '{%s\n' "$CANARY" > "$REPO/$CLAUDE"
  mkdir "$BATS_TEST_TMPDIR/validator bin"
  cat > "$BATS_TEST_TMPDIR/validator bin/jq" <<'EOF'
#!/bin/sh
cat
printf '%s\n' "$CANARY" >&2
exit 1
EOF
  chmod +x "$BATS_TEST_TMPDIR/validator bin/jq"
  PATH="$BATS_TEST_TMPDIR/validator bin:$PATH" verify
  [ "$status" -eq 1 ]
  result fail json_valid
  assert_no_canary_text "$output"
}

@test "verify_requires_generated_hook_in_the_generated_event" {
  stage_artifact .cursor/hooks.json '{"version":1,"hooks":{"sessionStart":[{"command":"sh docs/ai/hooks/session-start.sh --json"}]}}'
  apply_stage
  original .cursor/hooks.json '{"version":1,"hooks":{"other":[{"command":"sh docs/ai/hooks/session-start.sh --json"}]}}'
  verify
  [ "$status" -eq 1 ]
  result fail generated_present
}

@test "verify_requires_generated_block_and_preserves_outside_bytes" {
  stage_artifact .cursorignore '# >>> dcb-ai-setup
generated
# <<< dcb-ai-setup' block
  original .cursorignore '!user'
  apply_stage
  verify
  [ "$status" -eq 0 ]
  result warn generated_present
  original .cursorignore '# >>> dcb-ai-setup
generated
# <<< dcb-ai-setup'
  verify
  [ "$status" -eq 1 ]
  result fail nothing_removed
  original .cursorignore 'generated
!user'
  verify
  [ "$status" -eq 1 ]
  result fail generated_present
}

@test "verify_preserves_outside_bytes_of_an_unchanged_block" {
  block='# >>> dcb-ai-setup
generated
# <<< dcb-ai-setup'
  stage_artifact .gitattributes "$block" block
  original .gitattributes "user rule
$block"
  apply_stage
  need 'unchanged .gitattributes'
  cmp "$STAGE/.orig/.gitattributes" "$REPO/.gitattributes"
  verify
  [ "$status" -eq 0 ]
  original .gitattributes "$block"
  verify
  [ "$status" -eq 1 ]
  result fail nothing_removed
}

@test "verify_refuses_symlinked_originals_and_reserved_manifest_rows" {
  json_stage
  original "$CLAUDE" '{"permissions":{"deny":["Bash(original)"]}}'
  apply_stage
  merge_artifact "$CLAUDE" "$(cat "$STAGE/$CLAUDE")"
  skip_on_windows 'symlinks required'
  mv "$STAGE/.orig/$CLAUDE" "$BATS_TEST_TMPDIR/old settings"
  ln -s "$BATS_TEST_TMPDIR/old settings" "$STAGE/.orig/$CLAUDE"
  verify
  [ "$status" -eq 1 ]
  result fail inside_root
  rm "$STAGE/.orig/$CLAUDE"
  printf 'managed .orig/.hookspath\n' >> "$STAGE/.dcb-manifest"
  verify
  [ "$status" -eq 1 ]
  result fail inside_root
}

@test "verify_refuses_secret_matched_staged_and_final_artifact_paths" {
  json_stage
  apply_stage
  ensure_canary
  printf 'secret_path = %s\n' "$CLAUDE" >> "$STAGE/$POLICY"
  printf '%s\n' "$CANARY" > "$STAGE/$CLAUDE"
  printf '%s\n' "$CANARY" > "$REPO/$CLAUDE"
  verify
  [ "$status" -eq 1 ]
  result fail inside_root
  assert_no_canary_text "$output"
}

@test "verify_refuses_secret_matched_snapshot_path" {
  json_stage
  original "$CLAUDE" '{"permissions":{"deny":["Bash(original)"]}}'
  printf 'secret_path = .orig/%s\n' "$CLAUDE" >> "$STAGE/$POLICY"
  apply_stage
  merge_artifact "$CLAUDE" "$(cat "$STAGE/$CLAUDE")"
  plant_canary "$STAGE/.orig/$CLAUDE"
  verify
  [ "$status" -eq 1 ]
  result fail inside_root
  assert_no_canary_text "$output"
}

@test "verify_rejects_new_cursor_exception_after_earlier_user_rules" {
  stage_artifact .cursorignore '# >>> dcb-ai-setup
fixture.old
# <<< dcb-ai-setup' block
  original .cursorignore 'fixture*
# >>> dcb-ai-setup
fixture.old
# <<< dcb-ai-setup'
  apply_stage
  verify
  [ "$status" -eq 0 ]
  stage_text='# >>> dcb-ai-setup
!fixture.txt
# <<< dcb-ai-setup'
  printf '%s\n' "$stage_text" > "$STAGE/.cursorignore"
  original .cursorignore "fixture*
$stage_text"
  sed 's/^unchanged \.cursorignore$/block .cursorignore/' "$STAGE/.dcb-applied" > "$STAGE/changed"
  mv "$STAGE/changed" "$STAGE/.dcb-applied"
  verify
  [ "$status" -eq 1 ]
  result fail generated_present
}

@test "verify_requires_exact_bytes_for_created_blocks" {
  stage_artifact .cursorignore '# >>> dcb-ai-setup
fixture*
# <<< dcb-ai-setup' block
  apply_stage
  verify
  [ "$status" -eq 0 ]
  printf '!fixture.txt\n' >> "$REPO/.cursorignore"
  verify
  [ "$status" -eq 1 ]
  result fail generated_present
}

@test "verify_refuses_windows_alias_in_each_required_artifact_location" {
  stage_artifact checks/tool original
  original checks/tool before
  apply_stage
  cp "$STAGE/checks/tool" "$REPO/checks/tool"
  rm "$REPO/checks/tool.dcb-new"
  DCB_UNAME=MINGW64_NT-10.0 verify
  [ "$status" -eq 0 ]
  for file in "$STAGE/checks/tool" "$REPO/checks/tool" "$STAGE/.orig/checks/tool"; do
    cp "$file" "$STAGE/tool-backup.txt"
    cp "$file" "$file.ExE"
    DCB_UNAME=MINGW64_NT-10.0 verify
    [ "$status" -eq 0 ]
    rm "$file"
    DCB_UNAME=MINGW64_NT-10.0 verify
    [ "$status" -eq 1 ]
    result fail inside_root
    rm "$file.ExE"
    cp "$STAGE/tool-backup.txt" "$file"
  done
}

@test "verify_accepts_a_nonexecutable_session_start_with_executable_git_hooks" {
  case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) skip 'Unix executable modes required' ;; esac
  CONF="$BATS_TEST_TMPDIR/input policy"
  cp "$STAGE/$POLICY" "$CONF"
  STAGE="$(cd "$REPO" && "$DCB_SH" "$SKILL_COPY/scripts/stage.sh" "$CONF")"
  apply_stage --enable-hooks
  session_hook=docs/ai/hooks/session-start.sh
  chmod 644 "$REPO/$session_hook"
  git -C "$REPO" add -- "$session_hook"
  [ "$(git -C "$REPO" ls-files --stage -- "$session_hook" | awk '{ print $1 }')" = 100644 ]
  for hook in pre-commit pre-push pre-merge-commit; do
    [ -x "$REPO/.githooks/$hook" ]
  done
  verify
  [ "$status" -eq 0 ]
  result ok lf_only
}

@test "verify_scans_ordinary_mixed_case_git_directories_for_leftovers" {
  original ordinary/.GiT/pending.dcb-new pending
  apply_stage
  verify
  [ "$status" -eq 1 ]
  result fail no_leftovers
}

@test "verify_reads_the_exact_literal_among_distinct_unix_case_variants" {
  case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) skip 'Unix filesystem required' ;; esac
  stage_artifact tool 'fixture lower'
  apply_stage
  [ ! -e "$REPO/Tool" ] || skip 'case-sensitive filesystem required'
  original Tool 'fixture upper'
  verify
  [ "$status" -eq 0 ]
  result ok expected_files
}
