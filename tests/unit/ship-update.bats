#!/usr/bin/env bats
# Unit tests for dcb-ship's update of the unit from the integration branch.

load ../helpers/common
load ../helpers/resume

bats_require_minimum_version 1.5.0

SHIP_DIR="$DCB_REPO_ROOT/skills/dcb-ship"

update() {
  run --separate-stderr "$DCB_SH" "$SHIP_DIR/scripts/update.sh" "$REPO"
}

snapshot() {
  git -C "$REPO" rev-parse HEAD > "$BATS_TEST_TMPDIR/head"
  git -C "$REPO" rev-parse develop > "$BATS_TEST_TMPDIR/dev"
  git -C "$REPO" status --porcelain --untracked-files=all > "$BATS_TEST_TMPDIR/status"
}

assert_unchanged() {
  [ "$(git -C "$REPO" rev-parse HEAD)" = "$(cat "$BATS_TEST_TMPDIR/head")" ]
  [ "$(git -C "$REPO" rev-parse develop)" = "$(cat "$BATS_TEST_TMPDIR/dev")" ]
  git -C "$REPO" status --porcelain --untracked-files=all > "$BATS_TEST_TMPDIR/status2"
  cmp "$BATS_TEST_TMPDIR/status" "$BATS_TEST_TMPDIR/status2"
  [ ! -f "$REPO/.git/MERGE_HEAD" ]
}

start_unit() {
  resume_repo
  resume_unit "$1"
  git -C "$REPO" checkout -q "$1"
  "$DCB_SH" "$SHIP_DIR/scripts/panel.sh" "$REPO" --agent tester > /dev/null
  resume_git add -A
  resume_git commit -q -m "docs(ai): reconcile record"
}

@test "update_nothing_when_current" {
  start_unit feat/x
  update
  [ "$status" -eq 0 ]
  need "update=nothing"
}

@test "update_refuses_nothing_to_ship" {
  resume_repo
  git -C "$REPO" checkout -q -b feat/empty
  git -C "$REPO" checkout -q develop
  printf 'more\n' > "$REPO/more.txt"
  resume_git add more.txt
  resume_git commit -q -m "chore: integration moved"
  git -C "$REPO" checkout -q feat/empty
  snapshot
  update
  [ "$status" -eq 5 ]
  need "update=refused"
  need "reason=nothing-to-ship"
  assert_unchanged
}

@test "update_merges_integration_into_unit" {
  start_unit feat/x
  git -C "$REPO" checkout -q develop
  printf 'integ\n' > "$REPO/integ.txt"
  resume_git add integ.txt
  resume_git commit -q -m "chore: integration work"
  git -C "$REPO" checkout -q feat/x
  update
  [ "$status" -eq 0 ]
  need "update=done"
  [ -f "$REPO/integ.txt" ]
  [ "$(git -C "$REPO" rev-list --parents -n1 HEAD | wc -w)" -eq 3 ]
  git -C "$REPO" merge-base --is-ancestor develop HEAD
}

@test "update_resolves_status_conflict" {
  resume_repo
  resume_unit feat/a
  git -C "$REPO" checkout -q feat/a
  printf 'a\n' > "$REPO/a.txt"
  "$DCB_SH" "$SHIP_DIR/scripts/panel.sh" "$REPO" --agent tester > /dev/null
  resume_git add -A
  resume_git commit -q -m "feat: a"
  git -C "$REPO" checkout -q develop
  resume_unit feat/b
  git -C "$REPO" checkout -q feat/b
  printf 'b\n' > "$REPO/b.txt"
  "$DCB_SH" "$SHIP_DIR/scripts/panel.sh" "$REPO" --agent tester > /dev/null
  resume_git add -A
  resume_git commit -q -m "feat: b"
  # merge a into develop with a rebuilt panel
  git -C "$REPO" checkout -q develop
  resume_git merge -q --no-ff --no-commit feat/a
  printf '# Status\nUpdated: 2026-01-15 · by: tester\n\n| Branch | State | Updated | Next step | File |\n|---|---|---|---|---|\n| feat/a | done | 2026-01-15 | - | docs/ai/work/feat--a.md |\n| feat/b | in-progress | 2026-01-15 | next for feat/b | docs/ai/work/feat--b.md |\n' > "$REPO/docs/ai/STATUS.md"
  resume_git add docs/ai
  resume_git commit -q --no-edit -m "Merge branch 'feat/a' into develop"
  git -C "$REPO" checkout -q feat/b
  update
  [ "$status" -eq 0 ]
  need "update=done"
  [ ! -f "$REPO/.git/MERGE_HEAD" ]
  grep -q 'feat/a' "$REPO/docs/ai/STATUS.md"
  grep -q 'feat/b' "$REPO/docs/ai/STATUS.md"
}

@test "update_aborts_other_conflict" {
  start_unit feat/x
  printf 'unit\n' > "$REPO/shared.txt"
  resume_git add shared.txt
  resume_git commit -q -m "feat: unit shared"
  git -C "$REPO" checkout -q develop
  printf 'integ\n' > "$REPO/shared.txt"
  resume_git add shared.txt
  resume_git commit -q -m "chore: integration shared"
  git -C "$REPO" checkout -q feat/x
  snapshot
  update
  [ "$status" -eq 5 ]
  need "reason=conflict"
  assert_unchanged
  grep -qx unit "$REPO/shared.txt"
}

@test "update_refuses_dirty" {
  start_unit feat/x
  printf 'dirt\n' > "$REPO/dirt.txt"
  snapshot
  update
  [ "$status" -eq 5 ]
  need "reason=dirty"
  assert_unchanged
}

@test "update_refuses_off_unit" {
  resume_repo
  snapshot
  update
  [ "$status" -eq 5 ]
  need "reason=role"
  assert_unchanged
}

@test "update_works_in_linked_worktree" {
  start_unit feat/x
  git -C "$REPO" checkout -q develop
  printf 'integ\n' > "$REPO/integ.txt"
  resume_git add integ.txt
  resume_git commit -q -m "chore: integration work"
  git -C "$REPO" worktree add "$BATS_TEST_TMPDIR/unit" feat/x
  run --separate-stderr "$DCB_SH" "$SHIP_DIR/scripts/update.sh" "$BATS_TEST_TMPDIR/unit"
  [ "$status" -eq 0 ]
  need "update=done"
}
