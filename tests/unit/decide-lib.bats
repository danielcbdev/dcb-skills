#!/usr/bin/env bats
# Unit tests for the dcb-decide skill folder: copied libraries and the test helper.

load ../helpers/common
load ../helpers/resume
load ../helpers/decide

@test "decide_copies_match_their_source" {
  local f
  local setup_files="lib/common.sh lib/policy.sh lib/git-ops.sh
    data/base-forbid-commands.txt data/base-forbid-per-branch.txt data/base-secret-paths.txt
    data/secret-read-exceptions.txt"
  for f in $setup_files; do
    cmp "$DECIDE_DIR/scripts/$f" "$SKILL_DIR/scripts/$f" || return 1
  done
  [ "$(cd "$DECIDE_DIR/scripts" && find . -type f | sed 's|^\./||' | LC_ALL=C sort)" = \
    "$(printf '%s\n' $setup_files scan.sh record.sh lib/decide.sh | LC_ALL=C sort)" ]
}

@test "decide_repo_helper_builds_layer" {
  decide_repo
  [ -f "$REPO/docs/ai/decisions/README.md" ]
  [ -f "$REPO/docs/ai/decisions/_template.md" ]
  [ -f "$REPO/docs/ai/questions/README.md" ]
  [ -f "$REPO/docs/ai/questions/_template.md" ]
  [ -z "$(git -C "$REPO" status --porcelain)" ]
  decide_unit feat/x
  [ "$(git -C "$REPO" branch --show-current)" = feat/x ]
}
