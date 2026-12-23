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
