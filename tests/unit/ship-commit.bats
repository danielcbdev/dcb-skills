#!/usr/bin/env bats
# Unit tests for dcb-ship's record commit (scripts/commit.sh).

load ../helpers/common
load ../helpers/resume

bats_require_minimum_version 1.5.0

SHIP_DIR="$DCB_REPO_ROOT/skills/dcb-ship"

setup() {
  DCB_TODAY=2026-01-15
  GIT_COMMITTER_DATE="2026-01-15T12:00:00"
  GIT_AUTHOR_DATE="2026-01-15T12:00:00"
  export DCB_TODAY GIT_COMMITTER_DATE GIT_AUTHOR_DATE
}

ship_commit() {
  run --separate-stderr "$DCB_SH" "$SHIP_DIR/scripts/commit.sh" "$REPO" "$@"
}

state_file() {
  printf '%s\n' "$REPO/docs/ai/work/$(resume_slug "$1").md"
}

snapshot() {
  git -C "$REPO" rev-parse HEAD > "$BATS_TEST_TMPDIR/head"
  git -C "$REPO" status --porcelain --untracked-files=all > "$BATS_TEST_TMPDIR/status"
  git -C "$REPO" diff > "$BATS_TEST_TMPDIR/diff"
  git -C "$REPO" diff --cached > "$BATS_TEST_TMPDIR/cached"
}

assert_unchanged() {
  [ "$(git -C "$REPO" rev-parse HEAD)" = "$(cat "$BATS_TEST_TMPDIR/head")" ]
  git -C "$REPO" status --porcelain --untracked-files=all > "$BATS_TEST_TMPDIR/status2"
  cmp "$BATS_TEST_TMPDIR/status" "$BATS_TEST_TMPDIR/status2"
  git -C "$REPO" diff > "$BATS_TEST_TMPDIR/diff2"
  cmp "$BATS_TEST_TMPDIR/diff" "$BATS_TEST_TMPDIR/diff2"
}

# start_ready BRANCH: unit with a matching panel; SHA is the verified tip.
start_ready() {
  resume_repo
  resume_unit "$1"
  git -C "$REPO" checkout -q "$1"
  "$DCB_SH" "$SHIP_DIR/scripts/panel.sh" "$REPO" --agent tester > /dev/null
  resume_git add -A
  resume_git commit -q -m "docs(ai): reconcile record"
  VERIFIED=$(git -C "$REPO" rev-parse HEAD)
}

write_awaiting() {
  local file
  file="$(state_file "$1")"
  sed 's/^- State:.*/- State: awaiting-approval/' "$file" > "$BATS_TEST_TMPDIR/st"
  cat "$BATS_TEST_TMPDIR/st" > "$file"
  printf '| %s | tester | verify: passed | ask the owner |\n' "$DCB_TODAY" >> "$file"
  "$DCB_SH" "$SHIP_DIR/scripts/panel.sh" "$REPO" --agent tester --allow-dirty-record --approved > /dev/null
}

@test "commit_awaiting_only_record_paths" {
  start_ready feat/x
  write_awaiting feat/x
  ship_commit --verified "$VERIFIED" --state awaiting-approval
  [ "$status" -eq 0 ]
  need "commit=done"
  [ "$(git -C "$REPO" diff-tree --no-commit-id --name-only -r HEAD | LC_ALL=C sort)" = \
    "$(printf '%s\n' docs/ai/STATUS.md docs/ai/work/feat--x.md | LC_ALL=C sort)" ]
  grep -q '^- State: awaiting-approval$' "$(state_file feat/x)"
}

@test "commit_refuses_unverified_head" {
  start_ready feat/x
  write_awaiting feat/x
  snapshot
  ship_commit --verified "0000000000000000000000000000000000000000" --state awaiting-approval
  [ "$status" -eq 5 ]
  need "commit=refused"
  need "reason=unverified"
  assert_unchanged
}

@test "commit_refuses_extra_path" {
  start_ready feat/x
  write_awaiting feat/x
  printf 'x\n' > "$REPO/extra.txt"
  snapshot
  ship_commit --verified "$VERIFIED" --state awaiting-approval
  [ "$status" -eq 5 ]
  need "reason=extra-path"
  assert_unchanged
}

@test "commit_refuses_off_a_unit_branch" {
  start_ready feat/x
  git -C "$REPO" checkout -q develop
  snapshot
  ship_commit --verified "$(git -C "$REPO" rev-parse HEAD)" --state awaiting-approval
  [ "$status" -eq 5 ]
  need "reason=role"
  assert_unchanged
}

@test "commit_refuses_a_merged_unit" {
  start_ready feat/x
  resume_merge feat/x
  git -C "$REPO" checkout -q feat/x
  snapshot
  ship_commit --verified "$(git -C "$REPO" rev-parse HEAD)" --state awaiting-approval
  [ "$status" -eq 5 ]
  need "reason=merged"
  assert_unchanged
}

@test "commit_refuses_wrong_state" {
  start_ready feat/x
  snapshot
  ship_commit --verified "$VERIFIED" --state awaiting-approval
  [ "$status" -eq 5 ]
  need "reason=state"
  assert_unchanged
}

@test "commit_refuses_stale_panel" {
  start_ready feat/x
  file="$(state_file feat/x)"
  sed 's/^- State:.*/- State: awaiting-approval/' "$file" > "$BATS_TEST_TMPDIR/st"
  cat "$BATS_TEST_TMPDIR/st" > "$file"
  snapshot
  ship_commit --verified "$VERIFIED" --state awaiting-approval
  [ "$status" -eq 5 ]
  need "reason=stale-panel"
  assert_unchanged
}

@test "commit_in_progress_after_changes" {
  start_ready feat/x
  write_awaiting feat/x
  ship_commit --verified "$VERIFIED" --state awaiting-approval
  [ "$status" -eq 0 ]
  VERIFIED=$(git -C "$REPO" rev-parse HEAD)
  file="$(state_file feat/x)"
  sed 's/^- State:.*/- State: in-progress/' "$file" > "$BATS_TEST_TMPDIR/st"
  cat "$BATS_TEST_TMPDIR/st" > "$file"
  "$DCB_SH" "$SHIP_DIR/scripts/panel.sh" "$REPO" --agent tester --allow-dirty-record --approved > /dev/null
  ship_commit --verified "$VERIFIED" --state in-progress
  [ "$status" -eq 0 ]
  need "commit=done"
  grep -q '^- State: in-progress$' "$(state_file feat/x)"
}

@test "commit_runs_hooks" {
  start_ready feat/x
  write_awaiting feat/x
  mkdir -p "$REPO/.git/hooks"
  cat > "$REPO/.git/hooks/pre-commit" << 'EOF'
#!/bin/sh
echo hook-refused >&2
exit 1
EOF
  chmod +x "$REPO/.git/hooks/pre-commit"
  ship_commit --verified "$VERIFIED" --state awaiting-approval
  [ "$status" -eq 1 ]
  need "commit=failed"
  [ "$(git -C "$REPO" rev-parse HEAD)" = "$VERIFIED" ]
}

@test "commit_usage" {
  resume_repo
  ship_commit
  [ "$status" -eq 2 ]
}
