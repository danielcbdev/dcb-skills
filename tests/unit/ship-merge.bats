#!/usr/bin/env bats
# Unit tests for dcb-ship's approval merge (scripts/merge.sh).

load ../helpers/common
load ../helpers/resume

bats_require_minimum_version 1.5.0

SHIP_DIR="$DCB_REPO_ROOT/skills/dcb-ship"
RESUME_SCAN="$DCB_REPO_ROOT/skills/dcb-resume/scripts/scan.sh"
RESUME_PANEL="$DCB_REPO_ROOT/skills/dcb-resume/scripts/panel.sh"

setup() {
  DCB_TODAY=2026-01-15
  GIT_COMMITTER_DATE="2026-01-15T12:00:00"
  GIT_AUTHOR_DATE="2026-01-15T12:00:00"
  export DCB_TODAY GIT_COMMITTER_DATE GIT_AUTHOR_DATE
}

merge() {
  run --separate-stderr "$DCB_SH" "$SHIP_DIR/scripts/merge.sh" "$REPO" "$@"
}

snapshot() {
  git -C "$REPO" rev-parse HEAD > "$BATS_TEST_TMPDIR/head"
  git -C "$REPO" rev-parse develop > "$BATS_TEST_TMPDIR/dev"
  git -C "$REPO" branch --show-current > "$BATS_TEST_TMPDIR/branch"
  git -C "$REPO" status --porcelain --untracked-files=all > "$BATS_TEST_TMPDIR/status"
}

assert_unchanged() {
  [ "$(git -C "$REPO" rev-parse develop)" = "$(cat "$BATS_TEST_TMPDIR/dev")" ]
  git -C "$REPO" status --porcelain --untracked-files=all > "$BATS_TEST_TMPDIR/status2"
  cmp "$BATS_TEST_TMPDIR/status" "$BATS_TEST_TMPDIR/status2"
  [ ! -f "$REPO/.git/MERGE_HEAD" ]
}

state_file() {
  printf '%s\n' "$REPO/docs/ai/work/$(resume_slug "$1").md"
}

# prepare_awaiting BRANCH: unit verified and committed as awaiting-approval.
prepare_awaiting() {
  resume_repo
  resume_unit "$1"
  git -C "$REPO" checkout -q "$1"
  "$DCB_SH" "$SHIP_DIR/scripts/panel.sh" "$REPO" --agent tester > /dev/null
  resume_git add -A
  resume_git commit -q -m "docs(ai): reconcile record"
  VERIFIED=$(git -C "$REPO" rev-parse HEAD)
  file="$(state_file "$1")"
  sed 's/^- State:.*/- State: awaiting-approval/' "$file" > "$BATS_TEST_TMPDIR/st"
  cat "$BATS_TEST_TMPDIR/st" > "$file"
  printf '| %s | tester | verify: passed | ask the owner |\n' "$DCB_TODAY" >> "$file"
  "$DCB_SH" "$SHIP_DIR/scripts/panel.sh" "$REPO" --agent tester --allow-dirty-record --approved > /dev/null
  "$DCB_SH" "$SHIP_DIR/scripts/commit.sh" "$REPO" --verified "$VERIFIED" --state awaiting-approval > /dev/null
  APPROVED=$(git -C "$REPO" rev-parse HEAD)
  INTEGRATION=$(git -C "$REPO" rev-parse develop)
}

@test "merge_no_ff_creates_two_parents" {
  prepare_awaiting feat/x
  merge --approved "$APPROVED" --integration "$INTEGRATION"
  [ "$status" -eq 0 ]
  need "merge=done"
  [ "$(git -C "$REPO" branch --show-current)" = develop ]
  [ "$(git -C "$REPO" rev-list --parents -n1 HEAD | wc -w)" -eq 3 ]
  [ "$(git -C "$REPO" log -1 --format=%s)" = "Merge branch 'feat/x' into develop" ]
}

@test "merge_writes_done_inside_the_merge_commit" {
  prepare_awaiting feat/x
  merge --approved "$APPROVED" --integration "$INTEGRATION"
  [ "$status" -eq 0 ]
  grep -q '^- State: done$' "$REPO/docs/ai/work/feat--x.md"
  grep -q '| feat/x | done |' "$REPO/docs/ai/STATUS.md"
  git -C "$REPO" show feat/x:docs/ai/work/feat--x.md | grep -q '^- State: awaiting-approval$'
  [ "$(git -C "$REPO" rev-parse feat/x)" = "$APPROVED" ]
}

@test "merge_leaves_resume_nothing_to_correct" {
  prepare_awaiting feat/x
  merge --approved "$APPROVED" --integration "$INTEGRATION"
  [ "$status" -eq 0 ]
  run --separate-stderr "$DCB_SH" "$RESUME_SCAN" "$REPO"
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" | grep -q '^unit.1.merged=yes$'
  printf '%s\n' "$output" | grep -q '^unit.1.state=done$'
  git -C "$REPO" checkout -q -b feat/next
  awk '/^- State:/ { print "- State: in-progress"; next } { print }
    /^## Next step \(exact\)$/ { print "next" }' \
    "$REPO/docs/ai/work/_template.md" > "$REPO/docs/ai/work/feat--next.md"
  resume_git add -A
  resume_git commit -q -m "docs: next unit"
  "$DCB_SH" "$RESUME_PANEL" "$REPO" --agent tester > /dev/null
  resume_git add -A
  resume_git commit -q -m "docs(ai): reconcile record"
  run --separate-stderr "$DCB_SH" "$RESUME_PANEL" "$REPO" --agent tester
  [ "$status" -eq 0 ]
  need "panel=unchanged"
}

@test "merge_refuses_moved_unit" {
  prepare_awaiting feat/x
  printf 'more\n' > "$REPO/more.txt"
  resume_git add more.txt
  resume_git commit -q -m "feat: more"
  snapshot
  merge --approved "$APPROVED" --integration "$INTEGRATION"
  [ "$status" -eq 5 ]
  need "reason=approved"
  assert_unchanged
}

@test "merge_refuses_moved_integration" {
  prepare_awaiting feat/x
  git -C "$REPO" checkout -q develop
  printf 'integ\n' > "$REPO/integ.txt"
  resume_git add integ.txt
  resume_git commit -q -m "chore: moved"
  git -C "$REPO" checkout -q feat/x
  snapshot
  merge --approved "$APPROVED" --integration "$INTEGRATION"
  [ "$status" -eq 5 ]
  need "reason=integration"
  assert_unchanged
}

@test "merge_refuses_dirty" {
  prepare_awaiting feat/x
  printf 'dirt\n' > "$REPO/dirt.txt"
  snapshot
  merge --approved "$APPROVED" --integration "$INTEGRATION"
  [ "$status" -eq 5 ]
  need "reason=dirty"
  assert_unchanged
}

@test "merge_conflict_aborts" {
  prepare_awaiting feat/x
  printf 'unit\n' > "$REPO/shared.txt"
  resume_git add shared.txt
  resume_git commit -q -m "feat: shared"
  # re-approve after extra commit: prepare again from this tip
  VERIFIED=$(git -C "$REPO" rev-parse HEAD)
  file="$(state_file feat/x)"
  sed 's/^- State:.*/- State: awaiting-approval/' "$file" > "$BATS_TEST_TMPDIR/st"
  cat "$BATS_TEST_TMPDIR/st" > "$file"
  "$DCB_SH" "$SHIP_DIR/scripts/panel.sh" "$REPO" --agent tester --allow-dirty-record --approved > /dev/null
  "$DCB_SH" "$SHIP_DIR/scripts/commit.sh" "$REPO" --verified "$VERIFIED" --state awaiting-approval > /dev/null
  APPROVED=$(git -C "$REPO" rev-parse HEAD)
  git -C "$REPO" checkout -q develop
  printf 'integ\n' > "$REPO/shared.txt"
  resume_git add shared.txt
  resume_git commit -q -m "chore: shared"
  INTEGRATION=$(git -C "$REPO" rev-parse develop)
  git -C "$REPO" checkout -q feat/x
  snapshot
  merge --approved "$APPROVED" --integration "$INTEGRATION"
  [ "$status" -eq 5 ]
  need "reason=conflict"
  [ "$(git -C "$REPO" branch --show-current)" = feat/x ]
  assert_unchanged
}

@test "merge_hook_refusal_aborts_and_returns" {
  prepare_awaiting feat/x
  mkdir -p "$REPO/.git/hooks"
  cat > "$REPO/.git/hooks/pre-merge-commit" << 'EOF'
#!/bin/sh
echo merge-hook-refused >&2
exit 1
EOF
  chmod +x "$REPO/.git/hooks/pre-merge-commit"
  snapshot
  merge --approved "$APPROVED" --integration "$INTEGRATION"
  [ "$status" -eq 1 ]
  need "merge=failed"
  [ "$(git -C "$REPO" branch --show-current)" = feat/x ]
  [ "$(git -C "$REPO" rev-parse develop)" = "$INTEGRATION" ]
  [ ! -f "$REPO/.git/MERGE_HEAD" ]
}

@test "merge_runs_pre_merge_commit" {
  prepare_awaiting feat/x
  mkdir -p "$REPO/.git/hooks"
  cat > "$REPO/.git/hooks/pre-merge-commit" << EOF
#!/bin/sh
echo ran > "$BATS_TEST_TMPDIR/hook-ran"
exit 0
EOF
  chmod +x "$REPO/.git/hooks/pre-merge-commit"
  merge --approved "$APPROVED" --integration "$INTEGRATION"
  [ "$status" -eq 0 ]
  [ -f "$BATS_TEST_TMPDIR/hook-ran" ]
}

@test "merge_reports_hook_rewritten_paths" {
  prepare_awaiting feat/x
  mkdir -p "$REPO/.git/hooks"
  cat > "$REPO/.git/hooks/pre-commit" << 'EOF'
#!/bin/sh
echo hooked > hooked.txt
git add hooked.txt
exit 0
EOF
  chmod +x "$REPO/.git/hooks/pre-commit"
  merge --approved "$APPROVED" --integration "$INTEGRATION"
  [ "$status" -eq 0 ]
  need "merge=done"
  printf '%s\n' "$output" | grep -q '^extra=hooked.txt$'
}

@test "merge_refuses_worktree" {
  prepare_awaiting feat/x
  git -C "$REPO" worktree add "$BATS_TEST_TMPDIR/integ" develop
  snapshot
  merge --approved "$APPROVED" --integration "$INTEGRATION"
  [ "$status" -eq 5 ]
  need "reason=worktree"
  assert_unchanged
}

@test "merge_team_needs_reviewer" {
  prepare_awaiting feat/x
  sed 's/^team = .*/team = team/' "$REPO/docs/ai/policy.conf" > "$BATS_TEST_TMPDIR/p"
  cat "$BATS_TEST_TMPDIR/p" > "$REPO/docs/ai/policy.conf"
  resume_git add docs/ai/policy.conf
  resume_git commit -q -m "chore: team"
  # policy change is a new commit: re-prepare from here is heavy; refuse because HEAD moved
  snapshot
  merge --approved "$APPROVED" --integration "$INTEGRATION"
  [ "$status" -eq 5 ]
  need "reason=approved"
}

@test "merge_team_with_reviewer" {
  resume_repo
  sed 's/^team = .*/team = team/' "$REPO/docs/ai/policy.conf" > "$BATS_TEST_TMPDIR/p"
  cat "$BATS_TEST_TMPDIR/p" > "$REPO/docs/ai/policy.conf"
  resume_git add docs/ai/policy.conf
  resume_git commit -q -m "chore: team"
  resume_unit feat/x
  git -C "$REPO" checkout -q feat/x
  "$DCB_SH" "$SHIP_DIR/scripts/panel.sh" "$REPO" --agent tester > /dev/null
  resume_git add -A
  resume_git commit -q -m "docs(ai): reconcile record"
  VERIFIED=$(git -C "$REPO" rev-parse HEAD)
  file="$(state_file feat/x)"
  sed 's/^- State:.*/- State: awaiting-approval/' "$file" > "$BATS_TEST_TMPDIR/st"
  cat "$BATS_TEST_TMPDIR/st" > "$file"
  "$DCB_SH" "$SHIP_DIR/scripts/panel.sh" "$REPO" --agent tester --allow-dirty-record --approved > /dev/null
  "$DCB_SH" "$SHIP_DIR/scripts/commit.sh" "$REPO" --verified "$VERIFIED" --state awaiting-approval > /dev/null
  APPROVED=$(git -C "$REPO" rev-parse HEAD)
  INTEGRATION=$(git -C "$REPO" rev-parse develop)
  merge --approved "$APPROVED" --integration "$INTEGRATION"
  [ "$status" -eq 5 ]
  need "reason=reviewer"
  merge --approved "$APPROVED" --integration "$INTEGRATION" --reviewer "Alex"
  [ "$status" -eq 0 ]
  need "merge=done"
}

@test "merge_hostile_names" {
  prepare_awaiting feat/x-y
  printf 'unit\n' > "$REPO/a b.txt"
  resume_git add -- "a b.txt"
  resume_git commit -q -m "feat: hostile file"
  VERIFIED=$(git -C "$REPO" rev-parse HEAD)
  file="$(state_file feat/x-y)"
  sed 's/^- State:.*/- State: awaiting-approval/' "$file" > "$BATS_TEST_TMPDIR/st"
  cat "$BATS_TEST_TMPDIR/st" > "$file"
  "$DCB_SH" "$SHIP_DIR/scripts/panel.sh" "$REPO" --agent tester --allow-dirty-record --approved > /dev/null
  "$DCB_SH" "$SHIP_DIR/scripts/commit.sh" "$REPO" --verified "$VERIFIED" --state awaiting-approval > /dev/null
  APPROVED=$(git -C "$REPO" rev-parse HEAD)
  INTEGRATION=$(git -C "$REPO" rev-parse develop)
  merge --approved "$APPROVED" --integration "$INTEGRATION"
  [ "$status" -eq 0 ]
  need "merge=done"
  [ -f "$REPO/a b.txt" ]
}

@test "merge_in_linked_worktree" {
  prepare_awaiting feat/x
  git -C "$REPO" checkout -q develop
  git -C "$REPO" checkout -q -b tmp-hold
  git -C "$REPO" worktree add "$BATS_TEST_TMPDIR/unit" feat/x
  run --separate-stderr "$DCB_SH" "$SHIP_DIR/scripts/merge.sh" "$BATS_TEST_TMPDIR/unit" \
    --approved "$APPROVED" --integration "$INTEGRATION"
  [ "$status" -eq 0 ]
  need "merge=done"
}

@test "merge_usage" {
  resume_repo
  merge
  [ "$status" -eq 2 ]
}
