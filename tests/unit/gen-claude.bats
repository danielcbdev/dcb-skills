#!/usr/bin/env bats
# Unit tests for skills/dcb-ai-setup/scripts/gen-claude.sh (.claude/settings.json generator).
# Every file a test writes lives under $BATS_TEST_TMPDIR.

load ../helpers/common

VALID_CONF="$BATS_TEST_DIRNAME/../fixtures/policy/valid.conf"

setup() {
  CONF="$BATS_TEST_TMPDIR/policy.conf"
  OUT="$BATS_TEST_TMPDIR/out"
  mkdir -p "$OUT"
  cp "$VALID_CONF" "$CONF"
}

# minimal_conf: a policy with only the required keys and the fixed base.
minimal_conf() {
  {
    printf 'generator = dcb-ai-setup@0.1.0-dev\nversion = 1\nlanguage = en\nowner = O\nteam = solo\n'
    printf 'mode = maintenance\nintegration_branch = develop\nprotected_branch = main\n'
    grep -E '^(forbid_command|secret_path) = ' "$VALID_CONF" | grep -v -E 'fly deploy'
    printf 'git_hooks = no\nagent = claude\n'
  } > "$CONF"
}

gen() {
  run_script gen-claude.sh "$CONF" "$OUT"
}

settings() {
  printf '%s/.claude/settings.json' "$OUT"
}

# json_valid <file>: status 0 when parsed by jq or python3; skips when neither exists.
json_valid() {
  if command -v jq > /dev/null 2>&1; then
    jq . "$1" > /dev/null
  elif command -v python3 > /dev/null 2>&1; then
    python3 -m json.tool "$1" > /dev/null
  else
    skip "neither jq nor python3 is available"
  fi
}

has_line() {
  grep -q -x -F -e "$1" "$(settings)"
}

@test "gen_claude_has_deny_for_each_command" {
  gen
  [ "$status" -eq 0 ]
  need "wrote .claude/settings.json"
  while IFS= read -r c; do
    has_line "      \"Bash($c)\"," || { echo "missing exact: $c"; false; }
    has_line "      \"Bash($c *)\"," || { echo "missing args: $c"; false; }
  done << EOF
git push --force
git push -f
git reset --hard
git clean -fdx
git push origin main
fly deploy
EOF
}

@test "gen_claude_has_read_deny_for_each_secret" {
  gen
  [ "$status" -eq 0 ]
  while IFS= read -r p; do
    has_line "      \"Read(./$p)\"," || { echo "missing literal: $p"; false; }
    has_line "      \"Read(./**/$p)\"," || has_line "      \"Read(./**/$p)\"" || { echo "missing nested: $p"; false; }
  done << EOF
.env
.env.*
*.pem
*.key
id_rsa*
serviceAccount*.json
EOF
  grep -q -F '"Read(./*.pem)"' "$(settings)"
  grep -q -F '"Read(./**/*.pem)"' "$(settings)"
}

@test "gen_claude_has_no_allow" {
  gen
  [ "$status" -eq 0 ]
  [ "$(grep -c '"allow"' "$(settings)")" -eq 0 ]
  ! grep -q -i allow "$(settings)"
}

@test "gen_claude_output_is_valid_json_with_hostile_values" {
  printf 'forbid_command = a:b=c@d+e,f%%g/h\nforbid_command = x y.z-w_v --force\nsecret_path = a-b_c.d/e*f\n' >> "$CONF"
  gen
  [ "$status" -eq 0 ]
  json_valid "$(settings)"
  grep -q -F '"Bash(a:b=c@d+e,f%g/h)"' "$(settings)"
  grep -q -F '"Bash(a:b=c@d+e,f%g/h *)"' "$(settings)"
  grep -q -F '"Read(./**/a-b_c.d/e*f)"' "$(settings)"
}

@test "gen_claude_minimal_policy_valid_json" {
  minimal_conf
  gen
  [ "$status" -eq 0 ]
  json_valid "$(settings)"
  ! grep -q -i allow "$(settings)"
  # no comma before a closing bracket or brace
  ! tr -d '\n ' < "$(settings)" | grep -q -E ',[]}]'
}

@test "gen_respects_capabilities" {
  DCB_CAP_CLAUDE_SESSIONSTART_HOOK=no gen
  [ "$status" -eq 0 ]
  need "wrote .claude/settings.json"
  need "gap claude sessionstart-hook"
  ! grep -q '"hooks"' "$(settings)"
  ! grep -q 'SessionStart' "$(settings)"
  json_valid "$(settings)"
}

@test "gen_respects_capabilities_for_each_gate" {
  DCB_CAP_CLAUDE_BASH_DENY_EXACT=no DCB_CAP_CLAUDE_BASH_DENY_ARGS=no \
    DCB_CAP_CLAUDE_BASH_DENY_MIDWILDCARD=no DCB_CAP_CLAUDE_READ_DENY=no \
    DCB_CAP_CLAUDE_ASK_EDIT=no gen
  [ "$status" -eq 0 ]
  need "gap claude bash-deny-exact"
  need "gap claude bash-deny-args"
  need "gap claude bash-deny-midwildcard"
  need "gap claude read-deny"
  need "gap claude ask-edit"
  lack "gap claude sessionstart-hook"
  ! grep -q 'Bash(' "$(settings)"
  ! grep -q 'Read(' "$(settings)"
  ! grep -q 'Edit(' "$(settings)"
  ! grep -q '"ask"' "$(settings)"
  grep -q '"hooks"' "$(settings)"
  json_valid "$(settings)"
}

@test "gen_claude_midwildcard_for_fixed_flags" {
  gen
  [ "$status" -eq 0 ]
  has_line '      "Bash(git push * --force*)",'
  has_line '      "Bash(git reset * --hard*)",'
  has_line '      "Bash(git commit * --no-verify*)",'
  has_line '      "Bash(git commit * -n*)",'
  has_line '      "Bash(git push * -f*)",'
  # not a fixed flag: no mid-wildcard variant
  ! grep -q -F 'git clean * -fdx' "$(settings)"
  ! grep -q -F 'fly * deploy' "$(settings)"
}

@test "gen_claude_midwildcard_off_by_capability" {
  DCB_CAP_CLAUDE_BASH_DENY_MIDWILDCARD=no gen
  [ "$status" -eq 0 ]
  need "gap claude bash-deny-midwildcard"
  ! grep -q -F 'git push * --force*' "$(settings)"
  has_line '      "Bash(git push --force)",'
}

@test "gen_claude_refuses_invalid_policy" {
  printf 'forbid_command = rm "x"\n' >> "$CONF"
  gen
  [ "$status" -eq 1 ]
  [ ! -e "$OUT/.claude" ]
  # a policy that cannot be read
  run_script gen-claude.sh "$BATS_TEST_TMPDIR/missing.conf" "$OUT"
  [ "$status" -eq 1 ]
  [ ! -e "$OUT/.claude" ]
}

@test "gen_claude_skips_when_not_configured" {
  grep -v -E '^agent = claude$' "$CONF" > "$CONF.new"
  mv "$CONF.new" "$CONF"
  gen
  [ "$status" -eq 0 ]
  need "skip claude not-configured"
  [ ! -e "$OUT/.claude" ]
}

@test "gen_claude_refuses_symlinked_outdir_component" {
  outside="$BATS_TEST_TMPDIR/outside"
  mkdir -p "$outside"
  if ! ln -s "$outside" "$OUT/.claude" 2> /dev/null || [ ! -L "$OUT/.claude" ]; then
    skip "symlinks are not available on this system"
  fi
  gen
  [ "$status" -eq 1 ]
  [ -z "$(ls -A "$outside")" ]
}

@test "gen_claude_refuses_symlinked_settings_file" {
  outside="$BATS_TEST_TMPDIR/outside.json"
  : > "$outside"
  mkdir -p "$OUT/.claude"
  if ! ln -s "$outside" "$OUT/.claude/settings.json" 2> /dev/null || [ ! -L "$OUT/.claude/settings.json" ]; then
    skip "symlinks are not available on this system"
  fi
  gen
  [ "$status" -eq 1 ]
  [ ! -s "$outside" ]
}

@test "gen_claude_refuses_symlinked_outdir" {
  real="$BATS_TEST_TMPDIR/real out"
  mkdir -p "$real"
  if ! ln -s "$real" "$BATS_TEST_TMPDIR/link out" 2> /dev/null || [ ! -L "$BATS_TEST_TMPDIR/link out" ]; then
    skip "symlinks are not available on this system"
  fi
  run_script gen-claude.sh "$CONF" "$BATS_TEST_TMPDIR/link out"
  [ "$status" -eq 1 ]
  [ -z "$(ls -A "$real")" ]
}

@test "gen_claude_refuses_missing_outdir_and_bad_usage" {
  run_script gen-claude.sh "$CONF" "$BATS_TEST_TMPDIR/nope"
  [ "$status" -eq 1 ]
  [ ! -e "$BATS_TEST_TMPDIR/nope" ]
  run_script gen-claude.sh "$CONF"
  [ "$status" -eq 1 ]
}

@test "gen_claude_ask_has_the_12_guard_entries" {
  gen
  [ "$status" -eq 0 ]
  expected="$BATS_TEST_TMPDIR/expected-ask"
  cat > "$expected" << 'EOF'
      "Edit(./docs/ai/policy.conf)",
      "Edit(./.claude/settings.json)",
      "Edit(./.codex/**)",
      "Edit(./.cursor/**)",
      "Edit(./.cursorignore)",
      "Edit(./.githooks/**)",
      "Write(./docs/ai/policy.conf)",
      "Write(./.claude/settings.json)",
      "Write(./.codex/**)",
      "Write(./.cursor/**)",
      "Write(./.cursorignore)",
      "Write(./.githooks/**)"
EOF
  # the lines between "ask": [ and its closing bracket
  sed -n '/^    "ask": \[$/,/^    \]$/p' "$(settings)" | sed '1d;$d' > "$BATS_TEST_TMPDIR/actual-ask"
  diff "$expected" "$BATS_TEST_TMPDIR/actual-ask"
}

@test "gen_claude_has_the_session_start_hook" {
  gen
  [ "$status" -eq 0 ]
  grep -q -F '"command": "sh docs/ai/hooks/session-start.sh"' "$(settings)"
  grep -q -F '"$schema": "https://json.schemastore.org/claude-code-settings.json"' "$(settings)"
  lack_re '^gap '
}

@test "gen_claude_output_is_deterministic" {
  gen
  [ "$status" -eq 0 ]
  cp "$(settings)" "$BATS_TEST_TMPDIR/first.json"
  gen
  [ "$status" -eq 0 ]
  cmp "$BATS_TEST_TMPDIR/first.json" "$(settings)"
}

@test "gen_claude_output_format_lf_indent_and_mode" {
  gen
  [ "$status" -eq 0 ]
  # LF only, trailing newline, 2-space indentation (no tabs)
  ! grep -q "$(printf '\r')" "$(settings)"
  ! grep -q "$(printf '\t')" "$(settings)"
  [ "$(tail -c 1 "$(settings)" | od -An -tx1 | tr -d ' ')" = "0a" ]
  # key order: $schema, permissions (deny, then ask), hooks
  keys="$(grep -n -E '^  "|^    "(deny|ask)"' "$(settings)" | cut -d: -f2- | tr -d ' ' | tr '\n' ' ')"
  [ "$keys" = '"$schema":"https://json.schemastore.org/claude-code-settings.json", "permissions":{ "deny":[ "ask":[ "hooks":{ ' ]
  json_valid "$(settings)"
  # no temporary file left behind
  [ "$(ls -A "$OUT/.claude" | wc -l | tr -d ' ')" -eq 1 ]
  case "$(uname -s)" in
    MINGW* | MSYS* | CYGWIN*) ;;
    *) [ "$(ls -l "$(settings)" | cut -c1-10)" = "-rw-r--r--" ] ;;
  esac
}

@test "gen_claude_deny_has_no_duplicates_and_keeps_order" {
  printf 'forbid_command = git push --force\nforbid_command = git  push   -f\n' >> "$CONF"
  gen
  [ "$status" -eq 0 ]
  sed -n '/^    "deny": \[$/,/^    \]/p' "$(settings)" | sed '1d;$d' | sort | uniq -d > "$BATS_TEST_TMPDIR/dups"
  [ ! -s "$BATS_TEST_TMPDIR/dups" ]
  # policy order: the first command's entries come before the second's
  first="$(grep -n -F '"Bash(git push --force)"' "$(settings)" | cut -d: -f1)"
  second="$(grep -n -F '"Bash(git push -f)"' "$(settings)" | cut -d: -f1)"
  [ "$first" -lt "$second" ]
}

@test "gen_claude_overwrites_an_existing_settings_file" {
  mkdir -p "$OUT/.claude"
  printf 'old\n' > "$OUT/.claude/settings.json"
  gen
  [ "$status" -eq 0 ]
  ! grep -q '^old$' "$(settings)"
  json_valid "$(settings)"
}
