#!/usr/bin/env bats
# Unit tests for skills/dcb-ai-setup/scripts/gen-cursor.sh (.cursor/hooks.json and the
# .cursorignore block generator). Every file a test writes lives under $BATS_TEST_TMPDIR.

load ../helpers/common

VALID_CONF="$BATS_TEST_DIRNAME/../fixtures/policy/valid.conf"

setup() {
  CONF="$BATS_TEST_TMPDIR/policy.conf"
  OUT="$BATS_TEST_TMPDIR/out"
  mkdir -p "$OUT"
  cp "$VALID_CONF" "$CONF"
}

gen() {
  run_script gen-cursor.sh "$CONF" "$OUT"
}

gen_copy() {
  run_script_copy gen-cursor.sh "$CONF" "$OUT"
}

hooks() {
  printf '%s/.cursor/hooks.json' "$OUT"
}

ignore() {
  printf '%s/.cursorignore' "$OUT"
}

@test "gen_cursor_writes_no_cli_json" {
  gen
  [ "$status" -eq 0 ]
  need "gap cursor cli-shell-deny"
  [ ! -e "$OUT/.cursor/cli.json" ]
  # even when the capability says yes in a copied tree
  copy_skill_tree
  set_cap CURSOR_CLI_SHELL_DENY yes
  gen_copy
  [ "$status" -eq 0 ]
  need "gap cursor cli-shell-deny"
  [ ! -e "$OUT/.cursor/cli.json" ]
  [ -f "$(hooks)" ]
}

@test "gen_cursor_ignore_has_exceptions" {
  gen
  [ "$status" -eq 0 ]
  need "wrote .cursorignore"
  last_pat="$(grep -n -x -F '.env.*' "$(ignore)" | cut -d: -f1)"
  exc="$(grep -n -x -F '!.env.example' "$(ignore)" | cut -d: -f1)"
  [ -n "$last_pat" ]
  [ -n "$exc" ]
  [ "$last_pat" -lt "$exc" ]
  grep -q -x -F '!.env.sample' "$(ignore)"
  grep -q -x -F '!.env.template' "$(ignore)"
  # every "!" line comes after every pattern line
  first_bang="$(grep -n '^!' "$(ignore)" | head -n 1 | cut -d: -f1)"
  last_pattern="$(grep -n -v -e '^!' -e '^#' "$(ignore)" | tail -n 1 | cut -d: -f1)"
  [ "$last_pattern" -lt "$first_bang" ]
}

@test "gen_respects_capabilities" {
  copy_skill_tree
  set_cap CURSOR_SESSION_EVENT '""'
  gen_copy
  [ "$status" -eq 0 ]
  need "gap cursor project-hooks"
  [ ! -e "$OUT/.cursor" ]
  need "wrote .cursorignore"
  [ -f "$(ignore)" ]
}

@test "gen_respects_capabilities_project_hooks_no" {
  copy_skill_tree
  set_cap CURSOR_PROJECT_HOOKS no
  gen_copy
  [ "$status" -eq 0 ]
  need "gap cursor project-hooks"
  [ ! -e "$OUT/.cursor" ]
}

@test "gen_cursor_hook_uses_session_start_json" {
  gen
  [ "$status" -eq 0 ]
  need "wrote .cursor/hooks.json"
  lack "gap cursor project-hooks"
  grep -q -x -F '        "command": "sh docs/ai/hooks/session-start.sh --json"' "$(hooks)"
  cat > "$BATS_TEST_TMPDIR/expected.json" << 'EOT'
{
  "version": 1,
  "hooks": {
    "sessionStart": [
      {
        "command": "sh docs/ai/hooks/session-start.sh --json"
      }
    ]
  }
}
EOT
  diff "$BATS_TEST_TMPDIR/expected.json" "$(hooks)"
  if command -v jq > /dev/null 2>&1; then
    [ "$(jq -r '.version' "$(hooks)")" = "1" ]
    [ "$(jq -r '.hooks | keys | join(",")' "$(hooks)")" = "sessionStart" ]
    [ "$(jq -r '.hooks.sessionStart[0].command' "$(hooks)")" = "sh docs/ai/hooks/session-start.sh --json" ]
    [ "$(jq -r '.hooks.sessionStart | length' "$(hooks)")" = "1" ]
  elif command -v python3 > /dev/null 2>&1; then
    python3 -c '
import json,sys
d=json.load(open(sys.argv[1]))
assert d["version"]==1
assert list(d["hooks"].keys())==["sessionStart"]
assert d["hooks"]["sessionStart"]==[{"command":"sh docs/ai/hooks/session-start.sh --json"}]
' "$(hooks)"
  else
    skip "neither jq nor python3 is available"
  fi
}

@test "gen_cursor_event_name_comes_from_the_capability" {
  copy_skill_tree
  set_cap CURSOR_SESSION_EVENT otherEvent
  gen_copy
  [ "$status" -eq 0 ]
  grep -q -x -F '    "otherEvent": [' "$(hooks)"
  ! grep -q sessionStart "$(hooks)" || false
}

@test "gen_cursor_ignore_block_exact" {
  gen
  [ "$status" -eq 0 ]
  cat > "$BATS_TEST_TMPDIR/expected.ignore" << 'EOT'
# >>> dcb-ai-setup
.env
.env.*
*.pem
*.key
*.p12
*.pfx
*.jks
*.keystore
id_rsa*
id_ed25519*
serviceAccount*.json
*service-account*.json
*credentials*.json
!.env.example
!.env.sample
!.env.template
# <<< dcb-ai-setup
EOT
  diff "$BATS_TEST_TMPDIR/expected.ignore" "$(ignore)"
  need "gap cursor ignore-glob"
}

@test "gen_cursor_ignore_dedups_generated_nested_patterns" {
  printf 'secret_path = **/.env\nsecret_path = .env\nsecret_path = *.pem\nsecret_path = config/secrets.yml\nsecret_path = **/config/secrets.yml\n' >> "$CONF"
  gen
  [ "$status" -eq 0 ]
  [ "$(grep -c -x -F '**/.env' "$(ignore)")" -eq 1 ]
  [ "$(grep -c -x -F '.env' "$(ignore)")" -eq 1 ]
  [ "$(grep -c -x -F '*.pem' "$(ignore)")" -eq 1 ]
  [ "$(grep -c -x -F 'config/secrets.yml' "$(ignore)")" -eq 1 ]
  [ "$(grep -c -x -F '**/config/secrets.yml' "$(ignore)")" -eq 1 ]
  grep -v '^#' "$(ignore)" | sort | uniq -d > "$BATS_TEST_TMPDIR/dups"
  [ ! -s "$BATS_TEST_TMPDIR/dups" ]
}

@test "gen_cursor_nested_secret_path_gets_a_recursive_copy_right_after_it" {
  printf 'secret_path = config/secrets.yml\n' >> "$CONF"
  gen
  [ "$status" -eq 0 ]
  n="$(grep -n -x -F 'config/secrets.yml' "$(ignore)" | cut -d: -f1)"
  [ -n "$n" ]
  [ "$(sed -n "$((n + 1))p" "$(ignore)")" = "**/config/secrets.yml" ]
  # a plain pattern gets no copy
  ! grep -q -x -F '**/.env' "$(ignore)" || false
}

@test "gen_cursor_explicit_secret_beats_default_exception" {
  printf 'secret_path = deploy/.env.template\n' >> "$CONF"
  gen
  [ "$status" -eq 0 ]
  ! grep -q -x -F '!.env.template' "$(ignore)" || false
  grep -q -x -F '!.env.example' "$(ignore)"
  grep -q -x -F '!.env.sample' "$(ignore)"
  # an equal secret_path also wins
  printf 'secret_path = .env.sample\n' >> "$CONF"
  gen
  [ "$status" -eq 0 ]
  ! grep -q -x -F '!.env.sample' "$(ignore)" || false
}

@test "gen_cursor_ignore_semantics_with_git_check_ignore" {
  command -v git > /dev/null 2>&1 || skip "git is not available"
  printf 'secret_path = config/secrets.yml\n' >> "$CONF"
  gen
  [ "$status" -eq 0 ]
  repo="$BATS_TEST_TMPDIR/semrepo"
  mkdir -p "$repo"
  (cd "$repo" && git init -q .) || skip "git init failed"
  cp "$(ignore)" "$repo/.gitignore"
  for p in .env .env.local sub/.env a/b/x.pem config/secrets.yml app/config/secrets.yml; do
    (cd "$repo" && git check-ignore --no-index -q "$p") || { echo "should be ignored: $p"; false; }
  done
  for p in .env.example sub/.env.example; do
    if (cd "$repo" && git check-ignore --no-index -q "$p"); then
      echo "should not be ignored: $p"
      false
    fi
  done
}

@test "gen_cursor_block_markers_come_from_the_data_file_and_match_gitattributes" {
  data="$SKILL_DIR/scripts/data/block-markers.txt"
  [ "$(wc -l < "$data" | tr -d ' ')" -eq 2 ]
  [ "$(sed -n 1p "$data")" = "# >>> dcb-ai-setup" ]
  [ "$(sed -n 2p "$data")" = "# <<< dcb-ai-setup" ]
  ga="$SKILL_DIR/templates/common/gitattributes.block"
  [ "$(sed -n 1p "$ga")" = "$(sed -n 1p "$data")" ]
  [ "$(tail -n 1 "$ga")" = "$(sed -n 2p "$data")" ]
  gen
  [ "$status" -eq 0 ]
  [ "$(sed -n 1p "$(ignore)")" = "$(sed -n 1p "$data")" ]
  [ "$(tail -n 1 "$(ignore)")" = "$(sed -n 2p "$data")" ]
}

@test "gen_cursor_dies_cleanly_without_block_markers_or_exceptions_data" {
  copy_skill_tree
  rm "$SKILL_COPY/scripts/data/block-markers.txt"
  gen_copy
  [ "$status" -eq 1 ]
  [ ! -e "$OUT/.cursorignore" ]
  [ ! -e "$OUT/.cursor" ]
  copy_skill_tree
  rm "$SKILL_COPY/scripts/data/secret-read-exceptions.txt"
  gen_copy
  [ "$status" -eq 1 ]
  printf '%s\n' "$output" | grep -q -F "gen-cursor: cannot read data/secret-read-exceptions.txt"
  [ ! -e "$OUT/.cursorignore" ]
  [ ! -e "$OUT/.cursor" ]
}

@test "gen_cursor_reports_when_ignore_does_not_block_agent_reads" {
  gen
  lack "gap cursor ignore-blocks-agent-read"
  copy_skill_tree
  set_cap CURSOR_IGNORE_BLOCKS_AGENT_READ no
  gen_copy
  [ "$status" -eq 0 ]
  need "gap cursor ignore-blocks-agent-read"
  [ -f "$(ignore)" ]
}

@test "gen_cursor_writes_the_ignore_file_before_hooks" {
  gen
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | sed -n 1p)" = "wrote .cursorignore" ]
  [ "$(printf '%s\n' "$output" | sed -n 2p)" = "wrote .cursor/hooks.json" ]
}

@test "gen_cursor_refuses_invalid_policy" {
  printf 'forbid_command = rm "x"\n' >> "$CONF"
  gen
  [ "$status" -eq 1 ]
  [ ! -e "$OUT/.cursor" ]
  [ ! -e "$OUT/.cursorignore" ]
  run_script gen-cursor.sh "$BATS_TEST_TMPDIR/missing.conf" "$OUT"
  [ "$status" -eq 1 ]
  [ ! -e "$OUT/.cursor" ]
  [ ! -e "$OUT/.cursorignore" ]
}

@test "gen_cursor_skips_when_not_configured" {
  grep -v -E '^agent = cursor$' "$CONF" > "$CONF.new"
  mv "$CONF.new" "$CONF"
  gen
  [ "$status" -eq 0 ]
  need "skip cursor not-configured"
  [ ! -e "$OUT/.cursor" ]
  [ ! -e "$OUT/.cursorignore" ]
}

@test "gen_cursor_has_no_allow" {
  gen
  [ "$status" -eq 0 ]
  ! grep -q -i -e allow -e permission "$(hooks)" "$(ignore)" || false
}

@test "gen_cursor_output_is_deterministic" {
  gen
  [ "$status" -eq 0 ]
  cp "$(hooks)" "$BATS_TEST_TMPDIR/first.json"
  cp "$(ignore)" "$BATS_TEST_TMPDIR/first.ignore"
  gen
  [ "$status" -eq 0 ]
  cmp "$BATS_TEST_TMPDIR/first.json" "$(hooks)"
  cmp "$BATS_TEST_TMPDIR/first.ignore" "$(ignore)"
}

@test "gen_cursor_always_reports_ide_command_list" {
  gen
  [ "$status" -eq 0 ]
  need "gap cursor ide-command-list"
  copy_skill_tree
  set_cap CURSOR_SESSION_EVENT '""'
  set_cap CURSOR_IGNORE_GLOB yes
  gen_copy
  [ "$status" -eq 0 ]
  need "gap cursor ide-command-list"
  lack "gap cursor ignore-glob"
}

@test "gen_cursor_output_format_lf_and_mode" {
  gen
  [ "$status" -eq 0 ]
  for f in "$(hooks)" "$(ignore)"; do
    ! grep -q "$(printf '\r')" "$f" || false
    [ "$(tail -c 1 "$f" | od -An -tx1 | tr -d ' ')" = "0a" ]
  done
  case "$(uname -s)" in
    MINGW* | MSYS* | CYGWIN*) ;;
    *)
      [ "$(ls -l "$(hooks)" | cut -c1-10)" = "-rw-r--r--" ]
      [ "$(ls -l "$(ignore)" | cut -c1-10)" = "-rw-r--r--" ]
      ;;
  esac
  [ "$(ls -A "$OUT/.cursor" | wc -l | tr -d ' ')" -eq 1 ]
}

@test "gen_cursor_ignores_exported_capability_variables" {
  DCB_CAP_CURSOR_SESSION_EVENT="" DCB_CAP_CURSOR_CLI_SHELL_DENY=yes gen
  [ "$status" -eq 0 ]
  need "gap cursor ignore-glob"
  [ -f "$(hooks)" ]
  [ ! -e "$OUT/.cursor/cli.json" ]
}

@test "gen_cursor_refuses_symlinked_cursor_directory_and_writes_nothing" {
  outside="$BATS_TEST_TMPDIR/outside"
  mkdir -p "$outside"
  if ! ln -s "$outside" "$OUT/.cursor" 2> /dev/null || [ ! -L "$OUT/.cursor" ]; then
    skip "symlinks are not available on this system"
  fi
  gen
  [ "$status" -eq 1 ]
  [ -z "$(ls -A "$outside")" ]
  [ ! -e "$OUT/.cursorignore" ]
}

@test "gen_cursor_refuses_bad_usage" {
  run_script gen-cursor.sh "$CONF"
  [ "$status" -eq 1 ]
}
