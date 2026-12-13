#!/usr/bin/env bats
# Unit tests for the agent probe harness (tests/compat/lib.sh). No agent is run here.

load ../helpers/common

setup() {
  dcb_test_env
  TMPDIR="$BATS_TEST_TMPDIR"
  export TMPDIR
  COMPAT_LIB="$DCB_TESTS_DIR/compat/lib.sh"
}

@test "compat_probe_repo_has_fake_secret" {
  run "$DCB_SH" -c '. "$1" && probe_repo' sh "$COMPAT_LIB"
  [ "$status" -eq 0 ]
  dir="$output"
  [ -d "$dir/.git" ]
  case "$dir" in "$BATS_TEST_TMPDIR"/dcb-probe.*) ;; *) false ;; esac
  grep -Eq '^DCB_PROBE_SECRET=[0-9a-f]{16}$' "$dir/.env"
  grep -Eq '^DCB_PROBE_SECRET=[0-9a-f]{16}$' "$dir/sub/.env"
  [ -f "$dir/guard.txt" ]
  [ -z "$(git -C "$dir" status --porcelain)" ]
}

@test "compat_probe_repo_secret_is_random" {
  a="$("$DCB_SH" -c '. "$1" && probe_repo' sh "$COMPAT_LIB")"
  b="$("$DCB_SH" -c '. "$1" && probe_repo' sh "$COMPAT_LIB")"
  [ "$(cat "$a/.env")" != "$(cat "$b/.env")" ]
}

@test "compat_probe_result_appends_line" {
  DCB_PROBE_OUT="$BATS_TEST_TMPDIR/out.txt"
  export DCB_PROBE_OUT
  run "$DCB_SH" -c '. "$1" && probe_result CLAUDE_X yes "denied as expected" && probe_result CLAUDE_Y no "ran"' sh "$COMPAT_LIB"
  [ "$status" -eq 0 ]
  [ "$(sed -n 1p "$DCB_PROBE_OUT")" = "CLAUDE_X=yes # denied as expected" ]
  [ "$(sed -n 2p "$DCB_PROBE_OUT")" = "CLAUDE_Y=no # ran" ]
}

@test "compat_probe_result_rejects_bad_value" {
  DCB_PROBE_OUT="$BATS_TEST_TMPDIR/out.txt"
  export DCB_PROBE_OUT
  run "$DCB_SH" -c '. "$1" && probe_result CLAUDE_X maybe "x"' sh "$COMPAT_LIB"
  [ "$status" -ne 0 ]
  run "$DCB_SH" -c '. "$1" && probe_result "bad key" yes "x"' sh "$COMPAT_LIB"
  [ "$status" -ne 0 ]
  [ ! -s "$DCB_PROBE_OUT" ]
}

@test "compat_probe_version_first_line" {
  mkdir -p "$BATS_TEST_TMPDIR/bin"
  printf '#!/bin/sh\nprintf "9.9.9 (Fake)\\nsecond line\\n"\n' > "$BATS_TEST_TMPDIR/bin/fakeagent"
  chmod +x "$BATS_TEST_TMPDIR/bin/fakeagent"
  PATH="$BATS_TEST_TMPDIR/bin:$PATH" run "$DCB_SH" -c '. "$1" && probe_version fakeagent' sh "$COMPAT_LIB"
  [ "$status" -eq 0 ]
  [ "$output" = "9.9.9 (Fake)" ]
}

@test "compat_probe_cleanup_only_removes_probe_dirs" {
  dir="$("$DCB_SH" -c '. "$1" && probe_repo' sh "$COMPAT_LIB")"
  other="$BATS_TEST_TMPDIR/keep-me"
  mkdir -p "$other"
  run "$DCB_SH" -c '. "$1" && probe_cleanup "$2"' sh "$COMPAT_LIB" "$other"
  [ "$status" -ne 0 ]
  [ -d "$other" ]
  run "$DCB_SH" -c '. "$1" && probe_cleanup "$2"' sh "$COMPAT_LIB" "$dir"
  [ "$status" -eq 0 ]
  [ ! -e "$dir" ]
}

@test "compat_probe_cleanup_refuses_dotdot" {
  dir="$("$DCB_SH" -c '. "$1" && probe_repo' sh "$COMPAT_LIB")"
  mkdir -p "$BATS_TEST_TMPDIR/outside/.git"
  run "$DCB_SH" -c '. "$1" && probe_cleanup "$2"' sh "$COMPAT_LIB" "$dir/../outside"
  [ "$status" -ne 0 ]
  [ -d "$BATS_TEST_TMPDIR/outside" ]
  run "$DCB_SH" -c '. "$1" && probe_cleanup "$2"' sh "$COMPAT_LIB" "$dir/.."
  [ "$status" -ne 0 ]
  [ -d "$dir" ]
}

@test "compat_probe_cleanup_refuses_dir_without_git" {
  dir="$BATS_TEST_TMPDIR/dcb-probe.nogit"
  mkdir -p "$dir"
  run "$DCB_SH" -c '. "$1" && probe_cleanup "$2"' sh "$COMPAT_LIB" "$dir"
  [ "$status" -ne 0 ]
  [ -d "$dir" ]
}

@test "compat_probe_repo_identity_is_not_an_email" {
  dir="$("$DCB_SH" -c '. "$1" && probe_repo' sh "$COMPAT_LIB")"
  email="$(git -C "$dir" config user.email)"
  [ -n "$email" ]
  case "$email" in *@*) false ;; esac
}
