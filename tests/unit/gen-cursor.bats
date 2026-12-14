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

@test "gen_cursor_never_writes_cli_json" {
  gen
  [ "$status" -eq 0 ]
  need "gap cursor cli-shell-deny"
  [ ! -e "$OUT/.cursor/cli.json" ]
  # even when the capability says yes in a copied tree
  copy_skill_tree
  set_cap CURSOR_CLI_SHELL_DENY yes
  gen_copy
  [ "$status" -eq 0 ]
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

@test "gen_cursor_hooks_json_valid_and_exact" {
  gen
  [ "$status" -eq 0 ]
  need "wrote .cursor/hooks.json"
  lack "gap cursor project-hooks"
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

@test "gen_cursor_ignore_drops_duplicate_secret_paths" {
  printf 'secret_path = .env\nsecret_path = *.pem\n' >> "$CONF"
  gen
  [ "$status" -eq 0 ]
  [ "$(grep -c -x -F '.env' "$(ignore)")" -eq 1 ]
  [ "$(grep -c -x -F '*.pem' "$(ignore)")" -eq 1 ]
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
