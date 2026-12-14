#!/usr/bin/env bats
# Unit tests for skills/dcb-ai-setup/scripts/render.sh (template renderer).
# Every file a test writes lives under $BATS_TEST_TMPDIR.

load ../helpers/common

TMPL_DIR="$BATS_TEST_DIRNAME/../fixtures/templates"
VALID_CONF="$BATS_TEST_DIRNAME/../fixtures/policy/valid.conf"

# new_conf: copy the valid fixture policy to $CONF.
new_conf() {
  CONF="$BATS_TEST_TMPDIR/policy.conf"
  cp "$VALID_CONF" "$CONF"
}

# conf_drop <key>: remove every line of <key> from $CONF.
conf_drop() {
  grep -v -E -- "^$1 = " "$CONF" > "$CONF.new" || true
  mv "$CONF.new" "$CONF"
}

# conf_add <line>: append a line to $CONF.
conf_add() {
  printf '%s\n' "$1" >> "$CONF"
}

# conf_set <key> <line>: replace every line of <key> with <line>.
conf_set() {
  conf_drop "$1"
  conf_add "$2"
}

# conf_protect <branch>: add a protected branch with its two base push rules (the validator
# requires them).
conf_protect() {
  conf_add "protected_branch = $1"
  conf_add "forbid_command = git push origin $1"
  conf_add "forbid_command = git push origin HEAD:$1"
}

# render <template-name> [policy]: run render.sh on a fixture template; stdout and stderr go to
# $output (merged), the status to $status.
render() {
  run "$DCB_SH" "$SKILL_DIR/scripts/render.sh" "$TMPL_DIR/$1" "${2:-$CONF}"
}

# render_file <template-path> [policy]: same, for a template written by the test.
render_file() {
  run "$DCB_SH" "$SKILL_DIR/scripts/render.sh" "$1" "${2:-$CONF}"
}

@test "render_scalar" {
  new_conf
  render scalar.tmpl
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 'Owner: Example Owner\nLanguage: pt-BR\nBranch: develop\nMode: maintenance / solo')" ]
}

@test "render_verify_fallback_follows_template_language" {
  new_conf
  conf_drop verify
  mkdir -p "$BATS_TEST_TMPDIR/en" "$BATS_TEST_TMPDIR/pt-BR"
  printf 'Verify: @@verify_or_none@@\n' > "$BATS_TEST_TMPDIR/en/v.tmpl"
  cp "$BATS_TEST_TMPDIR/en/v.tmpl" "$BATS_TEST_TMPDIR/pt-BR/v.tmpl"
  render_file "$BATS_TEST_TMPDIR/en/v.tmpl"
  [ "$status" -eq 0 ]
  need "Verify: the project's checks (none configured yet: ask)"
  render_file "$BATS_TEST_TMPDIR/pt-BR/v.tmpl"
  [ "$status" -eq 0 ]
  need "Verify: as verificações do projeto (nenhuma configurada ainda: pergunte)"
  conf_add "verify = make verify"
  render_file "$BATS_TEST_TMPDIR/pt-BR/v.tmpl"
  need 'Verify: `make verify`'
}

@test "render_each_list" {
  new_conf
  render each.tmpl
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 'Production:\n   - Fly.io app pedidos-api\n   - Production PostgreSQL (DATABASE\\_URL)\nend')" ]
}

@test "render_each_trims_the_marker_line" {
  new_conf
  render each-indented.tmpl
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 'Rules (Example Owner):\n- Migrations only against the local database\nend')" ]
}

@test "render_each_empty_list_drops_line" {
  new_conf
  conf_drop production
  render each.tmpl
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 'Production:\nend')" ]
}

@test "render_each_body_may_use_other_markers" {
  new_conf
  conf_set mode 'mode = build'
  render each-if-body.tmpl
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 'a\n- Fly.io app pedidos-api (pt-BR)\n- Production PostgreSQL (DATABASE\\_URL) (pt-BR)')" ]
  conf_set mode 'mode = maintenance'
  render each-if-body.tmpl
  [ "$status" -eq 0 ]
  [ "$output" = "a" ]
}

@test "render_if_build" {
  new_conf
  conf_set mode 'mode = build'
  render if.tmpl
  [ "$status" -eq 0 ]
  need 'build only: build'
  conf_set mode 'mode = maintenance'
  render if.tmpl
  [ "$status" -eq 0 ]
  need always
  lack_re 'build only'
}

@test "render_if_team" {
  new_conf
  conf_set team 'team = team'
  render if.tmpl
  [ "$status" -eq 0 ]
  need 'team only'
  conf_set team 'team = solo'
  render if.tmpl
  [ "$status" -eq 0 ]
  lack_re 'team only'
}

@test "render_if_git_hooks_and_lists" {
  new_conf
  render if.tmpl
  [ "$status" -eq 0 ]
  need hooks
  need 'has production'
  need 'has forbid_rule'
  need claude
  need codex
  need cursor
  conf_set git_hooks 'git_hooks = no'
  conf_drop production
  conf_drop forbid_rule
  conf_set agent 'agent = codex'
  render if.tmpl
  [ "$status" -eq 0 ]
  lack hooks
  lack 'has production'
  lack 'has forbid_rule'
  lack claude
  need codex
  lack cursor
}

@test "render_if_keeps_the_rest_of_the_line_verbatim" {
  new_conf
  printf '@@if build@@   indented | pipe\n@@if claude@@| a | b |\n' > "$BATS_TEST_TMPDIR/t.tmpl"
  conf_set mode 'mode = build'
  run sh -c '"$1" "$2" "$3" "$4"' sh "$DCB_SH" "$SKILL_DIR/scripts/render.sh" "$BATS_TEST_TMPDIR/t.tmpl" "$CONF"
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '   indented | pipe\n| a | b |')" ]
}

@test "render_escapes_markdown" {
  new_conf
  conf_set owner 'owner = a_b *c* [d] <e> |f| `g` \h'
  render scalar.tmpl
  [ "$status" -eq 0 ]
  need 'Owner: a\_b \*c\* \[d\] \<e\> \|f\| \`g\` \\h'
}

@test "render_escapes_underscore_in_restricted_values" {
  new_conf
  conf_set integration_branch 'integration_branch = feat_x'
  conf_protect rel_1
  render scalar.tmpl
  [ "$status" -eq 0 ]
  need 'Branch: feat\_x'
  render derived.tmpl
  need 'Protected: `main`, `rel_1`'
}

@test "render_code_span_values_not_escaped" {
  new_conf
  conf_protect rel_1
  conf_set verify 'verify = make check_all'
  render derived.tmpl
  [ "$status" -eq 0 ]
  need 'Protected: `main`, `rel_1`'
  need 'Verify: `make check_all`'
}

@test "render_rejects_control_character_in_template" {
  new_conf
  printf 'ok\nbad \001 here\n' > "$BATS_TEST_TMPDIR/t.tmpl"
  render_file "$BATS_TEST_TMPDIR/t.tmpl"
  [ "$status" -eq 1 ]
  [ "$output" = "render: $BATS_TEST_TMPDIR/t.tmpl:2: control character in template" ]
  printf 'a\034b\n' > "$BATS_TEST_TMPDIR/t.tmpl"
  render_file "$BATS_TEST_TMPDIR/t.tmpl"
  [ "$output" = "render: $BATS_TEST_TMPDIR/t.tmpl:1: control character in template" ]
}

@test "render_unknown_marker_fails" {
  new_conf
  render unknown-marker.tmpl
  [ "$status" -eq 1 ]
  [ "$output" = "render: $TMPL_DIR/unknown-marker.tmpl:1: unknown marker @@nope@@" ]
}

@test "render_derived_values" {
  new_conf
  conf_protect release
  render derived.tmpl
  [ "$status" -eq 0 ]
  need 'Protected: `main`, `release`'
  need 'Verify: `make verify`'
  conf_drop verify
  render derived.tmpl
  [ "$status" -eq 0 ]
  need "Verify: the project's checks (none configured yet: ask)"
}

@test "render_each_without_next_line_fails" {
  new_conf
  render each-no-next.tmpl
  [ "$status" -eq 1 ]
  [ "$output" = "render: $TMPL_DIR/each-no-next.tmpl:2: @@each@@ has no next line" ]
}

@test "render_rejects_crlf_template" {
  new_conf
  printf 'ok line\r\nsecond @@owner@@\r\n' > "$BATS_TEST_TMPDIR/crlf.tmpl"
  render_file "$BATS_TEST_TMPDIR/crlf.tmpl"
  [ "$status" -eq 1 ]
  [ "$output" = "render: $BATS_TEST_TMPDIR/crlf.tmpl:1: CR in template; convert to LF" ]
  printf 'fine\nbad\r\nbad2\r\n' > "$BATS_TEST_TMPDIR/crlf.tmpl"
  render_file "$BATS_TEST_TMPDIR/crlf.tmpl"
  [ "$status" -eq 1 ]
  [ "$output" = "render: $BATS_TEST_TMPDIR/crlf.tmpl:2: CR in template; convert to LF" ]
}

@test "render_value_with_marker_is_literal" {
  new_conf
  conf_set owner 'owner = @@language@@ @@each agent@@ @@nope@@'
  render scalar.tmpl
  [ "$status" -eq 0 ]
  need 'Owner: @@language@@ @@each agent@@ @@nope@@'
  need 'Language: pt-BR'
  conf_drop production
  conf_add 'production = @@forbid_rule@@ and @@if build@@'
  render each.tmpl
  [ "$status" -eq 0 ]
  need '   - @@forbid\_rule@@ and @@if build@@'
}

@test "render_replaces_c0_and_c1_controls_with_space" {
  new_conf
  # C1 controls U+0080 and U+009F (C2 80, C2 9F) pass the policy validator; DEL does not.
  conf_set owner "owner = a$(printf '\302\200')b$(printf '\302\237')c"
  render scalar.tmpl
  [ "$status" -eq 0 ]
  need 'Owner: a b c'
  # Other two-byte characters next to C2 stay intact (U+00A0 is C2 A0, U+00E9 is C3 A9).
  conf_set owner "owner = a$(printf '\302\240')b$(printf '\303\251')"
  render scalar.tmpl
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | sed -n 1p)" = "Owner: a$(printf '\302\240')b$(printf '\303\251')" ]
}

@test "render_invalid_utf8_passes_through" {
  new_conf
  conf_set owner "owner = a$(printf '\377')b"
  render scalar.tmpl
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | sed -n 1p)" = "Owner: a$(printf '\377')b" ]
}

@test "render_refuses_invalid_policy" {
  new_conf
  conf_drop owner
  render scalar.tmpl
  [ "$status" -eq 1 ]
  need 'policy.conf:0: missing required key '"'owner'"
  need "render: $CONF:0: invalid policy"
  # Nothing but the diagnostics: no rendered text.
  lack_re '^Owner:'
}

@test "render_refuses_missing_policy_and_template" {
  new_conf
  render scalar.tmpl "$BATS_TEST_TMPDIR/none.conf"
  [ "$status" -eq 1 ]
  [ "$output" = "render: $BATS_TEST_TMPDIR/none.conf:0: cannot read policy" ]
  render nope.tmpl
  [ "$status" -eq 1 ]
  need "render: $TMPL_DIR/nope.tmpl:0: cannot read template"
}

@test "render_requires_two_arguments" {
  run "$DCB_SH" "$SKILL_DIR/scripts/render.sh" onlyone
  [ "$status" -eq 1 ]
  need 'render: usage: render.sh TEMPLATE POLICY'
}

@test "render_list_key_outside_each_fails" {
  new_conf
  render list-outside-each.tmpl
  [ "$status" -eq 1 ]
  [ "$output" = "render: $TMPL_DIR/list-outside-each.tmpl:2: list key @@production@@ used outside @@each production@@" ]
}

@test "render_each_with_scalar_key_fails" {
  new_conf
  render each-scalar.tmpl
  [ "$status" -eq 1 ]
  [ "$output" = "render: $TMPL_DIR/each-scalar.tmpl:2: @@each owner@@ needs a list key" ]
}

@test "render_other_list_inside_each_fails" {
  new_conf
  render each-other-list.tmpl
  [ "$status" -eq 1 ]
  need "render: $TMPL_DIR/each-other-list.tmpl:3: list key @@forbid_rule@@ used outside @@each forbid_rule@@"
}

@test "render_nested_each_fails" {
  new_conf
  render each-nested.tmpl
  [ "$status" -eq 1 ]
  [ "$output" = "render: $TMPL_DIR/each-nested.tmpl:3: @@each@@ cannot be the line after @@each@@" ]
}

@test "render_unknown_condition_fails" {
  new_conf
  render unknown-condition.tmpl
  [ "$status" -eq 1 ]
  [ "$output" = "render: $TMPL_DIR/unknown-condition.tmpl:2: unknown condition nope" ]
}

@test "render_stray_marker_fails" {
  new_conf
  printf 'ok\nlone @@ here\n' > "$BATS_TEST_TMPDIR/t.tmpl"
  render_file "$BATS_TEST_TMPDIR/t.tmpl"
  [ "$status" -eq 1 ]
  [ "$output" = "render: $BATS_TEST_TMPDIR/t.tmpl:2: unknown marker" ]
  printf 'x @@owner@@ y @@@@ z\n' > "$BATS_TEST_TMPDIR/t.tmpl"
  render_file "$BATS_TEST_TMPDIR/t.tmpl"
  [ "$status" -eq 1 ]
  need "render: $BATS_TEST_TMPDIR/t.tmpl:1: unknown marker"
  printf '@@if build@@a @@if team@@b\n' > "$BATS_TEST_TMPDIR/t.tmpl"
  render_file "$BATS_TEST_TMPDIR/t.tmpl"
  [ "$status" -eq 1 ]
  need "render: $BATS_TEST_TMPDIR/t.tmpl:1: unknown marker"
  printf '  @@if build@@indented if is not a prefix\n' > "$BATS_TEST_TMPDIR/t.tmpl"
  render_file "$BATS_TEST_TMPDIR/t.tmpl"
  [ "$status" -eq 1 ]
  need "render: $BATS_TEST_TMPDIR/t.tmpl:1: unknown marker"
}

@test "render_errors_in_dropped_lines_still_fail" {
  new_conf
  conf_set mode 'mode = maintenance'
  printf '@@if build@@@@nope@@\n' > "$BATS_TEST_TMPDIR/t.tmpl"
  render_file "$BATS_TEST_TMPDIR/t.tmpl"
  [ "$status" -eq 1 ]
  need "render: $BATS_TEST_TMPDIR/t.tmpl:1: unknown marker @@nope@@"
  conf_drop production
  printf '@@each production@@\n@@nope@@\n' > "$BATS_TEST_TMPDIR/t.tmpl"
  render_file "$BATS_TEST_TMPDIR/t.tmpl"
  [ "$status" -eq 1 ]
  need "render: $BATS_TEST_TMPDIR/t.tmpl:2: unknown marker @@nope@@"
}

@test "render_error_leaves_stdout_empty" {
  new_conf
  printf 'line one\nline two\n@@nope@@\nline four\n' > "$BATS_TEST_TMPDIR/t.tmpl"
  run sh -c '"$1" "$2" "$3" "$4" 2>/dev/null' sh "$DCB_SH" "$SKILL_DIR/scripts/render.sh" "$BATS_TEST_TMPDIR/t.tmpl" "$CONF"
  [ "$status" -eq 1 ]
  [ -z "$output" ]
}

@test "render_template_without_final_newline" {
  new_conf
  printf 'a @@language@@' > "$BATS_TEST_TMPDIR/t.tmpl"
  render_file "$BATS_TEST_TMPDIR/t.tmpl"
  [ "$status" -eq 0 ]
  [ "$output" = "a pt-BR" ]
}

@test "render_empty_template_is_empty_output" {
  new_conf
  : > "$BATS_TEST_TMPDIR/t.tmpl"
  render_file "$BATS_TEST_TMPDIR/t.tmpl"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "render_passes_template_text_verbatim" {
  new_conf
  printf '  $HOME `code` \\n * [x](y) | z %%s\n\n  trailing  \n' > "$BATS_TEST_TMPDIR/t.tmpl"
  run sh -c '"$1" "$2" "$3" "$4"' sh "$DCB_SH" "$SKILL_DIR/scripts/render.sh" "$BATS_TEST_TMPDIR/t.tmpl" "$CONF"
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '  $HOME `code` \\n * [x](y) | z %%s\n\n  trailing  ')" ]
}

@test "render_works_with_hostile_paths_and_directory_trap" {
  new_conf
  mkdir -p "$BATS_TEST_TMPDIR/dir with space"
  cp "$TMPL_DIR/scalar.tmpl" "$BATS_TEST_TMPDIR/dir with space/-t=1.tmpl"
  cp "$CONF" "$BATS_TEST_TMPDIR/dir with space/a=b.conf"
  run_with_dirname_trap "$BATS_TEST_TMPDIR/dir with space" render.sh "$BATS_TEST_TMPDIR/dir with space/-t=1.tmpl" "$BATS_TEST_TMPDIR/dir with space/a=b.conf"
  [ "$status" -eq 0 ]
  need 'Language: pt-BR'
  [ ! -e "$DIRNAME_SENTINEL" ]
}

@test "render_removes_its_temp_directory" {
  new_conf
  mkdir -p "$BATS_TEST_TMPDIR/tmp"
  TMPDIR="$BATS_TEST_TMPDIR/tmp" render scalar.tmpl
  [ "$status" -eq 0 ]
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/tmp")" ]
  TMPDIR="$BATS_TEST_TMPDIR/tmp" render unknown-marker.tmpl
  [ "$status" -eq 1 ]
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/tmp")" ]
}

@test "render_escapes_block_starters" {
  new_conf
  conf_drop production
  conf_add 'production = ---'
  conf_add 'production = - -'
  conf_add 'production = # Injected heading'
  conf_add 'production = 1. x'
  conf_add 'production = ~~x~~'
  render each.tmpl
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 'Production:\n   - \\---\n   - \\- -\n   - \\# Injected heading\n   - 1\\. x\n   - \\~\\~x\\~\\~\nend')" ]
  conf_drop production
  conf_add 'production = 12) x'
  conf_add 'production = + y'
  conf_add 'production = = z'
  conf_add 'production = a-b 1.5 #c'
  render each.tmpl
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf 'Production:\n   - 12\\) x\n   - \\+ y\n   - \\= z\n   - a-b 1.5 #c\nend')" ]
}

@test "render_code_span_scalar_verbatim" {
  new_conf
  conf_set integration_branch 'integration_branch = feat_x'
  render code-span.tmpl
  [ "$status" -eq 0 ]
  need 'From `feat_x` and `pt-BR`.'
  need '- `claude` x'
  # Outside backticks the same value is still escaped.
  render scalar.tmpl
  need 'Branch: feat\_x'
}

@test "render_free_text_in_code_span_fails" {
  new_conf
  render free-text-code-span.tmpl
  [ "$status" -eq 1 ]
  [ "$output" = "render: $TMPL_DIR/free-text-code-span.tmpl:2: free-text key inside code span" ]
  printf 'x\n@@each production@@\n`@@production@@`\n' > "$BATS_TEST_TMPDIR/t.tmpl"
  render_file "$BATS_TEST_TMPDIR/t.tmpl"
  [ "$status" -eq 1 ]
  [ "$output" = "render: $BATS_TEST_TMPDIR/t.tmpl:3: free-text key inside code span" ]
}

@test "render_lone_empty_marker_fails" {
  new_conf
  printf '@@@@\n' > "$BATS_TEST_TMPDIR/t.tmpl"
  render_file "$BATS_TEST_TMPDIR/t.tmpl"
  [ "$status" -eq 1 ]
  [ "$output" = "render: $BATS_TEST_TMPDIR/t.tmpl:1: unknown marker" ]
}

@test "render_each_with_inner_spaces_fails" {
  new_conf
  printf '@@each  production @@\nx\n' > "$BATS_TEST_TMPDIR/t.tmpl"
  render_file "$BATS_TEST_TMPDIR/t.tmpl"
  [ "$status" -eq 1 ]
  [ "$output" = "render: $BATS_TEST_TMPDIR/t.tmpl:1: unknown marker" ]
}

@test "render_adjacent_markers" {
  new_conf
  printf '@@owner@@@@language@@|@@mode@@@@team@@\n' > "$BATS_TEST_TMPDIR/t.tmpl"
  render_file "$BATS_TEST_TMPDIR/t.tmpl"
  [ "$status" -eq 0 ]
  [ "$output" = "Example Ownerpt-BR|maintenancesolo" ]
}

@test "render_if_with_two_spaces_fails" {
  new_conf
  printf '@@if  build@@x\n' > "$BATS_TEST_TMPDIR/t.tmpl"
  render_file "$BATS_TEST_TMPDIR/t.tmpl"
  [ "$status" -eq 1 ]
  [ "$output" = "render: $BATS_TEST_TMPDIR/t.tmpl:1: unknown condition" ]
}

@test "render_reads_policy_and_template_named_dash_as_files" {
  new_conf
  mkdir -p "$BATS_TEST_TMPDIR/cwd"
  cp "$CONF" "$BATS_TEST_TMPDIR/cwd/-"
  cp "$TMPL_DIR/scalar.tmpl" "$BATS_TEST_TMPDIR/cwd/-t"
  cd "$BATS_TEST_TMPDIR/cwd"
  run "$DCB_SH" "$SKILL_DIR/scripts/render.sh" -t - < /dev/null
  [ "$status" -eq 0 ]
  need 'Owner: Example Owner'
  cp "$TMPL_DIR/scalar.tmpl" "$BATS_TEST_TMPDIR/cwd/-"
  cp "$CONF" "$BATS_TEST_TMPDIR/cwd/p.conf"
  run "$DCB_SH" "$SKILL_DIR/scripts/render.sh" - p.conf < /dev/null
  [ "$status" -eq 0 ]
  need 'Language: pt-BR'
}
