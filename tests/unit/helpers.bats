#!/usr/bin/env bats

load ../helpers/common

@test "make_repo_creates_main_and_develop" {
  make_repo empty
  run git -C "$REPO" branch --format='%(refname:short)'
  [[ "$output" == *main* && "$output" == *develop* ]]
  [ "$(git -C "$REPO" branch --show-current)" = develop ]
  [[ "$REPO" == *" "* ]]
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
  [[ "$HOME" == "$BATS_TEST_TMPDIR"* ]]
}

@test "run_script_uses_dcb_sh_and_skill_dir" {
  [ -d "$SKILL_DIR" ]
  [[ "$SKILL_DIR" == /* ]]
  [ -n "$DCB_SH" ]
}
