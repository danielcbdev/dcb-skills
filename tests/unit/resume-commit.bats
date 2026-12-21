#!/usr/bin/env bats
# Unit tests for dcb-resume's reconciliation commit (scripts/commit.sh).

load ../helpers/common
load ../helpers/resume

bats_require_minimum_version 1.5.0

# commit_rec [ARGS...]: run commit.sh on $REPO with ARGS, stdout and stderr apart.
commit_rec() {
  run --separate-stderr "$DCB_SH" "$RESUME_DIR/scripts/commit.sh" "$REPO" "$@"
}

# status_file: path of the panel in $REPO.
status_file() {
  printf '%s\n' "$REPO/docs/ai/STATUS.md"
}

# state_file BRANCH: path of BRANCH's state file in $REPO.
state_file() {
  printf '%s\n' "$REPO/docs/ai/work/$(resume_slug "$1").md"
}

# on_unit BRANCH [STATE]: create BRANCH with its state file (resume_unit) and check it out.
on_unit() {
  resume_unit "$1" "${2:-in-progress}"
  git -C "$REPO" checkout -q "$1"
}

# edit_records BRANCH: append a line to STATUS.md and to BRANCH's state file.
edit_records() {
  printf 'status edit\n' >> "$(status_file)"
  printf 'state edit\n' >> "$(state_file "$1")"
}

# head_sha: full id of HEAD in $REPO.
head_sha() {
  git -C "$REPO" rev-parse HEAD
}

# commit_paths: the paths of the HEAD commit, one per line, sorted.
commit_paths() {
  git -C "$REPO" show --name-only --format= HEAD -- | LC_ALL=C sort
}

# assert_refused REASON BEFORE: exit 5, commit=refused, reason=REASON, HEAD still BEFORE.
assert_refused() {
  [ "$status" -eq 5 ]
  need "commit=refused"
  need "reason=$1"
  [ "$(head_sha)" = "$2" ]
}

@test "commit_refuses_on_integration" {
  local before
  resume_repo
  printf 'status edit\n' >> "$(status_file)"
  before="$(head_sha)"
  commit_rec
  assert_refused role "$before"
  [ -n "$(git -C "$REPO" status --porcelain -- docs/ai/STATUS.md)" ]
}

@test "commit_refuses_on_protected" {
  local before
  resume_repo
  git -C "$REPO" checkout -q main
  resume_git merge -q --ff-only develop
  printf 'status edit\n' >> "$(status_file)"
  before="$(head_sha)"
  commit_rec
  assert_refused role "$before"
}

@test "commit_refuses_on_other_branch" {
  local before
  resume_repo
  git -C "$REPO" checkout -q -b scratch
  printf 'status edit\n' >> "$(status_file)"
  before="$(head_sha)"
  commit_rec
  assert_refused role "$before"
}

@test "commit_refuses_merged_unit" {
  local before
  resume_repo
  resume_unit feat/x
  resume_merge feat/x
  git -C "$REPO" checkout -q feat/x
  edit_records feat/x
  before="$(head_sha)"
  commit_rec
  assert_refused merged "$before"
}

@test "commit_refuses_awaiting_without_flag" {
  local before
  resume_repo
  on_unit feat/x awaiting-approval
  edit_records feat/x
  before="$(head_sha)"
  commit_rec
  assert_refused awaiting-approval "$before"
  [[ "$stderr" == *approv* ]]
}

@test "commit_awaiting_with_approved" {
  local before
  resume_repo
  on_unit feat/x awaiting-approval
  edit_records feat/x
  before="$(head_sha)"
  commit_rec --approved
  [ "$status" -eq 0 ]
  need "commit=done"
  [ "$(head_sha)" != "$before" ]
  [ "$(git -C "$REPO" rev-parse HEAD^)" = "$before" ]
}

@test "commit_refuses_when_head_changes_before_staging" {
  resume_repo
  on_unit feat/x
  edit_records feat/x
  local before real_git stub="$BATS_TEST_TMPDIR/git-stub"
  before="$(head_sha)"
  real_git="$(command -v git)"
  mkdir -p "$stub"
  cat > "$stub/git" <<'EOF'
#!/bin/sh
case " $* " in
  *' diff --quiet '*) : > "$DCB_HEAD_CHECKPOINT" ;;
  *' symbolic-ref --quiet --no-recurse HEAD '*)
    if [ -f "$DCB_HEAD_CHECKPOINT" ]; then
      printf '%s\n' refs/heads/feat/other
      exit 0
    fi
    ;;
esac
exec "$DCB_REAL_GIT" "$@"
EOF
  chmod +x "$stub/git"
  DCB_REAL_GIT="$real_git" DCB_HEAD_CHECKPOINT="$stub/checkpoint" PATH="$stub:$PATH" commit_rec
  assert_refused changed-head "$before"
  [ -z "$(git -C "$REPO" diff --cached --name-only)" ]
}

@test "commit_refuses_other_staged" {
  local before
  resume_repo
  on_unit feat/x
  edit_records feat/x
  printf 'readme\n' > "$REPO/README.md"
  git -C "$REPO" add README.md
  before="$(head_sha)"
  commit_rec
  assert_refused staged-other "$before"
  # Nothing unstaged on the user's behalf.
  [ "$(git -C "$REPO" diff --cached --name-only)" = "README.md" ]
}

@test "commit_allows_staged_record_paths" {
  resume_repo
  on_unit feat/x
  edit_records feat/x
  git -C "$REPO" add docs/ai/STATUS.md
  commit_rec
  [ "$status" -eq 0 ]
  need "commit=done"
  [ "$(commit_paths)" = "$(printf '%s\n' docs/ai/STATUS.md docs/ai/work/feat--x.md)" ]
}

@test "commit_nothing_to_commit" {
  local before
  resume_repo
  on_unit feat/x
  before="$(head_sha)"
  commit_rec
  [ "$status" -eq 0 ]
  [ "$output" = "commit=nothing" ]
  [ "$(head_sha)" = "$before" ]
}

@test "commit_refuses_detached_head" {
  resume_repo
  on_unit feat/x
  resume_git checkout -q --detach
  edit_records feat/x
  local before
  before="$(head_sha)"
  commit_rec
  assert_refused role "$before"
}

@test "commit_approved_with_no_changes_does_not_write" {
  resume_repo
  on_unit feat/x awaiting-approval
  local before
  before="$(head_sha)"
  commit_rec --approved
  [ "$status" -eq 0 ]
  need "commit=nothing"
  [ "$(head_sha)" = "$before" ]
  [ -z "$(git -C "$REPO" status --porcelain)" ]
}

@test "commit_leaves_staged_record_when_working_copy_matches_head" {
  resume_repo
  on_unit feat/x
  printf '\nStaged record edit.\n' >> "$(status_file)"
  resume_git add -- docs/ai/STATUS.md
  resume_git show HEAD:docs/ai/STATUS.md > "$(status_file)"
  local before staged
  before="$(head_sha)"
  staged="$(resume_git diff --cached -- docs/ai/STATUS.md)"
  [ -n "$staged" ]
  commit_rec
  [ "$status" -eq 0 ]
  need "commit=nothing"
  [ "$(head_sha)" = "$before" ]
  [ "$(resume_git diff --cached -- docs/ai/STATUS.md)" = "$staged" ]
}

@test "commit_only_record_paths" {
  local before
  resume_repo
  on_unit feat/x
  printf 'one\n' > "$REPO/src.txt"
  resume_git add src.txt
  resume_git commit -q -m "test: src"
  edit_records feat/x
  printf 'two\n' >> "$REPO/src.txt"
  printf 'loose\n' > "$REPO/loose.txt"
  before="$(head_sha)"
  commit_rec
  [ "$status" -eq 0 ]
  need "commit=done"
  need "sha=$(git -C "$REPO" rev-parse --short HEAD)"
  [ "$(git -C "$REPO" rev-parse HEAD^)" = "$before" ]
  [ "$(commit_paths)" = "$(printf '%s\n' docs/ai/STATUS.md docs/ai/work/feat--x.md)" ]
  [ "$(git -C "$REPO" status --porcelain)" = "$(printf '%s\n' ' M src.txt' '?? loose.txt')" ]
}

@test "commit_only_the_changed_record_path" {
  resume_repo
  on_unit feat/x
  printf 'state edit\n' >> "$(state_file feat/x)"
  commit_rec
  [ "$status" -eq 0 ]
  need "commit=done"
  [ "$(commit_paths)" = "docs/ai/work/feat--x.md" ]
}

@test "commit_includes_untracked_state_file" {
  resume_repo
  git -C "$REPO" checkout -q -b feat/new
  printf -- '- State: in-progress\n' > "$(state_file feat/new)"
  printf 'status edit\n' >> "$(status_file)"
  printf 'loose\n' > "$REPO/loose.txt"
  commit_rec
  [ "$status" -eq 0 ]
  need "commit=done"
  [ "$(commit_paths)" = "$(printf '%s\n' docs/ai/STATUS.md docs/ai/work/feat--new.md)" ]
  [ "$(git -C "$REPO" status --porcelain)" = "?? loose.txt" ]
}

@test "commit_message_exact" {
  resume_repo
  on_unit feat/x
  edit_records feat/x
  commit_rec
  [ "$status" -eq 0 ]
  [ "$(git -C "$REPO" log -1 --format=%B)" = "docs(ai): reconcile record" ]
}

@test "commit_runs_hooks" {
  local before
  resume_repo
  on_unit feat/x
  mkdir -p "$BATS_TEST_TMPDIR/hooks"
  printf '#!/bin/sh\necho hook-ran > "%s"\nexit 1\n' "$BATS_TEST_TMPDIR/hook-ran" \
    > "$BATS_TEST_TMPDIR/hooks/pre-commit"
  chmod +x "$BATS_TEST_TMPDIR/hooks/pre-commit"
  git -C "$REPO" config core.hooksPath "$BATS_TEST_TMPDIR/hooks"
  edit_records feat/x
  cp "$(status_file)" "$BATS_TEST_TMPDIR/status-before"
  cp "$(state_file feat/x)" "$BATS_TEST_TMPDIR/state-before"
  before="$(head_sha)"
  commit_rec
  [ "$status" -eq 1 ]
  need "commit=failed"
  lack "commit=done"
  [ -f "$BATS_TEST_TMPDIR/hook-ran" ]
  [ "$(head_sha)" = "$before" ]
  cmp "$BATS_TEST_TMPDIR/status-before" "$(status_file)"
  cmp "$BATS_TEST_TMPDIR/state-before" "$(state_file feat/x)"
  [ "$(git -C "$REPO" diff HEAD --name-only | LC_ALL=C sort)" = \
    "$(printf '%s\n' docs/ai/STATUS.md docs/ai/work/feat--x.md)" ]
  # The index holds only the two record paths (staged by the failed run; nothing else).
  [ "$(git -C "$REPO" diff --cached --name-only | LC_ALL=C sort)" = \
    "$(printf '%s\n' docs/ai/STATUS.md docs/ai/work/feat--x.md)" ]
  # A second run after the hook is fixed commits them.
  printf '#!/bin/sh\nexit 0\n' > "$BATS_TEST_TMPDIR/hooks/pre-commit"
  commit_rec
  [ "$status" -eq 0 ]
  need "commit=done"
  [ "$(commit_paths)" = "$(printf '%s\n' docs/ai/STATUS.md docs/ai/work/feat--x.md)" ]
}

@test "commit_refuses_symlinked_record" {
  local outside="$BATS_TEST_TMPDIR/outside-state.md" before
  resume_repo
  on_unit feat/x
  cp "$(state_file feat/x)" "$outside"
  printf 'outside edit\n' >> "$outside"
  cp "$outside" "$BATS_TEST_TMPDIR/before"
  rm -f "$(state_file feat/x)"
  if ! ln -s "$outside" "$(state_file feat/x)" 2> /dev/null || [ ! -L "$(state_file feat/x)" ]; then
    skip "symlinks are not available on this system"
  fi
  printf 'status edit\n' >> "$(status_file)"
  before="$(head_sha)"
  commit_rec
  [ "$status" -eq 3 ]
  lack "commit=done"
  [ "$(head_sha)" = "$before" ]
  [ -L "$(state_file feat/x)" ]
  cmp "$BATS_TEST_TMPDIR/before" "$outside"
  [ -z "$(git -C "$REPO" diff --cached --name-only)" ]
}

@test "commit_refuses_symlinked_status" {
  local outside="$BATS_TEST_TMPDIR/outside-status.md" before
  resume_repo
  on_unit feat/x
  cp "$(status_file)" "$outside"
  printf 'outside edit\n' >> "$outside"
  rm -f "$(status_file)"
  if ! ln -s "$outside" "$(status_file)" 2> /dev/null || [ ! -L "$(status_file)" ]; then
    skip "symlinks are not available on this system"
  fi
  before="$(head_sha)"
  commit_rec
  [ "$status" -eq 3 ]
  lack "commit=done"
  [ "$(head_sha)" = "$before" ]
  [ -z "$(git -C "$REPO" diff --cached --name-only)" ]
}

@test "commit_usage" {
  resume_repo
  on_unit feat/x
  commit_rec --bogus
  [ "$status" -eq 2 ]
  run --separate-stderr "$DCB_SH" "$RESUME_DIR/scripts/commit.sh"
  [ "$status" -eq 2 ]
}
