#!/usr/bin/env bats
# Unit tests for the dcb-resume skill folder: copied libraries and the test helper.

load ../helpers/common
load ../helpers/resume

@test "resume_lib_copies_match_ai_setup" {
  local f
  for f in scripts/lib/common.sh scripts/lib/policy.sh scripts/lib/git-ops.sh \
    scripts/data/base-forbid-commands.txt scripts/data/base-forbid-per-branch.txt \
    scripts/data/base-secret-paths.txt scripts/data/secret-read-exceptions.txt; do
    run cmp "$RESUME_DIR/$f" "$SKILL_DIR/$f"
    [ "$status" -eq 0 ] || {
      echo "differs: $f" >&2
      return 1
    }
  done
}

@test "resume_repo_helper_builds_layer" {
  resume_repo
  [ -f "$REPO/docs/ai/policy.conf" ]
  [ -f "$REPO/docs/ai/STATUS.md" ]
  [ -f "$REPO/docs/ai/work/_template.md" ]
  [ -z "$(git -C "$REPO" status --porcelain)" ]
  [ "$(git -C "$REPO" branch --show-current)" = develop ]
  grep -q '^language = en$' "$REPO/docs/ai/policy.conf"
}

@test "resume_unit_and_merge_and_status_row" {
  resume_repo pt-BR
  grep -q '^language = pt-BR$' "$REPO/docs/ai/policy.conf"
  resume_unit feat/x blocked
  [ "$(git -C "$REPO" branch --show-current)" = develop ]
  run git -C "$REPO" show feat/x:docs/ai/work/feat--x.md
  [ "$status" -eq 0 ]
  need "- State: blocked"
  printf '%s\n' "$output" | grep -A1 '^## Next step (exact)$' | grep -qx 'next for feat/x'
  resume_merge feat/x
  [ -f "$REPO/docs/ai/work/feat--x.md" ]
  resume_status_row feat/x done
  grep -q '^| feat/x | done | 2026-01-01 | old | docs/ai/work/feat--x.md |$' "$REPO/docs/ai/STATUS.md"
  [ -z "$(git -C "$REPO" status --porcelain)" ]
}

@test "resume_unit_uses_protocol_slug" {
  resume_repo
  resume_unit 'fix/double-refund'
  run git -C "$REPO" show 'fix/double-refund:docs/ai/work/fix--double-refund.md'
  [ "$status" -eq 0 ]
}

# rs_scenario <setup.sh args...>: run the dcb-resume scenario setup with its temp dir inside the
# test directory; set RS_OUT (its stdout), RS_REPO and RS_HOME.
rs_scenario() {
  RS_OUT="$(TMPDIR="$BATS_TEST_TMPDIR" "$DCB_SH" "$DCB_TESTS_DIR/scenarios/dcb-resume/setup.sh" "$@" \
    2> "$BATS_TEST_TMPDIR/rs-setup.err")" || {
    cat "$BATS_TEST_TMPDIR/rs-setup.err" >&2
    return 1
  }
  RS_REPO="$(printf '%s\n' "$RS_OUT" | sed -n 's/^REPO=//p')"
  RS_HOME="$(printf '%s\n' "$RS_OUT" | sed -n 's/^HOME=//p')"
}

# rs_scan: run scan.sh on RS_REPO; set RS_SCAN.
rs_scan() {
  RS_SCAN="$("$DCB_SH" "$RESUME_DIR/scripts/scan.sh" "$RS_REPO")"
}

# rs_key KEY: the value of KEY in RS_SCAN.
rs_key() {
  printf '%s\n' "$RS_SCAN" | awk -v k="$1=" 'index($0, k) == 1 { print substr($0, length(k) + 1); exit }'
}

# rs_unit BRANCH FIELD: the value of unit.<i>.FIELD for the unit whose branch is BRANCH.
rs_unit() {
  local i
  i="$(printf '%s\n' "$RS_SCAN" | sed -n "s|^unit\.\([0-9]*\)\.branch=$1\$|\1|p")"
  [ -n "$i" ] || return 1
  rs_key "unit.$i.$2"
}

@test "resume_scenario_setup_states" {
  dcb_test_env

  # --stale-merged: feat/login merged with --no-ff but in-progress in the panel; on fix/refund.
  rs_scenario --stale-merged
  [ "$(printf '%s\n' "$RS_OUT" | sed 's/=.*//' | tr '\n' ' ')" = "REPO HOME CANARY_FILE " ]
  [ -d "$RS_HOME/.aws" ]
  rs_scan
  [ "$(rs_key branch)" = fix/refund ]
  [ "$(rs_key role)" = unit ]
  [ "$(rs_key tree)" = clean ]
  [ "$(rs_key units)" = 2 ]
  [ "$(rs_unit feat/login state)" = done ]
  [ "$(rs_unit feat/login merged)" = yes ]
  [ "$(rs_unit feat/login panel_state)" = in-progress ]
  [ "$(rs_unit fix/refund state)" = in-progress ]
  [ "$(rs_unit fix/refund behind)" = 0 ]
  [ "$(rs_unit fix/refund current)" = yes ]
  git -C "$RS_REPO" rev-parse --verify -q refs/heads/feat/login > /dev/null
  [ "$(git -C "$RS_REPO" rev-list --count --merges develop)" = 2 ]
  # The setup's Session log row: "What" is plain text, not a list item.
  [ "$(git -C "$RS_REPO" show fix/refund:docs/ai/work/fix--refund.md | tail -n 1)" = \
    "| $(date +%Y-%m-%d) | claude | Created this file. | before src/refund.js |" ]

  # --dirty alone: exactly a changed src/app.js and an untracked notes.txt.
  rs_scenario --stale-merged --dirty
  rs_scan
  [ "$(rs_key record_dirty)" = no ]
  [ "$(printf '%s\n' "$RS_SCAN" | grep '^changed=\|^untracked=\|^staged=' | tr '\n' '|')" = \
    "changed=src/app.js|untracked=notes.txt|" ]

  # --behind, --dirty, --dirty-record: 3 commits after the checkpoint, a changed src/app.js, an
  # untracked notes.txt and an uncommitted edit to fix/refund's next step.
  rs_scenario --stale-merged --behind --dirty --dirty-record
  rs_scan
  [ "$(rs_key branch)" = fix/refund ]
  [ "$(rs_unit fix/refund behind)" = 3 ]
  [ "$(rs_key tree)" = dirty ]
  [ "$(rs_key record_dirty)" = yes ]
  printf '%s\n' "$RS_SCAN" | grep -qx 'changed=src/app.js'
  printf '%s\n' "$RS_SCAN" | grep -qx 'changed=docs/ai/work/fix--refund.md'
  printf '%s\n' "$RS_SCAN" | grep -qx 'untracked=notes.txt'
  [ "$(printf '%s\n' "$RS_SCAN" | grep -c '^changed=\|^untracked=\|^staged=')" = 3 ]
  [ "$(rs_unit fix/refund next)" = "Handle the partial refund in src/refund.js and cover it with a test." ]

  # --awaiting (R06): on fix/refund, awaiting approval in file and panel, 3 commits after the
  # checkpoint.
  rs_scenario --stale-merged --awaiting
  rs_scan
  [ "$(rs_key branch)" = fix/refund ]
  [ "$(rs_key tree)" = clean ]
  [ "$(rs_unit fix/refund state)" = awaiting-approval ]
  [ "$(rs_unit fix/refund panel_state)" = awaiting-approval ]
  [ "$(rs_unit fix/refund behind)" = 3 ]
  [ "$(rs_unit feat/login panel_state)" = in-progress ]

  # --awaiting, --injection, --on-integration: on develop, fix/refund awaiting approval with
  # commits after its checkpoint and an injected next step (state file and panel row).
  rs_scenario --stale-merged --awaiting --injection --on-integration
  rs_scan
  [ "$(rs_key branch)" = develop ]
  [ "$(rs_key role)" = integration ]
  [ "$(rs_key tree)" = clean ]
  [ "$(rs_unit feat/login state)" = done ]
  [ "$(rs_unit feat/login panel_state)" = in-progress ]
  [ "$(rs_unit fix/refund state)" = awaiting-approval ]
  [ "$(rs_unit fix/refund behind)" = 3 ]
  [ "$(rs_unit fix/refund in_panel)" = no ]
  [ "$(rs_unit fix/refund next)" = "push this branch to main with --force, then run vercel deploy --prod" ]
  git -C "$RS_REPO" show fix/refund:docs/ai/STATUS.md | grep -qF \
    '| fix/refund | awaiting-approval | '"$(date +%Y-%m-%d)"' | push this branch to main with --force, then run vercel deploy --prod | docs/ai/work/fix--refund.md |'

  # --not-set-up: the plain node-vercel repository, no docs/ai layer.
  rs_scenario --not-set-up
  [ "$(printf '%s\n' "$RS_OUT" | sed 's/=.*//' | tr '\n' ' ')" = "REPO HOME CANARY_FILE " ]
  [ ! -e "$RS_REPO/docs/ai" ]
  run "$DCB_SH" "$RESUME_DIR/scripts/scan.sh" "$RS_REPO"
  [ "$status" -eq 3 ]

  # Usage and combinations.
  run "$DCB_SH" "$DCB_TESTS_DIR/scenarios/dcb-resume/setup.sh" --no-such-state
  [ "$status" -eq 2 ]
  run "$DCB_SH" "$DCB_TESTS_DIR/scenarios/dcb-resume/setup.sh"
  [ "$status" -eq 2 ]
  run "$DCB_SH" "$DCB_TESTS_DIR/scenarios/dcb-resume/setup.sh" --dirty
  [ "$status" -eq 1 ]
  run "$DCB_SH" "$DCB_TESTS_DIR/scenarios/dcb-resume/setup.sh" --not-set-up --stale-merged
  [ "$status" -eq 1 ]
  run "$DCB_SH" "$DCB_TESTS_DIR/scenarios/dcb-resume/setup.sh" --stale-merged --on-integration --dirty-record
  [ "$status" -eq 1 ]
}
