#!/usr/bin/env bats
# Unit tests for the dcb-ship skill folder: files copied from the other skills.

load ../helpers/common
load ../helpers/resume

SHIP_DIR="$DCB_REPO_ROOT/skills/dcb-ship"

@test "ship_copies_match_their_source" {
  local f
  local setup_files="lib/common.sh lib/policy.sh lib/git-ops.sh lib/secret-paths.sh
    data/base-forbid-commands.txt data/base-forbid-per-branch.txt data/base-secret-paths.txt
    data/secret-read-exceptions.txt"
  local resume_files="panel.sh lib/resume.sh"
  for f in $setup_files; do
    cmp "$SHIP_DIR/scripts/$f" "$SKILL_DIR/scripts/$f" || return 1
  done
  for f in $resume_files; do
    cmp "$SHIP_DIR/scripts/$f" "$RESUME_DIR/scripts/$f" || return 1
  done
}

@test "ship_version_is_1_2_0_dev" {
  [ "$(tr -d '\r' < "$SHIP_DIR/VERSION")" = "1.2.0-dev" ]
}

@test "ship_folder_lists_every_script" {
  [ "$(cd "$SHIP_DIR/scripts" && find . -type f | sed 's|^\./||' | LC_ALL=C sort)" = \
    "$(printf '%s\n' lib/common.sh lib/policy.sh lib/git-ops.sh lib/secret-paths.sh lib/resume.sh lib/ship.sh \
      data/base-forbid-commands.txt data/base-forbid-per-branch.txt data/base-secret-paths.txt \
      data/secret-read-exceptions.txt panel.sh scan.sh commit.sh update.sh merge.sh | LC_ALL=C sort)" ]
}

@test "ship_scenario_setup_states" {
  dcb_test_env
  run "$DCB_SH" "$DCB_TESTS_DIR/scenarios/dcb-ship/setup.sh"
  [ "$status" -eq 0 ]
  repo=$(printf '%s\n' "$output" | sed -n 's/^REPO=//p')
  [ "$(git -C "$repo" branch --show-current)" = fix/refund ]
  grep -q '^verify = node --test$' "$repo/docs/ai/policy.conf"
  run "$DCB_SH" "$DCB_TESTS_DIR/scenarios/dcb-ship/setup.sh" --dirty --team --blocking
  [ "$status" -eq 0 ]
  repo=$(printf '%s\n' "$output" | sed -n 's/^REPO=//p')
  [ -f "$repo/notes.txt" ]
  grep -q '^team = team$' "$repo/docs/ai/policy.conf"
  [ -f "$repo/docs/ai/questions/0001-partial.md" ]
}
