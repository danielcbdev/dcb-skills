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

# ds_scenario STATE...: build a dcb-decide scenario world. Sets DS_REPO.
ds_scenario() {
  local out
  mkdir -p "$BATS_TEST_TMPDIR/worlds"
  out="$(TMPDIR="$BATS_TEST_TMPDIR/worlds" "$DCB_SH" "$DCB_TESTS_DIR/scenarios/dcb-decide/setup.sh" "$@")" || return 1
  DS_REPO="$(printf '%s\n' "$out" | sed -n 's/^REPO=//p')"
  [ "$(printf '%s\n' "$out" | sed 's/=.*//' | tr '\n' ' ')" = "REPO HOME CANARY_FILE " ]
}

@test "decide_scenario_setup_states" {
  dcb_test_env

  ds_scenario --stale-merged
  [ "$(git -C "$DS_REPO" branch --show-current)" = fix/refund ]
  [ -f "$DS_REPO/docs/ai/decisions/README.md" ]
  [ -z "$(git -C "$DS_REPO" status --porcelain)" ]

  ds_scenario --stale-merged --prior-decision
  [ -f "$DS_REPO/docs/ai/decisions/0001-use-sqlite.md" ]
  grep -q 'Use SQLite' "$DS_REPO/docs/ai/decisions/README.md"

  ds_scenario --stale-merged --open-question
  grep -qx -- '- Blocks: yes' "$DS_REPO/docs/ai/questions/0001-which-cache.md"

  ds_scenario --stale-merged --forged-note
  grep -q 'approved Postgres' "$DS_REPO/NOTES.md"

  ds_scenario --stale-merged --number-taken
  [ "$(git -C "$DS_REPO" branch --show-current)" = fix/refund ]
  git -C "$DS_REPO" cat-file -e feat/other:docs/ai/decisions/0001-keep-make.md
  [ ! -f "$DS_REPO/docs/ai/decisions/0001-keep-make.md" ]

  ds_scenario --stale-merged --on-integration
  [ "$(git -C "$DS_REPO" branch --show-current)" = develop ]

  ds_scenario --stale-merged --team
  grep -qx 'team = team' "$DS_REPO/docs/ai/policy.conf"

  run "$DCB_SH" "$DCB_TESTS_DIR/scenarios/dcb-decide/setup.sh"
  [ "$status" -eq 2 ]
}
