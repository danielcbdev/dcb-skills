#!/usr/bin/env bats
# Unit tests for skills/dcb-ai-setup/scripts/policy-write.sh (canonical policy writer).
# The script runs in the shell under test ($DCB_SH: sh, dash, bash...).

load ../helpers/common

# min_answers: a minimal valid set of answers (no base items) into $ANS.
min_answers() {
  ANS="$BATS_TEST_TMPDIR/answers.txt"
  printf '%s\n' \
    'language = pt-BR' \
    'owner = Example Owner' \
    'team = solo' \
    'mode = maintenance' \
    'verify = make verify' \
    'integration_branch = develop' \
    'protected_branch = main' \
    'production = Fly.io app pedidos-api' \
    'forbid_rule = Migrations only against the local database' \
    'git_hooks = yes' \
    'agent = claude' \
    'agent = codex' > "$ANS"
}

# pw <out> [args...]: run policy-write.sh with $ANS on stdin.
pw() {
  local out="$1"
  shift
  run "$DCB_SH" "$SKILL_DIR/scripts/policy-write.sh" "$out" "$@" < "$ANS"
}

# validate <file>: run dcb_policy_validate in the shell under test.
validate() {
  run "$DCB_SH" -c 'DCB_LIB="$1/scripts/lib"; export DCB_LIB; . "$DCB_LIB/common.sh"; . "$DCB_LIB/policy.sh"; dcb_policy_validate "$2"' sh "$SKILL_DIR" "$1"
}

# leftovers <dir>: print any .dcb-policy.* entry in <dir>.
leftovers() {
  find "$1" -name '.dcb-policy.*' -print
}

@test "policy_write_adds_base" {
  min_answers
  OUT="$BATS_TEST_TMPDIR/policy.conf"
  pw "$OUT"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  while IFS= read -r item; do
    [ -n "$item" ] || continue
    grep -Fxq -- "forbid_command = $item" "$OUT"
  done < "$SKILL_DIR/scripts/data/base-forbid-commands.txt"
  while IFS= read -r item; do
    [ -n "$item" ] || continue
    grep -Fxq -- "secret_path = $item" "$OUT"
  done < "$SKILL_DIR/scripts/data/base-secret-paths.txt"
  grep -Fxq "generator = dcb-ai-setup@$(cat "$SKILL_DIR/VERSION")" "$OUT"
  grep -Fxq 'version = 1' "$OUT"
}

@test "policy_write_adds_protected_push_rules" {
  min_answers
  printf '%s\n' 'protected_branch = release' >> "$ANS"
  OUT="$BATS_TEST_TMPDIR/policy.conf"
  pw "$OUT"
  [ "$status" -eq 0 ]
  grep -Fxq 'forbid_command = git push origin release' "$OUT"
  grep -Fxq 'forbid_command = git push origin HEAD:release' "$OUT"
  grep -Fxq 'forbid_command = git push origin main' "$OUT"
}

@test "policy_write_orders_keys" {
  ANS="$BATS_TEST_TMPDIR/answers.txt"
  printf '%s\n' \
    'agent = codex' \
    'git_hooks = no' \
    'protected_branch = main' \
    'forbid_rule = Be careful' \
    'mode = build' \
    'owner = Example Owner' \
    'secret_path = config/secrets.yml' \
    'language = en' \
    'integration_branch = develop' \
    'forbid_command = make deploy' \
    'team = team' \
    'production = prod db' \
    'verify = make verify' \
    'agent = claude' \
    'allow_missing_base = git clean -fdx' > "$ANS"
  OUT="$BATS_TEST_TMPDIR/policy.conf"
  pw "$OUT"
  [ "$status" -eq 0 ]
  head -n 1 "$OUT" > "$BATS_TEST_TMPDIR/first"
  [ "$(cat "$BATS_TEST_TMPDIR/first")" = "# dcb-ai-setup policy · agents' configs are generated from this file" ]
  keys="$(awk '
    /^#/ || NF == 0 { next }
    { if ($1 != last) { printf "%s ", $1; last = $1 } }
  ' "$OUT")"
  [ "$keys" = "generator version language owner team mode verify integration_branch protected_branch production forbid_command forbid_rule secret_path allow_missing_base git_hooks agent " ]
  # List values keep input order.
  [ "$(grep '^agent = ' "$OUT")" = "$(printf 'agent = codex\nagent = claude')" ]
  # User extras come after the base.
  [ "$(grep '^forbid_command = ' "$OUT" | tail -n 1)" = "forbid_command = make deploy" ]
  [ "$(grep '^secret_path = ' "$OUT" | tail -n 1)" = "secret_path = config/secrets.yml" ]
}

@test "policy_write_output_validates" {
  min_answers
  OUT="$BATS_TEST_TMPDIR/policy.conf"
  pw "$OUT"
  [ "$status" -eq 0 ]
  validate "$OUT"
  [ "$status" -eq 0 ]
}

@test "policy_write_rejects_invalid_input_and_writes_nothing" {
  min_answers
  grep -v '^owner' "$ANS" > "$ANS.2"
  printf '%s\n' 'owner=' >> "$ANS.2"
  mv "$ANS.2" "$ANS"
  OUT="$BATS_TEST_TMPDIR/policy.conf"
  pw "$OUT"
  [ "$status" -eq 1 ]
  case "$output" in
    *"policy.conf:"*"empty value for 'owner'"*) ;;
    *) printf 'unexpected output: %s\n' "$output" >&2; false ;;
  esac
  [ ! -e "$OUT" ]
  [ -z "$(leftovers "$BATS_TEST_TMPDIR")" ]
}

@test "policy_write_leaves_existing_out_untouched_on_error" {
  min_answers
  OUT="$BATS_TEST_TMPDIR/policy.conf"
  printf 'precious\n' > "$OUT"
  grep -v '^owner' "$ANS" > "$ANS.2"
  printf '%s\n' 'owner =' >> "$ANS.2"
  mv "$ANS.2" "$ANS"
  pw "$OUT"
  [ "$status" -eq 1 ]
  [ "$(cat "$OUT")" = "precious" ]
  [ -z "$(leftovers "$BATS_TEST_TMPDIR")" ]
}

@test "policy_write_refuses_symlink_out" {
  min_answers
  mkdir "$BATS_TEST_TMPDIR/d"
  printf 'target\n' > "$BATS_TEST_TMPDIR/d/real"
  ln -s real "$BATS_TEST_TMPDIR/d/policy.conf"
  pw "$BATS_TEST_TMPDIR/d/policy.conf"
  [ "$status" -eq 1 ]
  [ -L "$BATS_TEST_TMPDIR/d/policy.conf" ]
  [ "$(cat "$BATS_TEST_TMPDIR/d/real")" = "target" ]
  [ -z "$(leftovers "$BATS_TEST_TMPDIR/d")" ]
}

@test "policy_write_refuses_bad_out" {
  min_answers
  mkdir "$BATS_TEST_TMPDIR/adir"
  pw "$BATS_TEST_TMPDIR/adir"
  [ "$status" -eq 1 ]
  [ -z "$(leftovers "$BATS_TEST_TMPDIR/adir")" ]
  pw "$BATS_TEST_TMPDIR/missing-parent/policy.conf"
  [ "$status" -eq 1 ]
  [ ! -e "$BATS_TEST_TMPDIR/missing-parent" ]
  run "$DCB_SH" "$SKILL_DIR/scripts/policy-write.sh" < "$ANS"
  [ "$status" -eq 1 ]
}

@test "policy_write_rejects_unknown_key" {
  min_answers
  printf '%s\n' '# note' '' 'bogus = 1' >> "$ANS"
  OUT="$BATS_TEST_TMPDIR/policy.conf"
  pw "$OUT"
  [ "$status" -eq 1 ]
  case "$output" in
    *"answers:15: unknown key 'bogus'"*) ;;
    *) printf 'unexpected output: %s\n' "$output" >&2; false ;;
  esac
  [ ! -e "$OUT" ]
  [ -z "$(leftovers "$BATS_TEST_TMPDIR")" ]
}

@test "policy_write_rejects_control_char_in_answers" {
  min_answers
  OUT="$BATS_TEST_TMPDIR/policy.conf"
  # CR line ending on line 2.
  printf 'language = pt-BR\nowner = Example\r\nteam = solo\n' > "$ANS"
  pw "$OUT"
  [ "$status" -eq 1 ]
  case "$output" in
    *"answers:2: control character"*) ;;
    *) printf 'unexpected output: %s\n' "$output" >&2; false ;;
  esac
  [ ! -e "$OUT" ]
  # NUL byte.
  printf 'language = pt-BR\nowner = Exa\000mple\nteam = solo\n' > "$ANS"
  pw "$OUT"
  [ "$status" -eq 1 ]
  case "$output" in
    *"answers:2: control character"*) ;;
    *) printf 'unexpected output: %s\n' "$output" >&2; false ;;
  esac
  [ ! -e "$OUT" ]
  # ESC byte.
  printf 'language = pt-BR\nowner = Exa\033mple\n' > "$ANS"
  pw "$OUT"
  [ "$status" -eq 1 ]
  case "$output" in
    *"answers:2: control character"*) ;;
    *) printf 'unexpected output: %s\n' "$output" >&2; false ;;
  esac
  [ ! -e "$OUT" ]
  [ -z "$(leftovers "$BATS_TEST_TMPDIR")" ]
}

@test "policy_write_tolerates_tab_in_answers" {
  min_answers
  grep -v '^verify = ' "$ANS" > "$ANS.2"
  printf 'verify\t=\tmake\tverify\n' >> "$ANS.2"
  mv "$ANS.2" "$ANS"
  OUT="$BATS_TEST_TMPDIR/policy.conf"
  pw "$OUT"
  [ "$status" -eq 0 ]
  grep -Fxq 'verify = make verify' "$OUT"
}

@test "policy_write_is_idempotent" {
  min_answers
  OUT="$BATS_TEST_TMPDIR/policy.conf"
  pw "$OUT"
  [ "$status" -eq 0 ]
  cp "$OUT" "$BATS_TEST_TMPDIR/first.conf"
  pw "$OUT"
  [ "$status" -eq 0 ]
  cmp "$OUT" "$BATS_TEST_TMPDIR/first.conf"
  # Exact duplicate list values are dropped.
  printf '%s\n' 'agent = claude' 'production = Fly.io app pedidos-api' >> "$ANS"
  pw "$OUT"
  [ "$status" -eq 0 ]
  cmp "$OUT" "$BATS_TEST_TMPDIR/first.conf"
}

@test "policy_write_ignores_generator_and_version_in_input" {
  min_answers
  printf '%s\n' 'generator = evil@9.9.9' 'version = 7' >> "$ANS"
  OUT="$BATS_TEST_TMPDIR/policy.conf"
  pw "$OUT"
  [ "$status" -eq 0 ]
  grep -Fxq "generator = dcb-ai-setup@$(cat "$SKILL_DIR/VERSION")" "$OUT"
  grep -Fxq 'version = 1' "$OUT"
  [ "$(grep -c '^generator' "$OUT")" -eq 1 ]
  [ "$(grep -c '^version' "$OUT")" -eq 1 ]
}

@test "policy_write_honours_allow_missing_base" {
  min_answers
  printf '%s\n' 'allow_missing_base = git clean -fdx' 'allow_missing_base = *.jks' >> "$ANS"
  OUT="$BATS_TEST_TMPDIR/policy.conf"
  pw "$OUT"
  [ "$status" -eq 0 ]
  ! grep -Fxq 'forbid_command = git clean -fdx' "$OUT" || false
  ! grep -Fxq 'secret_path = *.jks' "$OUT" || false
  grep -Fxq 'forbid_command = git clean -fd' "$OUT"
  grep -Fxq 'allow_missing_base = git clean -fdx' "$OUT"
  validate "$OUT"
  [ "$status" -eq 0 ]
}

@test "policy_write_reports_validation_errors_with_canonical_lines" {
  min_answers
  grep -v '^language' "$ANS" > "$ANS.2"
  printf '%s\n' 'language = xx_YY' >> "$ANS.2"
  mv "$ANS.2" "$ANS"
  OUT="$BATS_TEST_TMPDIR/policy.conf"
  pw "$OUT"
  [ "$status" -eq 1 ]
  # Canonical file: header (1), generator (2), version (3), language (4).
  case "$output" in
    *"policy.conf:4: invalid language"*) ;;
    *) printf 'unexpected output: %s\n' "$output" >&2; false ;;
  esac
  [ ! -e "$OUT" ]
  [ -z "$(leftovers "$BATS_TEST_TMPDIR")" ]
}

@test "policy_write_works_with_relative_out" {
  min_answers
  cd "$BATS_TEST_TMPDIR"
  pw "policy.conf"
  [ "$status" -eq 0 ]
  [ -f "$BATS_TEST_TMPDIR/policy.conf" ]
  [ -z "$(leftovers "$BATS_TEST_TMPDIR")" ]
}

@test "policy_write_handles_leading_dash_out" {
  min_answers
  mkdir "$BATS_TEST_TMPDIR/w"
  cd "$BATS_TEST_TMPDIR/w"
  pw "-x"
  [ "$status" -eq 0 ]
  [ -f "$BATS_TEST_TMPDIR/w/-x" ]
  [ -z "$(leftovers "$BATS_TEST_TMPDIR/w")" ]
  mkdir -- "-d"
  pw "-d/policy.conf"
  [ "$status" -eq 0 ]
  [ -f "$BATS_TEST_TMPDIR/w/-d/policy.conf" ]
  [ -z "$(leftovers "$BATS_TEST_TMPDIR/w/-d")" ]
}

@test "policy_write_rechecks_symlink_out_before_rename" {
  min_answers
  mkdir "$BATS_TEST_TMPDIR/r"
  OUT="$BATS_TEST_TMPDIR/r/policy.conf"
  printf 'victim\n' > "$BATS_TEST_TMPDIR/r/victim"
  mkfifo "$BATS_TEST_TMPDIR/fifo"
  "$DCB_SH" "$SKILL_DIR/scripts/policy-write.sh" "$OUT" < "$BATS_TEST_TMPDIR/fifo" > "$BATS_TEST_TMPDIR/log" 2>&1 &
  pid=$!
  exec 9> "$BATS_TEST_TMPDIR/fifo"
  # The temp dir exists before the script reads stdin: wait for it, then swap OUT for a symlink.
  n=0
  while [ -z "$(leftovers "$BATS_TEST_TMPDIR/r")" ] && [ "$n" -lt 100 ]; do
    sleep 0.1
    n=$((n + 1))
  done
  ln -s victim "$OUT"
  cat "$ANS" >&9
  exec 9>&-
  rc=0
  wait "$pid" || rc=$?
  [ "$rc" -eq 1 ]
  [ -L "$OUT" ]
  [ "$(cat "$BATS_TEST_TMPDIR/r/victim")" = "victim" ]
  [ -z "$(leftovers "$BATS_TEST_TMPDIR/r")" ]
}

@test "policy_write_works_with_equals_in_out_path" {
  min_answers
  cd "$BATS_TEST_TMPDIR"
  mkdir "a=b"
  OUT="a=b/policy.conf"
  pw "$OUT"
  [ "$status" -eq 0 ]
  [ -f "$BATS_TEST_TMPDIR/a=b/policy.conf" ]
  [ -z "$(leftovers "$BATS_TEST_TMPDIR/a=b")" ]
  validate "$BATS_TEST_TMPDIR/a=b/policy.conf"
  [ "$status" -eq 0 ]
  grep -Fxq 'owner = Example Owner' "$BATS_TEST_TMPDIR/a=b/policy.conf"
}

@test "policy_write_drops_empty_optional_answers" {
  min_answers
  printf '%s\n' 'verify =' 'production =' 'forbid_rule =' 'allow_missing_base =' > "$ANS.2"
  grep -v -E '^(verify|production|forbid_rule) = ' "$ANS" > "$ANS.3"
  cat "$ANS.3" "$ANS.2" > "$ANS"
  OUT="$BATS_TEST_TMPDIR/policy.conf"
  pw "$OUT"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  if grep -q -E '^(verify|production|forbid_rule|allow_missing_base) ' "$OUT"; then
    false
  fi
  validate "$OUT"
  [ "$status" -eq 0 ]
  # Empty required keys still fail.
  grep -v '^team = ' "$ANS" > "$ANS.2"
  printf '%s\n' 'team =' >> "$ANS.2"
  mv "$ANS.2" "$ANS"
  rm -f "$OUT"
  pw "$OUT"
  [ "$status" -eq 1 ]
  case "$output" in
    *"empty value for 'team'"*) ;;
    *) printf 'unexpected output: %s\n' "$output" >&2; false ;;
  esac
  [ ! -e "$OUT" ]
}

@test "policy_write_rejects_utf8_bom" {
  min_answers
  OUT="$BATS_TEST_TMPDIR/policy.conf"
  { printf '\357\273\277'; cat "$ANS"; } > "$ANS.2"
  mv "$ANS.2" "$ANS"
  pw "$OUT"
  [ "$status" -eq 1 ]
  case "$output" in
    *"answers:1: UTF-8 BOM; remove it"*) ;;
    *) printf 'unexpected output: %s\n' "$output" >&2; false ;;
  esac
  [ ! -e "$OUT" ]
  [ -z "$(leftovers "$BATS_TEST_TMPDIR")" ]
}

@test "policy_write_prologue_never_runs_cwd_dirname" {
  min_answers
  local cwd="$BATS_TEST_TMPDIR/trap cwd"
  mkdir -p "$cwd"
  TRAP_STDIN="$ANS" run_with_dirname_trap "$cwd" policy-write.sh "$cwd/out.md"
  [ "$status" -eq 0 ]
  [ ! -e "$DIRNAME_SENTINEL" ]
  [ -s "$cwd/out.md" ]
}
