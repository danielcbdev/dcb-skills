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

@test "base_commands_without_branches_is_eleven_lines" {
  pol dcb_policy_base_commands
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | wc -l | tr -d ' ')" -eq 11 ]
}

# Spec 04 "Fixed base" lists, copied verbatim, in spec order.
@test "base_commands_match_spec_lists_in_order" {
  pol dcb_policy_base_commands main
  [ "$status" -eq 0 ]
  expected="$(cat <<'LIST'
git push --force
git push -f
git push --force-with-lease
git push --no-verify
git commit --no-verify
git commit -n
git merge --no-verify
git reset --hard
git clean -f
git clean -fd
git clean -fdx
git push origin main
git push origin HEAD:main
LIST
)"
  [ "$output" = "$expected" ]
}

@test "base_secrets_match_spec_list_in_order" {
  pol dcb_policy_base_secrets
  [ "$status" -eq 0 ]
  expected="$(cat <<'LIST'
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
LIST
)"
  [ "$output" = "$expected" ]
}

@test "read_exceptions_match_spec_list_in_order" {
  pol dcb_policy_read_exceptions
  [ "$status" -eq 0 ]
  expected="$(cat <<'LIST'
.env.example
.env.sample
.env.template
LIST
)"
  [ "$output" = "$expected" ]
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

# Keys of the policy (spec 04); scalar_and_list_key_constants pins the library constants.
DCB_POLICY_SCALARS_TEST="generator version language owner team mode verify integration_branch git_hooks"
DCB_POLICY_LISTS_TEST="protected_branch production forbid_command forbid_rule secret_path allow_missing_base agent"

# ---- dcb_policy_validate (Task 2) ----

VALID_CONF="$BATS_TEST_DIRNAME/../fixtures/policy/valid.conf"

# new_conf: copy the valid fixture to $CONF.
new_conf() {
  CONF="$BATS_TEST_TMPDIR/policy.conf"
  cp "$VALID_CONF" "$CONF"
}

# conf_drop <exact line>: remove that line from $CONF.
conf_drop() {
  grep -v -x -F -- "$1" "$CONF" > "$CONF.new" || true
  mv "$CONF.new" "$CONF"
}

# conf_add <line>: append a line to $CONF.
conf_add() {
  printf '%s\n' "$1" >> "$CONF"
}

# conf_set <key> <line>: drop the lines of scalar <key> and append <line>.
conf_set() {
  grep -v -E -- "^$1 = " "$CONF" > "$CONF.new" || true
  mv "$CONF.new" "$CONF"
  printf '%s\n' "$2" >> "$CONF"
}

validate() {
  pol dcb_policy_validate "$1"
}

# has_line <text>: $output contains exactly that line.
has_line() {
  printf '%s\n' "$output" | grep -x -F -q -- "$1"
}

# last_line_no: number of the last line of $CONF.
last_line_no() {
  wc -l < "$CONF" | tr -d ' '
}

# has <text>: $output contains the literal text.
has() {
  printf '%s\n' "$output" | grep -F -q -- "$1"
}

@test "policy_accepts_example" {
  new_conf
  validate "$CONF"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "policy_rejects_missing_file" {
  validate "$BATS_TEST_TMPDIR/nope.conf"
  [ "$status" -eq 1 ]
  has 'policy.conf:0: cannot read policy file'
}

@test "policy_rejects_unknown_key" {
  new_conf
  conf_add 'colour = red'
  validate "$CONF"
  [ "$status" -eq 1 ]
  has "unknown key 'colour'"
}

@test "policy_rejects_duplicate_scalar" {
  new_conf
  conf_add 'owner = Other'
  validate "$CONF"
  [ "$status" -eq 1 ]
  has "duplicate scalar key 'owner'"
}

@test "policy_rejects_empty_value" {
  new_conf
  conf_set verify 'verify ='
  validate "$CONF"
  [ "$status" -eq 1 ]
  has "empty value for 'verify'"
}

@test "policy_rejects_cr" {
  new_conf
  printf 'owner2 = x\r\n' >> "$CONF"
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'CR line ending; convert to LF'
}

@test "policy_rejects_control_char" {
  new_conf
  printf 'production = a\001b\n' >> "$CONF"
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'control character'
}

@test "policy_rejects_long_line" {
  new_conf
  printf 'secret_path = %0499d\n' 0 >> "$CONF"
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'line longer than 512 bytes'
}

@test "policy_accepts_line_of_512_bytes" {
  new_conf
  printf 'secret_path = %0498d\n' 0 >> "$CONF"
  [ "$(tail -n 1 "$CONF" | wc -c | tr -d ' ')" -eq 513 ]
  validate "$CONF"
  [ "$status" -eq 0 ]
}

@test "policy_rejects_quote_in_command" {
  new_conf
  conf_add 'forbid_command = rm "x"'
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'invalid character in command'
}

@test "policy_rejects_dollar_in_command" {
  new_conf
  conf_set verify 'verify = echo $HOME'
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'invalid character in command'
}

@test "policy_rejects_dotdot_in_secret_path" {
  new_conf
  conf_add 'secret_path = ../x'
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'secret_path must be a canonical relative path: ../x'
}

@test "policy_rejects_absolute_secret_path" {
  new_conf
  conf_add 'secret_path = /etc/x'
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'invalid secret_path'
}

@test "policy_rejects_double_slash_in_secret_path" {
  new_conf
  conf_add 'secret_path = a//b'
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'secret_path must be a canonical relative path: a//b'
}

# One message for every non-canonical shape: the canonical-path check decides, not substrings.
@test "policy_secret_path_dot_dot_and_slash_forms_share_the_canonical_message" {
  for v in '//' '..' 'a/../b' '../x' 'a//b' '//x'; do
    new_conf
    conf_add "secret_path = $v"
    validate "$CONF"
    [ "$status" -eq 1 ] || { echo "accepted: $v"; false; }
    has "secret_path must be a canonical relative path: $v"
  done
}

@test "policy_secret_path_dot_dot_inside_a_component_is_accepted" {
  for v in 'a..b' '..a' 'a../b' 'x/..y/z'; do
    new_conf
    conf_add "secret_path = $v"
    validate "$CONF"
    [ "$status" -eq 0 ] || { echo "rejected: $v"; echo "$output"; false; }
  done
}

@test "policy_secret_path_keeps_its_own_message_for_absolute_and_charset" {
  new_conf
  conf_add 'secret_path = /etc/x'
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'invalid secret_path (letters, digits and - _ . / * only; relative)'
  new_conf
  conf_add 'secret_path = a b'
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'invalid secret_path (letters, digits and - _ . / * only; relative)'
}

@test "policy_rejects_non_canonical_secret_paths" {
  for v in './x' 'a/./b' 'a/.' '.' 'a/' 'dir/' './' 'a/../b' 'a/..'; do
    new_conf
    conf_add "secret_path = $v"
    validate "$CONF"
    [ "$status" -eq 1 ] || { echo "accepted: $v"; false; }
    printf '%s\n' "$output" | grep -q -F "secret_path" || { echo "no secret_path error for: $v"; false; }
  done
  new_conf
  conf_add 'secret_path = ./x'
  validate "$CONF"
  has "policy.conf:$(grep -n -F 'secret_path = ./x' "$CONF" | cut -d: -f1): secret_path must be a canonical relative path: ./x"
}

@test "policy_accepts_canonical_secret_paths" {
  for v in 'dir/**' '**/.env' '.env' '.env.*' 'a/b.c/d*' '*.pem'; do
    new_conf
    conf_add "secret_path = $v"
    validate "$CONF"
    [ "$status" -eq 0 ] || { echo "rejected: $v"; echo "$output"; false; }
  done
}

@test "policy_rejects_missing_base_command" {
  new_conf
  conf_drop 'forbid_command = git reset --hard'
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'base forbid_command missing: git reset --hard'
}

@test "policy_rejects_missing_base_secret" {
  new_conf
  conf_drop 'secret_path = *.pem'
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'base secret_path missing: *.pem'
}

@test "policy_rejects_missing_per_branch_push_rule" {
  new_conf
  conf_drop 'forbid_command = git push origin HEAD:main'
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'base forbid_command missing: git push origin HEAD:main'
}

@test "policy_accepts_allow_missing_base" {
  new_conf
  conf_drop 'forbid_command = git reset --hard'
  conf_add 'allow_missing_base = git reset --hard'
  validate "$CONF"
  [ "$status" -eq 0 ]
}

@test "policy_rejects_allow_missing_base_non_base" {
  new_conf
  conf_add 'allow_missing_base = fly deploy'
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'allow_missing_base is not a base item: fly deploy'
}

@test "policy_rejects_integration_in_protected" {
  new_conf
  conf_set integration_branch 'integration_branch = main'
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'integration_branch is also protected'
}

@test "policy_rejects_branch_starting_with_dash" {
  new_conf
  conf_set integration_branch 'integration_branch = -x'
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'invalid branch name'
}

@test "policy_rejects_invalid_branch_name" {
  new_conf
  conf_add 'protected_branch = a..b'
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'invalid branch name'
}

@test "policy_branch_check_ignores_caller_repo" {
  new_conf
  conf_add 'protected_branch = @{-1}'
  make_repo policy
  run "$DCB_SH" -c 'cd "$1" && DCB_LIB="$2/scripts/lib" && . "$DCB_LIB/common.sh" && . "$DCB_LIB/policy.sh" && dcb_policy_validate "$3"' sh "$REPO" "$SKILL_DIR" "$CONF"
  [ "$status" -eq 1 ]
  has 'invalid branch name'
}

@test "policy_reports_all_errors_with_line_numbers" {
  CONF="$BATS_TEST_TMPDIR/bad.conf"
  printf '%s\n' '# header' 'version = 1' 'colour = red' 'language = pt-BR' 'team = nobody' 'mode = build' 'owner = x' 'verify = make' 'agent = vim' > "$CONF"
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'policy.conf:3:'
  has 'policy.conf:5:'
  has 'policy.conf:9:'
}

@test "policy_messages_use_literal_policy_conf_prefix" {
  new_conf
  conf_add 'colour = red'
  validate "$CONF"
  has 'policy.conf:'
  ! printf '%s\n' "$output" | grep -F -q -- "$BATS_TEST_TMPDIR" || false
}

@test "policy_owner_length_in_chars" {
  new_conf
  _o=""
  _i=0
  while [ "$_i" -lt 80 ]; do
    _o="$_o$(printf '\303\251')"
    _i=$((_i + 1))
  done
  conf_set owner "owner = $_o"
  validate "$CONF"
  [ "$status" -eq 0 ]
  conf_set owner "owner = ${_o}$(printf '\303\251')"
  validate "$CONF"
  [ "$status" -eq 1 ]
  has_line "policy.conf:$(last_line_no): owner longer than 80 characters"
}

# rep_chars <char> <n>: print <char> repeated <n> times (the char may be multibyte), no newline.
rep_chars() {
  local _i=0 _s=""
  while [ "$_i" -lt "$2" ]; do
    _s="$_s$1"
    _i=$((_i + 1))
  done
  printf '%s' "$_s"
}

@test "policy_rejects_eleven_production_values" {
  new_conf
  # The fixture holds 2 production values; 8 more make 10 (valid), one more makes 11.
  _i=1
  while [ "$_i" -le 8 ]; do
    conf_add "production = extra $_i"
    _i=$((_i + 1))
  done
  validate "$CONF"
  [ "$status" -eq 0 ]
  conf_add "production = extra 9"
  validate "$CONF"
  [ "$status" -eq 1 ]
  has_line "policy.conf:$(last_line_no): more than 10 production values"
}

@test "policy_rejects_eleven_forbid_rule_values" {
  new_conf
  _i=1
  while [ "$_i" -le 9 ]; do
    conf_add "forbid_rule = rule $_i"
    _i=$((_i + 1))
  done
  validate "$CONF"
  [ "$status" -eq 0 ]
  conf_add "forbid_rule = rule 10"
  validate "$CONF"
  [ "$status" -eq 1 ]
  has_line "policy.conf:$(last_line_no): more than 10 forbid_rule values"
}

@test "policy_duplicate_values_do_not_count_toward_the_limit" {
  new_conf
  _i=1
  while [ "$_i" -le 8 ]; do
    conf_add "production = extra $_i"
    _i=$((_i + 1))
  done
  conf_add "production = extra 1"
  validate "$CONF"
  [ "$status" -eq 0 ]
  has 'warning: duplicate value'
}

@test "policy_rejects_121_char_free_text_value" {
  new_conf
  conf_set production "production = $(rep_chars a 121)"
  validate "$CONF"
  [ "$status" -eq 1 ]
  has_line "policy.conf:$(last_line_no): production value longer than 120 characters"
  new_conf
  conf_add "forbid_rule = $(rep_chars a 121)"
  validate "$CONF"
  [ "$status" -eq 1 ]
  has_line "policy.conf:$(last_line_no): forbid_rule value longer than 120 characters"
}

@test "policy_free_text_byte_caps" {
  new_conf
  # 80 three-byte characters = 240 bytes: valid for production and forbid_rule, too long for owner.
  _e="$(printf '\342\202\254')"
  conf_set production "production = $(rep_chars "$_e" 80)"
  conf_add "forbid_rule = $(rep_chars "$_e" 80)"
  validate "$CONF"
  [ "$status" -eq 0 ]
  conf_set production "production = $(rep_chars "$_e" 81)"
  validate "$CONF"
  [ "$status" -eq 1 ]
  has_line "policy.conf:$(last_line_no): production value longer than 240 bytes"
  new_conf
  conf_add "forbid_rule = $(rep_chars "$_e" 81)"
  validate "$CONF"
  [ "$status" -eq 1 ]
  has_line "policy.conf:$(last_line_no): forbid_rule value longer than 240 bytes"
  new_conf
  conf_set owner "owner = $(rep_chars "$_e" 53)"
  validate "$CONF"
  [ "$status" -eq 0 ]
  conf_set owner "owner = $(rep_chars "$_e" 54)"
  validate "$CONF"
  [ "$status" -eq 1 ]
  has_line "policy.conf:$(last_line_no): owner longer than 160 bytes"
}

@test "policy_bare_continuation_bytes_are_capped_by_bytes" {
  new_conf
  conf_set production "production = $(rep_chars "$(printf '\200')" 400)"
  validate "$CONF"
  [ "$status" -eq 1 ]
  has_line "policy.conf:$(last_line_no): production value longer than 240 bytes"
}

@test "policy_accepts_ten_values_of_120_chars" {
  new_conf
  grep -v -E -- '^(production|forbid_rule) = ' "$CONF" > "$CONF.new"
  mv "$CONF.new" "$CONF"
  _i=0
  while [ "$_i" -lt 10 ]; do
    conf_add "production = $_i$(rep_chars b 119)"
    conf_add "forbid_rule = $_i$(rep_chars c 119)"
    _i=$((_i + 1))
  done
  validate "$CONF"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "policy_free_text_limit_counts_characters_not_bytes" {
  new_conf
  conf_set production "production = $(rep_chars "$(printf '\303\251')" 120)"
  validate "$CONF"
  [ "$status" -eq 0 ]
  conf_set production "production = $(rep_chars "$(printf '\303\251')" 121)"
  validate "$CONF"
  [ "$status" -eq 1 ]
  has_line "policy.conf:$(last_line_no): production value longer than 120 characters"
}

@test "policy_rejects_bad_language" {
  new_conf
  conf_set language 'language = pt_BR'
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'invalid language'
  conf_set language 'language = p'
  validate "$CONF"
  [ "$status" -eq 1 ]
  conf_set language 'language = pt-B'
  validate "$CONF"
  [ "$status" -eq 1 ]
  conf_set language 'language = en-123456789'
  validate "$CONF"
  [ "$status" -eq 1 ]
  conf_set language 'language = zh-Hant-TW'
  validate "$CONF"
  [ "$status" -eq 0 ]
}

@test "policy_rejects_bad_generator" {
  new_conf
  conf_set generator 'generator = dcb-ai-setup@1.0'
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'invalid generator'
}

@test "policy_accepts_prerelease_generator" {
  new_conf
  conf_set generator 'generator = dcb-ai-setup@1.2.3-rc.1'
  validate "$CONF"
  [ "$status" -eq 0 ]
}

@test "policy_rejects_unknown_agent" {
  new_conf
  conf_add 'agent = vim'
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'invalid agent'
}

@test "policy_rejects_bad_enums" {
  new_conf
  conf_set team 'team = group'
  conf_set mode 'mode = fast'
  conf_set git_hooks 'git_hooks = maybe'
  conf_set version 'version = 2'
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'invalid team'
  has 'invalid mode'
  has 'invalid git_hooks'
  has 'invalid version'
}

@test "policy_empty_file_reports_required" {
  CONF="$BATS_TEST_TMPDIR/empty.conf"
  printf '# only a comment\n' > "$CONF"
  validate "$CONF"
  [ "$status" -eq 1 ]
  [ "$(printf '%s\n' "$output" | grep -c -F 'missing required key')" -eq 12 ]
}

@test "policy_duplicate_list_value_warns" {
  new_conf
  conf_add 'protected_branch = main'
  validate "$CONF"
  [ "$status" -eq 0 ]
  has 'warning'
  has "protected_branch"
  has "main"
}

@test "policy_normalizes_spaces_in_commands" {
  new_conf
  conf_drop 'forbid_command = git reset --hard'
  conf_add 'forbid_command = git   reset  --hard'
  validate "$CONF"
  [ "$status" -eq 0 ]
  pol dcb_policy_list "$CONF" forbid_command
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" | grep -qxF 'git reset --hard'
  [ -z "$(printf '%s\n' "$output" | grep -F '  ' || true)" ]
}

@test "policy_readers_return_validated_values" {
  new_conf
  conf_set verify 'verify =   make    verify  '
  conf_drop 'forbid_command = git reset --hard'
  conf_add 'forbid_command = git   reset   --hard'
  conf_add 'forbid_command = git reset --hard'
  conf_add 'forbid_command = make    deploy   prod'
  conf_add 'forbid_command = make deploy prod'
  conf_add 'allow_missing_base = git   clean    -fdx'
  conf_add 'allow_missing_base = git clean -fdx'
  conf_add 'agent = claude'
  validate "$CONF"
  [ "$status" -eq 0 ]
  pol dcb_policy_get "$CONF" verify
  [ "$output" = 'make verify' ]
  pol dcb_policy_list "$CONF" allow_missing_base
  [ "$output" = 'git clean -fdx' ]
  pol dcb_policy_list "$CONF" forbid_command
  [ "$(printf '%s\n' "$output" | grep -cxF 'git reset --hard')" -eq 1 ]
  [ "$(printf '%s\n' "$output" | grep -cxF 'make deploy prod')" -eq 1 ]
  pol dcb_policy_list "$CONF" agent
  [ "$output" = "$(printf 'claude\ncodex\ncursor')" ]
  pol dcb_policy_get "$CONF" owner
  [ "$output" = 'Example Owner' ]
  # Every scalar and list key: non-empty, lists without duplicates, commands without space runs.
  for key in $DCB_POLICY_SCALARS_TEST; do
    pol dcb_policy_get "$CONF" "$key"
    [ "$status" -eq 0 ]
    [ -n "$output" ]
    [ -z "$(printf '%s\n' "$output" | grep -F '  ' || true)" ]
  done
  for key in $DCB_POLICY_LISTS_TEST; do
    pol dcb_policy_list "$CONF" "$key"
    [ "$status" -eq 0 ]
    [ -n "$output" ]
    [ "$(printf '%s\n' "$output" | sort | uniq -d | wc -l | tr -d ' ')" -eq 0 ]
    [ -z "$(printf '%s\n' "$output" | grep -F '  ' || true)" ]
  done
}

@test "policy_rejects_utf8_bom" {
  new_conf
  { printf '\357\273\277'; cat "$VALID_CONF"; } > "$CONF"
  validate "$CONF"
  [ "$status" -eq 1 ]
  has 'policy.conf:1: UTF-8 BOM; remove it'
  # Only the first bytes of the file count as a BOM.
  new_conf
  printf 'production = a\357\273\277b\n' >> "$CONF"
  validate "$CONF"
  if has 'UTF-8 BOM'; then
    false
  fi
}

@test "policy_rejects_unicode_format_controls_in_free_text" {
  for bytes in '\330\234' '\341\240\216' '\342\200\213' '\342\200\214' '\342\200\215' '\342\200\216' '\342\200\217' \
      '\342\200\252' '\342\200\253' '\342\200\254' '\342\200\255' '\342\200\256' \
      '\342\201\240' '\342\201\241' '\342\201\242' '\342\201\243' '\342\201\244' \
      '\342\201\246' '\342\201\247' '\342\201\250' '\342\201\251' '\357\273\277'; do
    control="$(printf '%b' "$bytes")"
    for key in owner production forbid_rule; do
      new_conf
      conf_set "$key" "$key = a${control}b"
      validate "$CONF"
      [ "$status" -eq 1 ]
      has_line "policy.conf:$(last_line_no): Unicode format control in $key"
    done
  done
}

@test "policy_preserves_printable_unicode_in_free_text" {
  printable="$(printf 'Revis\303\243o \342\202\254')"
  for key in owner production forbid_rule; do
    new_conf
    conf_set "$key" "$key = $printable"
    validate "$CONF"
    [ "$status" -eq 0 ]
    pol dcb_policy_get "$CONF" "$key"
    [ "$output" = "$printable" ]
  done
}

# Injection-gate tables: every character of the spec 04 forbidden list (plus a non-ASCII byte).
FORBIDDEN_CHARS=('"' '`' '$' ';' '|' '&' '<' '>' '\' '*' '?' '(' ')' '{' '}' '[' ']' '!' '#' "'" 'é')

# reject_key <key> <value>: $CONF gets "<key> = <value>" appended (after dropping a scalar <key>);
# fails, printing the value, when validation accepts it.
reject_key() {
  new_conf
  case "$1" in
    verify | integration_branch) conf_set "$1" "$1 = $2" ;;
    *) conf_add "$1 = $2" ;;
  esac
  validate "$CONF"
  if [ "$status" -eq 0 ]; then
    printf 'ACCEPTED %s = %s\n' "$1" "$2" >&2
    return 1
  fi
}

@test "policy_command_charset_rejects_forbidden_chars" {
  for c in "${FORBIDDEN_CHARS[@]}"; do
    reject_key forbid_command "a${c}b"
    reject_key verify "a${c}b"
  done
}

@test "policy_command_charset_rejects_nul_cr_and_control_bytes" {
  for key in forbid_command verify; do
    new_conf
    printf '%s = git\000;id\n' "$key" >> "$CONF"
    validate "$CONF"
    [ "$status" -eq 1 ]
    has 'control character (NUL)'
    new_conf
    printf '%s = git\r;id\n' "$key" >> "$CONF"
    validate "$CONF"
    [ "$status" -eq 1 ]
    has 'CR line ending'
    new_conf
    printf '%s = a\033b\n' "$key" >> "$CONF"
    validate "$CONF"
    [ "$status" -eq 1 ]
    has 'control character'
  done
}

@test "policy_nul_in_free_text_is_rejected_with_line_number" {
  new_conf
  printf 'owner2 = ok\n' >> "$CONF"
  printf 'production = a\000b\n' >> "$CONF"
  validate "$CONF"
  [ "$status" -eq 1 ]
  has "policy.conf:$(($(wc -l < "$VALID_CONF") + 2)): control character (NUL)"
}

@test "policy_secret_path_charset_rejects_forbidden_chars" {
  for c in "${FORBIDDEN_CHARS[@]}" ' '; do
    case "$c" in '*') continue ;; esac
    reject_key secret_path "a${c}b"
  done
  new_conf
  printf 'secret_path = a\000b\n' >> "$CONF"
  validate "$CONF"
  [ "$status" -eq 1 ]
}

@test "policy_branch_charset_rejects_forbidden_chars" {
  for c in "${FORBIDDEN_CHARS[@]}" ' '; do
    reject_key integration_branch "a${c}b"
    reject_key protected_branch "a${c}b"
  done
  reject_key integration_branch '@'
  reject_key protected_branch '@'
  reject_key protected_branch 'x"$(id)`id`;|&<>'
  has 'invalid branch name: '
}

@test "policy_branch_charset_accepts_slash_dot_dash" {
  new_conf
  conf_set integration_branch 'integration_branch = release/1.2_x-y'
  validate "$CONF"
  [ "$status" -eq 0 ]
}

@test "policy_accepts_tab_in_value" {
  new_conf
  printf 'production =\tTab\there\n' >> "$CONF"
  validate "$CONF"
  [ "$status" -eq 0 ]
}

@test "policy_readers_and_validator_accept_path_with_equals" {
  mkdir "$BATS_TEST_TMPDIR/a=b"
  cp "$VALID_CONF" "$BATS_TEST_TMPDIR/a=b/policy.conf"
  # A relative "a=b/policy.conf" would be an awk assignment operand if handed to awk.
  cd "$BATS_TEST_TMPDIR"
  pol dcb_policy_validate "a=b/policy.conf"
  [ "$status" -eq 0 ]
  pol dcb_policy_get "a=b/policy.conf" owner
  [ "$status" -eq 0 ]
  [ "$output" = 'Example Owner' ]
  pol dcb_policy_list "a=b/policy.conf" forbid_command
  [ "$status" -eq 0 ]
  got="$output"
  pol dcb_policy_list "$VALID_CONF" forbid_command
  [ "$status" -eq 0 ]
  [ -n "$got" ]
  [ "$output" = "$got" ]
}

@test "policy_readers_fail_on_missing_file" {
  pol dcb_policy_get "$BATS_TEST_TMPDIR/nope.conf" owner
  [ "$status" -eq 1 ]
  has 'cannot read policy file'
  pol dcb_policy_list "$BATS_TEST_TMPDIR/nope.conf" agent
  [ "$status" -eq 1 ]
  has 'cannot read policy file'
}

@test "base_commands_work_with_equals_in_lib_path" {
  mkdir -p "$BATS_TEST_TMPDIR/a=b"
  cp -R "$SKILL_DIR/scripts" "$BATS_TEST_TMPDIR/a=b/scripts"
  cd "$BATS_TEST_TMPDIR"
  run "$DCB_SH" -c 'DCB_LIB="a=b/scripts/lib"; export DCB_LIB; . "$DCB_LIB/common.sh"; . "$DCB_LIB/policy.sh"; dcb_policy_base_commands main'
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | tail -n 1)" = 'git push origin HEAD:main' ]
}
