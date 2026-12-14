#!/usr/bin/env bats
# Unit tests for skills/dcb-ai-setup/scripts/lib/gen.sh (dcb_gen_check, dcb_gen_write): the one
# safe write path of the generators. Every file a test writes lives under $BATS_TEST_TMPDIR.

load ../helpers/common

setup() {
  OUT="$BATS_TEST_TMPDIR/out"
  mkdir -p "$OUT"
}

# wr OUTDIR REL MODE: run dcb_gen_write in a fresh sh with $CONTENT (default "hello") on stdin.
wr() {
  CONTENT="${CONTENT:-hello}" run "$DCB_SH" -c '
    set -eu
    lib=$1
    shift
    . "$lib/common.sh"
    . "$lib/gen.sh"
    printf "%s\n" "$CONTENT" | dcb_gen_write "$@"
  ' sh "$SKILL_DIR/scripts/lib" "$@"
}

# chk OUTDIR REL: run dcb_gen_check in a fresh sh.
chk() {
  run "$DCB_SH" -c '
    set -eu
    lib=$1
    shift
    . "$lib/common.sh"
    . "$lib/gen.sh"
    dcb_gen_check "$@"
  ' sh "$SKILL_DIR/scripts/lib" "$@"
}

@test "gen_lib_writes_a_file_with_the_mode_and_content" {
  CONTENT="line one" wr "$OUT" out.txt 0644
  [ "$status" -eq 0 ]
  [ "$(cat "$OUT/out.txt")" = "line one" ]
  case "$(uname -s)" in
    MINGW* | MSYS* | CYGWIN*) ;;
    *) [ "$(ls -l "$OUT/out.txt" | cut -c1-10)" = "-rw-r--r--" ] ;;
  esac
  # no temporary file left behind
  [ "$(ls -A "$OUT" | wc -l | tr -d ' ')" -eq 1 ]
}

@test "gen_lib_creates_a_nested_new_directory" {
  CONTENT="rule" wr "$OUT" .codex/rules/dcb.rules 0644
  [ "$status" -eq 0 ]
  [ -d "$OUT/.codex/rules" ]
  [ "$(cat "$OUT/.codex/rules/dcb.rules")" = "rule" ]
  [ "$(ls -A "$OUT/.codex/rules" | wc -l | tr -d ' ')" -eq 1 ]
}

@test "gen_lib_replaces_an_existing_regular_file" {
  printf 'old\n' > "$OUT/f.txt"
  CONTENT="new" wr "$OUT" f.txt 0644
  [ "$status" -eq 0 ]
  [ "$(cat "$OUT/f.txt")" = "new" ]
}

@test "gen_lib_keeps_existing_directories_and_siblings" {
  mkdir -p "$OUT/.codex"
  printf 'keep\n' > "$OUT/.codex/other.toml"
  wr "$OUT" .codex/config.toml 0644
  [ "$status" -eq 0 ]
  [ "$(cat "$OUT/.codex/other.toml")" = "keep" ]
  [ -f "$OUT/.codex/config.toml" ]
}

@test "gen_lib_removes_the_directories_it_created_when_the_write_fails" {
  # an invalid mode makes chmod fail after the directories were created
  wr "$OUT" .codex/rules/dcb.rules not-a-mode
  [ "$status" -eq 1 ]
  [ ! -e "$OUT/.codex" ]
  [ "$(ls -A "$OUT" | wc -l | tr -d ' ')" -eq 0 ]
}

@test "gen_lib_removes_only_the_new_directories_when_the_write_fails" {
  mkdir -p "$OUT/.codex"
  printf 'keep\n' > "$OUT/.codex/other.toml"
  wr "$OUT" .codex/rules/dcb.rules not-a-mode
  [ "$status" -eq 1 ]
  [ -d "$OUT/.codex" ]
  [ ! -e "$OUT/.codex/rules" ]
  [ "$(cat "$OUT/.codex/other.toml")" = "keep" ]
  [ "$(ls -A "$OUT/.codex" | wc -l | tr -d ' ')" -eq 1 ]
}

@test "gen_lib_leaves_an_existing_file_alone_when_the_write_fails" {
  printf 'old\n' > "$OUT/f.txt"
  wr "$OUT" f.txt not-a-mode
  [ "$status" -eq 1 ]
  [ "$(cat "$OUT/f.txt")" = "old" ]
  [ "$(ls -A "$OUT" | wc -l | tr -d ' ')" -eq 1 ]
}

@test "gen_lib_refuses_a_non_regular_target_and_creates_nothing" {
  mkdir -p "$OUT/sub/dcb.rules"
  wr "$OUT" sub/dcb.rules 0644
  [ "$status" -eq 1 ]
  [ -d "$OUT/sub/dcb.rules" ]
  mkdir -p "$OUT/newdir2"
  wr "$OUT" newdir2 0644
  [ "$status" -eq 1 ]
  [ -d "$OUT/newdir2" ]
  # a parent that exists as a regular file cannot be created over: nothing is left behind
  printf 'x\n' > "$OUT/afile"
  wr "$OUT" afile/inner/f.txt 0644
  [ "$status" -eq 1 ]
  [ -f "$OUT/afile" ]
}

@test "gen_lib_refuses_a_symlinked_target_and_parent" {
  outside="$BATS_TEST_TMPDIR/outside"
  mkdir -p "$outside"
  : > "$BATS_TEST_TMPDIR/target"
  if ! ln -s "$BATS_TEST_TMPDIR/target" "$OUT/link.txt" 2> /dev/null || [ ! -L "$OUT/link.txt" ]; then
    skip "symlinks are not available on this system"
  fi
  ln -s "$outside" "$OUT/linkdir"
  wr "$OUT" link.txt 0644
  [ "$status" -eq 1 ]
  [ ! -s "$BATS_TEST_TMPDIR/target" ]
  wr "$OUT" linkdir/f.txt 0644
  [ "$status" -eq 1 ]
  [ -z "$(ls -A "$outside")" ]
}

@test "gen_lib_refuses_a_symlinked_outdir_with_or_without_slashes" {
  real="$BATS_TEST_TMPDIR/real out"
  mkdir -p "$real"
  if ! ln -s "$real" "$BATS_TEST_TMPDIR/link out" 2> /dev/null || [ ! -L "$BATS_TEST_TMPDIR/link out" ]; then
    skip "symlinks are not available on this system"
  fi
  wr "$BATS_TEST_TMPDIR/link out" f.txt 0644
  [ "$status" -eq 1 ]
  wr "$BATS_TEST_TMPDIR/link out//" f.txt 0644
  [ "$status" -eq 1 ]
  [ -z "$(ls -A "$real")" ]
  # a real directory with trailing slashes works
  wr "$OUT//" f.txt 0644
  [ "$status" -eq 0 ]
  [ -f "$OUT/f.txt" ]
}

@test "gen_lib_refuses_a_missing_outdir_and_bad_arguments" {
  wr "$BATS_TEST_TMPDIR/nope" f.txt 0644
  [ "$status" -eq 1 ]
  [ ! -e "$BATS_TEST_TMPDIR/nope" ]
  wr "$OUT" f.txt
  [ "$status" -eq 1 ]
  chk "$OUT"
  [ "$status" -eq 1 ]
}

@test "gen_lib_refuses_unsafe_relative_paths" {
  for rel in ../escape /abs/path .git/hooks/x a/../../b 'a\b' dir/ '' .; do
    wr "$OUT" "$rel" 0644
    [ "$status" -eq 1 ] || { echo "accepted: $rel"; false; }
  done
  [ "$(ls -A "$OUT" | wc -l | tr -d ' ')" -eq 0 ]
  [ ! -e "$BATS_TEST_TMPDIR/escape" ]
}

@test "gen_lib_accepts_a_relative_outdir_starting_with_a_dash" {
  mkdir -p "$BATS_TEST_TMPDIR/cwd/-dash"
  cd "$BATS_TEST_TMPDIR/cwd"
  wr -dash sub/f.txt 0644
  [ "$status" -eq 0 ]
  [ -f "$BATS_TEST_TMPDIR/cwd/-dash/sub/f.txt" ]
}

@test "gen_lib_check_touches_nothing" {
  chk "$OUT" .codex/rules/dcb.rules
  [ "$status" -eq 0 ]
  [ "$(ls -A "$OUT" | wc -l | tr -d ' ')" -eq 0 ]
  mkdir -p "$OUT/d"
  chk "$OUT" d
  [ "$status" -eq 1 ]
}

@test "gen_lib_cleanup_is_a_no_op_when_nothing_is_pending" {
  mkdir -p "$OUT/keep"
  run "$DCB_SH" -c '
    set -eu
    lib=$1
    . "$lib/common.sh"
    . "$lib/gen.sh"
    dcb_gen_cleanup
  ' sh "$SKILL_DIR/scripts/lib"
  [ "$status" -eq 0 ]
  [ -d "$OUT/keep" ]
}

@test "gen_lib_keeps_names_with_spaces" {
  mkdir -p "$BATS_TEST_TMPDIR/out dir"
  wr "$BATS_TEST_TMPDIR/out dir" "a b/c d.txt" 0644
  [ "$status" -eq 0 ]
  [ -f "$BATS_TEST_TMPDIR/out dir/a b/c d.txt" ]
}

@test "gen_lib_refuses_an_outdir_with_a_newline" {
  nl='
'
  d="$BATS_TEST_TMPDIR/new${nl}line"
  if ! mkdir -p "$d" 2> /dev/null || [ ! -d "$d" ]; then
    skip "a directory name with a newline cannot be created here"
  fi
  chk "$d" f.txt
  [ "$status" -eq 1 ]
  case "$output" in
    *"dcb: error: gen: OUTDIR must not contain a newline"*) : ;;
    *) printf 'unexpected output: %s\n' "$output" >&2; false ;;
  esac
  wr "$d" f.txt 0644
  [ "$status" -eq 1 ]
  [ -z "$(ls -A "$d")" ]
}

# One stderr format for the whole skill: "dcb: error: gen: <reason>".
@test "gen_lib_errors_use_the_common_log_format" {
  chk "$BATS_TEST_TMPDIR/nope" f.txt
  [ "$status" -eq 1 ]
  [ "$output" = "dcb: error: gen: OUTDIR must be an existing directory and not a symlink" ]
  chk "$OUT" ../escape
  [ "$status" -eq 1 ]
  [ "$output" = "dcb: error: gen: unsafe output path ../escape" ]
  chk "$OUT"
  [ "$status" -eq 1 ]
  [ "$output" = "dcb: error: gen: usage: dcb_gen_check OUTDIR REL" ]
  wr "$OUT" f.txt
  [ "$status" -eq 1 ]
  [ "$output" = "dcb: error: gen: usage: dcb_gen_write OUTDIR REL MODE" ]
  mkdir "$OUT/d"
  wr "$OUT" d 0644
  [ "$status" -eq 1 ]
  [ "$output" = "dcb: error: gen: d is not a regular file" ]
}
