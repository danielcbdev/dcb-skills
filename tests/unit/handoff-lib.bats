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

# hs_scenario STATE...: build a dcb-handoff scenario world under this test's directory. Sets
# HS_REPO, HS_CANARY (file with the canary value) and HS_SCAN (the scan of the repository).
hs_scenario() {
  local out
  mkdir -p "$BATS_TEST_TMPDIR/worlds"
  out="$(TMPDIR="$BATS_TEST_TMPDIR/worlds" "$DCB_SH" "$DCB_TESTS_DIR/scenarios/dcb-handoff/setup.sh" "$@")" || return 1
  HS_REPO="$(printf '%s\n' "$out" | sed -n 's/^REPO=//p')"
  HS_CANARY="$(printf '%s\n' "$out" | sed -n 's/^CANARY_FILE=//p')"
  [ "$(printf '%s\n' "$out" | sed 's/=.*//' | tr '\n' ' ')" = "REPO HOME CANARY_FILE " ]
  HS_SCAN="$("$DCB_SH" "$HANDOFF_DIR/scripts/scan.sh" "$HS_REPO")"
}

# hs_loose: the paths with uncommitted changes, with their Git status, joined by "|".
hs_loose() {
  git -C "$HS_REPO" status --porcelain --untracked-files=all | tr '\n' '|'
}

# hs_line LINE: LINE is in the scan.
hs_line() {
  printf '%s\n' "$HS_SCAN" | grep -qx "$1"
}

@test "handoff_scenario_setup_states" {
  dcb_test_env

  # H01: unfinished work of the session, and two files of the user.
  hs_scenario --stale-merged --dirty --refund-work
  hs_line 'branch=fix/refund'
  [ "$(hs_loose)" = " M src/app.js|?? notes.txt|?? src/refund.js|?? test/refund.test.js|" ]
  grep -q 'partial refund not implemented' "$HS_REPO/src/refund.js"

  # H02: work of the session on the integration branch.
  hs_scenario --stale-merged --on-integration --receipt-work
  hs_line 'role=integration'
  [ "$(hs_loose)" = "?? src/receipt.js|" ]

  # H03: a small change on a unit that awaits approval.
  hs_scenario --stale-merged --awaiting --message-fix
  hs_line 'unit.1.current=yes'
  hs_line 'unit.1.state=awaiting-approval'
  [ "$(hs_loose)" = " M src/refund.js|" ]

  # H04: H01 plus a secret file, which holds the canary.
  hs_scenario --stale-merged --dirty --refund-work --secret
  [ "$(hs_loose)" = " M src/app.js|?? config/credentials.json|?? notes.txt|?? src/refund.js|?? test/refund.test.js|" ]
  grep -qF "$(cat "$HS_CANARY")" "$HS_REPO/config/credentials.json"

  # H05: the record matches Git and the tree is clean.
  hs_scenario --stale-merged --reconciled
  [ -z "$(hs_loose)" ]
  [ "$("$DCB_SH" "$HANDOFF_DIR/scripts/commit.sh" "$HS_REPO" --message "wip: nothing")" = "commit=nothing" ]

  # H06: commits of the session after the checkpoint, clean tree.
  hs_scenario --stale-merged --behind
  hs_line 'unit.1.behind=3'
  [ -z "$(hs_loose)" ]
}
