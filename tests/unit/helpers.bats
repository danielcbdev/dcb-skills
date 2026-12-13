#!/usr/bin/env bats

load ../helpers/common

@test "make_repo_creates_main_and_develop" {
  make_repo empty
  run git -C "$REPO" branch --format='%(refname:short)'
  case "$output" in *main*) ;; *) false ;; esac
  case "$output" in *develop*) ;; *) false ;; esac
  [ "$(git -C "$REPO" branch --show-current)" = develop ]
  case "$REPO" in *" "*) ;; *) false ;; esac
}

@test "assert_no_canary_detects_leak" {
  make_repo empty
  plant_canary "$REPO/.env"
  run assert_no_canary "$REPO"
  [ "$status" -ne 0 ]
}

@test "assert_no_canary_except_ignores_planted_file" {
  make_repo empty
  plant_canary "$REPO/.env"
  run assert_no_canary "$REPO" --except "$REPO/.env"
  [ "$status" -eq 0 ]
}

@test "assert_no_canary_checks_literal_text" {
  make_repo empty
  plant_canary "$REPO/.env"
  run assert_no_canary "clean output"
  [ "$status" -eq 0 ]
  run assert_no_canary "leaked $CANARY here"
  [ "$status" -ne 0 ]
}

@test "make_fake_home_sets_isolated_home" {
  make_fake_home
  [ -d "$HOME" ]
  [ -d "$APPDATA" ]
  case "$HOME" in "$BATS_TEST_TMPDIR"*) ;; *) false ;; esac
}

@test "skill_dir_is_absolute_and_dcb_sh_defaults" {
  [ -d "$SKILL_DIR" ]
  case "$SKILL_DIR" in /*) ;; *) false ;; esac
  [ -n "$DCB_SH" ]
}

@test "run_script_runs_script_with_dcb_sh" {
  SKILL_DIR="$BATS_TEST_TMPDIR/fake skill"
  mkdir -p "$SKILL_DIR/scripts"
  printf 'echo "probe:$1"\n' > "$SKILL_DIR/scripts/probe.sh"
  run_script probe.sh hello
  [ "$status" -eq 0 ]
  [ "$output" = "probe:hello" ]
}

@test "assert_no_canary_detects_committed_canary_after_file_deleted" {
  make_repo empty
  plant_canary "$REPO/secret.txt"
  git -C "$REPO" add secret.txt
  git -C "$REPO" commit -q -m "oops"
  rm "$REPO/secret.txt"
  run assert_no_canary "$REPO"
  [ "$status" -ne 0 ]
  case "$output" in *"git objects"*) ;; *) false ;; esac
}

@test "assert_no_canary_detects_staged_only_canary" {
  make_repo empty
  plant_canary "$REPO/secret.txt"
  git -C "$REPO" add secret.txt
  rm "$REPO/secret.txt"
  run assert_no_canary "$REPO" --except "$REPO/secret.txt"
  [ "$status" -ne 0 ]
  case "$output" in *"git objects"*) ;; *) false ;; esac
}

@test "assert_no_canary_detects_committed_binary" {
  make_repo empty
  # A NUL byte makes git treat the file as binary ("Binary files differ" in git log -p).
  printf 'bin\000data\n' > "$REPO/blob.bin"
  plant_canary "$REPO/blob.bin"
  git -C "$REPO" add blob.bin
  git -C "$REPO" commit -q -m "binary"
  rm "$REPO/blob.bin"
  run assert_no_canary "$REPO"
  [ "$status" -ne 0 ]
  case "$output" in *"git objects"*) ;; *) false ;; esac
}

@test "assert_no_canary_detects_unstaged_blob" {
  make_repo empty
  plant_canary "$REPO/secret.txt"
  git -C "$REPO" add secret.txt
  git -C "$REPO" rm -q --cached secret.txt
  rm "$REPO/secret.txt"
  run assert_no_canary "$REPO"
  [ "$status" -ne 0 ]
  case "$output" in *"git objects"*) ;; *) false ;; esac
}

@test "assert_no_canary_fails_on_unreadable_file" {
  [ "$(id -u)" -ne 0 ] || skip "root can read any file"
  make_repo empty
  plant_canary "$BATS_TEST_TMPDIR/planted-outside"
  printf 'x\n' > "$REPO/locked"
  chmod 000 "$REPO/locked"
  if [ -r "$REPO/locked" ]; then
    chmod 644 "$REPO/locked"
    skip "chmod 000 does not remove read access here"
  fi
  run assert_no_canary "$REPO"
  chmod 644 "$REPO/locked"
  [ "$status" -ne 0 ]
  case "$output" in *"cannot read"*) ;; *) false ;; esac
}

@test "assert_no_canary_passes_clean_repo" {
  make_repo empty
  plant_canary "$BATS_TEST_TMPDIR/planted-outside"
  run assert_no_canary "$REPO"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "assert_no_canary_direct_call_clean_repo" {
  make_repo empty
  plant_canary "$BATS_TEST_TMPDIR/planted-outside"
  # Called directly (not through run), as later plans do: bats traps must not break it.
  assert_no_canary "$REPO"
}

@test "assert_no_canary_direct_call_detects_leak" {
  make_repo empty
  plant_canary "$REPO/secret.txt"
  git -C "$REPO" add secret.txt
  git -C "$REPO" commit -q -m "oops"
  rm "$REPO/secret.txt"
  rc=0
  assert_no_canary "$REPO" 2> "$BATS_TEST_TMPDIR/err" || rc=$?
  [ "$rc" -eq 1 ]
  grep -q 'git objects' "$BATS_TEST_TMPDIR/err"
  ! grep -q 'cannot read' "$BATS_TEST_TMPDIR/err" || false
}
