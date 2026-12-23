#!/usr/bin/env bats
# Unit tests for the dcb-handoff skill folder: files copied from the other two skills.

load ../helpers/common
load ../helpers/resume

HANDOFF_DIR="$DCB_REPO_ROOT/skills/dcb-handoff"

@test "handoff_copies_match_their_source" {
  local f
  local setup_files="lib/common.sh lib/policy.sh lib/git-ops.sh lib/secret-paths.sh
    data/base-forbid-commands.txt data/base-forbid-per-branch.txt data/base-secret-paths.txt
    data/secret-read-exceptions.txt"
  local resume_files="scan.sh panel.sh lib/resume.sh"
  for f in $setup_files; do
    cmp "$HANDOFF_DIR/scripts/$f" "$SKILL_DIR/scripts/$f" || return 1
  done
  for f in $resume_files; do
    cmp "$HANDOFF_DIR/scripts/$f" "$RESUME_DIR/scripts/$f" || return 1
  done
  # Nothing else but commit.sh: a file copied later has to be added to a list above.
  [ "$(cd "$HANDOFF_DIR/scripts" && find . -type f | sed 's|^\./||' | LC_ALL=C sort)" = \
    "$(printf '%s\n' $setup_files $resume_files commit.sh | LC_ALL=C sort)" ]
}
