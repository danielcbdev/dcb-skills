#!/usr/bin/env bats
# Unit tests for dcb-ship's read-only scan (scripts/scan.sh).

load ../helpers/common
load ../helpers/resume

bats_require_minimum_version 1.5.0

SHIP_DIR="$DCB_REPO_ROOT/skills/dcb-ship"

scan() {
  run --separate-stderr "$DCB_SH" "$SHIP_DIR/scripts/scan.sh" "${1:-$REPO}"
}

# start_unit BRANCH: set-up repository on BRANCH with a matching panel.
start_unit() {
  resume_repo
  resume_unit "$1"
  git -C "$REPO" checkout -q "$1"
  "$DCB_SH" "$SHIP_DIR/scripts/panel.sh" "$REPO" --agent tester > /dev/null
  resume_git add -A
  resume_git commit -q -m "docs(ai): reconcile record"
}

@test "scan_prints_verify_from_integration" {
  start_unit feat/x
  scan
  [ "$status" -eq 0 ]
  need "role=unit"
  need "verify_integration=make verify"
  need "verify_unit=make verify"
  need "verify_differs=no"
  need "team=solo"
  need "remote_ahead=no"
  need "integration_elsewhere=no"
  need "unit_sha=$(git -C "$REPO" rev-parse HEAD)"
  need "integration_sha=$(git -C "$REPO" rev-parse develop)"
}

@test "scan_verify_differs_when_unit_changes_it" {
  start_unit feat/x
  sed 's/^verify = .*/verify = make test/' "$REPO/docs/ai/policy.conf" > "$BATS_TEST_TMPDIR/p"
  cat "$BATS_TEST_TMPDIR/p" > "$REPO/docs/ai/policy.conf"
  resume_git add docs/ai/policy.conf
  resume_git commit -q -m "chore: change verify"
  scan
  [ "$status" -eq 0 ]
  need "verify_integration=make verify"
  need "verify_unit=make test"
  need "verify_differs=yes"
}

@test "scan_lists_open_questions" {
  start_unit feat/x
  mkdir -p "$REPO/docs/ai/questions"
  cat > "$REPO/docs/ai/questions/0001-refund.md" << 'EOF'
# Q-0001: refund
- ID: Q-0001
- Date: 2026-01-10
- Status: open
- Blocks: yes

## Context
## Options
## Recommendation
## Impact
EOF
  cat > "$REPO/docs/ai/questions/0002-note.md" << 'EOF'
# Q-0002: note
- ID: Q-0002
- Date: 2026-01-10
- Status: open
- Blocks: no

## Context
## Options
## Recommendation
## Impact
EOF
  resume_git add docs/ai/questions
  resume_git commit -q -m "docs: questions"
  scan
  [ "$status" -eq 0 ]
  need "questions=2"
  need "question.1.id=Q-0001"
  need "question.1.blocks=yes"
  need "question.1.path=docs/ai/questions/0001-refund.md"
  need "question.2.id=Q-0002"
  need "question.2.blocks=no"
}

@test "scan_remote_ahead" {
  start_unit feat/x
  git -C "$REPO" checkout -q develop
  printf 'remote\n' > "$REPO/remote.txt"
  resume_git add remote.txt
  resume_git commit -q -m "chore: remote"
  git -C "$REPO" update-ref refs/remotes/origin/develop HEAD
  git -C "$REPO" reset -q --hard HEAD~1
  git -C "$REPO" checkout -q feat/x
  scan
  [ "$status" -eq 0 ]
  need "remote_ahead=yes"
}

@test "scan_integration_elsewhere" {
  start_unit feat/x
  git -C "$REPO" worktree add "$BATS_TEST_TMPDIR/other" develop
  scan
  [ "$status" -eq 0 ]
  need "integration_elsewhere=yes"
}

@test "scan_never_writes" {
  start_unit feat/x
  git -C "$REPO" status --porcelain --untracked-files=all > "$BATS_TEST_TMPDIR/before"
  git -C "$REPO" rev-parse HEAD > "$BATS_TEST_TMPDIR/head"
  scan
  [ "$status" -eq 0 ]
  git -C "$REPO" status --porcelain --untracked-files=all > "$BATS_TEST_TMPDIR/after"
  cmp "$BATS_TEST_TMPDIR/before" "$BATS_TEST_TMPDIR/after"
  [ "$(git -C "$REPO" rev-parse HEAD)" = "$(cat "$BATS_TEST_TMPDIR/head")" ]
}

@test "scan_in_linked_worktree" {
  start_unit feat/x
  git -C "$REPO" checkout -q develop
  git -C "$REPO" worktree add "$BATS_TEST_TMPDIR/unit" feat/x
  scan "$BATS_TEST_TMPDIR/unit"
  [ "$status" -eq 0 ]
  need "role=unit"
  need "branch=feat/x"
}

@test "scan_usage" {
  run --separate-stderr "$DCB_SH" "$SHIP_DIR/scripts/scan.sh"
  [ "$status" -eq 2 ]
}
