#!/usr/bin/env bats
# Unit tests for dcb-decide's read-only scan (scripts/scan.sh, scripts/lib/decide.sh).

load ../helpers/common
load ../helpers/resume
load ../helpers/decide

bats_require_minimum_version 1.5.0

scan() {
  run --separate-stderr "$DCB_SH" "$DECIDE_DIR/scripts/scan.sh" "${1:-$REPO}"
}

need_line() {
  printf '%s\n' "$output" | grep -qx "$1"
}

@test "scan_usage_exits_2" {
  run --separate-stderr "$DCB_SH" "$DECIDE_DIR/scripts/scan.sh"
  [ "$status" -eq 2 ]
  [ -z "$output" ]
}

@test "scan_not_set_up_exits_3" {
  make_repo empty
  scan
  [ "$status" -eq 3 ]
  [ -z "$output" ]
}

@test "scan_missing_decisions_folder_exits_3" {
  resume_repo
  scan
  [ "$status" -eq 3 ]
  [ -z "$output" ]
}

@test "scan_symlinked_decisions_exits_3" {
  local outside="$BATS_TEST_TMPDIR/outside-decisions"
  skip_on_windows
  decide_repo
  mkdir -p "$outside"
  rm -rf "$REPO/docs/ai/decisions"
  ln -s "$outside" "$REPO/docs/ai/decisions"
  scan
  [ "$status" -eq 3 ]
  [ -z "$output" ]
}

@test "scan_oversized_record_exits_3" {
  decide_repo
  decide_unit feat/x
  dd if=/dev/zero of="$REPO/docs/ai/decisions/0001-big.md" bs=1024 count=65 2> /dev/null
  scan
  [ "$status" -eq 3 ]
  [ -z "$output" ]
}

@test "scan_operation_in_progress_exits_4" {
  decide_repo
  git -C "$REPO" checkout -q -b side
  printf 'side\n' > "$REPO/conflict.txt"
  resume_git add -A
  resume_git commit -q -m "test: side"
  git -C "$REPO" checkout -q develop
  printf 'develop\n' > "$REPO/conflict.txt"
  resume_git add -A
  resume_git commit -q -m "test: develop"
  run resume_git merge -q --no-ff -m "merge: side" side
  [ "$status" -ne 0 ]
  scan
  [ "$status" -eq 4 ]
  [ -z "$output" ]
}

@test "scan_invalid_policy_exits_1" {
  decide_repo
  grep -v '^integration_branch' "$REPO/docs/ai/policy.conf" > "$BATS_TEST_TMPDIR/policy"
  cat "$BATS_TEST_TMPDIR/policy" > "$REPO/docs/ai/policy.conf"
  scan
  [ "$status" -eq 1 ]
  [ -z "$output" ]
}

@test "scan_roles" {
  decide_repo
  scan
  [ "$status" -eq 0 ]
  need_line "role=integration"
  git -C "$REPO" branch -f main develop
  git -C "$REPO" checkout -q main
  scan
  [ "$status" -eq 0 ]
  need_line "role=protected"
  decide_unit feat/x
  scan
  need_line "role=unit"
  need_line "merged=no"
  git -C "$REPO" checkout -q -b spike
  scan
  need_line "role=other"
  git -C "$REPO" checkout -q --detach
  scan
  need_line "role=detached"
  need_line "branch="
}

@test "scan_merged_unit" {
  decide_repo
  decide_unit feat/x
  resume_git add -A
  resume_git commit -q --allow-empty -m "feat: x"
  resume_merge feat/x
  git -C "$REPO" checkout -q feat/x
  scan
  [ "$status" -eq 0 ]
  need_line "role=unit"
  need_line "merged=yes"
}

@test "scan_never_writes" {
  local before after
  decide_repo
  decide_unit feat/a
  printf 'u\n' > "$REPO/untracked.txt"
  touch "$REPO/docs/ai/policy.conf"
  before="$(GIT_OPTIONAL_LOCKS=0 git -C "$REPO" status --porcelain)"
  sleep 1
  scan
  [ "$status" -eq 0 ]
  after="$(GIT_OPTIONAL_LOCKS=0 git -C "$REPO" status --porcelain)"
  [ "$before" = "$after" ]
}

@test "scan_in_linked_worktree" {
  local wt="$BATS_TEST_TMPDIR/linked tree"
  decide_repo
  resume_unit feat/w
  git -C "$REPO" worktree add -q "$wt" feat/w
  scan "$wt"
  [ "$status" -eq 0 ]
  need_line "root=$(cd "$wt" && pwd -P)"
  need_line "branch=feat/w"
  need_line "role=unit"
}

@test "scan_next_number_empty_is_0001" {
  decide_repo
  decide_unit feat/x
  scan
  [ "$status" -eq 0 ]
  need_line "next_decision=0001"
  need_line "next_question=0001"
  need_line "decisions=0"
  need_line "questions=0"
  need_line "duplicates=0"
}

@test "scan_next_number_sees_other_branch" {
  decide_repo
  decide_unit feat/other
  decide_write_decision 0003 taken Taken accepted
  resume_git add -A
  resume_git commit -q -m "docs: decision on other"
  decide_unit feat/current
  scan
  [ "$status" -eq 0 ]
  need_line "next_decision=0004"
  need_line "decisions=0"
}

@test "scan_next_number_sees_remote_ref" {
  decide_repo
  decide_unit feat/remote
  decide_write_decision 0005 remote Remote accepted
  resume_git add -A
  resume_git commit -q -m "docs: decision on remote"
  git -C "$REPO" update-ref refs/remotes/origin/feat/remote HEAD
  git -C "$REPO" checkout -q develop
  git -C "$REPO" branch -D feat/remote
  decide_unit feat/current
  scan
  [ "$status" -eq 0 ]
  need_line "next_decision=0006"
}

@test "scan_gap_not_filled" {
  decide_repo
  decide_unit feat/x
  decide_write_decision 0001 first First accepted
  decide_write_decision 0003 third Third accepted
  scan
  [ "$status" -eq 0 ]
  need_line "next_decision=0004"
}

@test "scan_reports_duplicate_never_renames" {
  decide_repo
  decide_unit feat/x
  decide_write_decision 0001 alpha Alpha accepted
  decide_write_decision 0001 beta Beta accepted
  scan
  [ "$status" -eq 0 ]
  need_line "duplicates=1"
  printf '%s\n' "$output" | grep -q '^duplicate.1=decision 0001 '
  [ -f "$REPO/docs/ai/decisions/0001-alpha.md" ]
  [ -f "$REPO/docs/ai/decisions/0001-beta.md" ]
}

@test "scan_lists_working_tree_records" {
  decide_repo
  decide_unit feat/x
  decide_write_decision 0001 store Store accepted 2026-01-11
  decide_write_question 0002 cache Cache open yes 2026-01-12
  scan
  [ "$status" -eq 0 ]
  need_line "decisions=1"
  need_line "decision.1.id=D-0001"
  need_line "decision.1.path=docs/ai/decisions/0001-store.md"
  need_line "decision.1.title=Store"
  need_line "decision.1.status=accepted"
  need_line "decision.1.date=2026-01-11"
  need_line "questions=1"
  need_line "question.1.id=Q-0002"
  need_line "question.1.blocks=yes"
  need_line "question.1.status=open"
  need_line "index_decisions=ok"
  need_line "index_questions=ok"
  need_line "language=en"
  need_line "team=solo"
  need_line "owner=Example Owner"
}

@test "scan_pt_br_fields_by_position" {
  decide_repo pt-BR
  decide_unit feat/x
  decide_write_decision 0001 banco Banco accepted
  scan
  [ "$status" -eq 0 ]
  need_line "language=pt-BR"
  need_line "decision.1.title=Banco"
  need_line "decision.1.status=accepted"
  need_line "index_decisions=ok"
}

@test "scan_index_no_table" {
  decide_repo
  decide_unit feat/x
  printf '# Decisions\n\nno table here\n' > "$REPO/docs/ai/decisions/README.md"
  scan
  [ "$status" -eq 0 ]
  need_line "index_decisions=no-table"
}

@test "scan_header_keys_in_order" {
  local root
  decide_repo
  decide_unit feat/x
  scan
  [ "$status" -eq 0 ]
  root="$(cd "$REPO" && pwd -P)"
  printf '%s\n' "$output" | awk 'NR <= 12 { print }' > "$BATS_TEST_TMPDIR/got"
  printf '%s\n' "root=$root" branch=feat/x role=unit merged=no integration=develop \
    language=en team=solo "owner=Example Owner" tree=clean next_decision=0001 \
    next_question=0001 duplicates=0 > "$BATS_TEST_TMPDIR/want"
  cmp "$BATS_TEST_TMPDIR/want" "$BATS_TEST_TMPDIR/got"
}
