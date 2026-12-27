#!/usr/bin/env bats
# Unit tests for dcb-handoff's commit (scripts/commit.sh): the session's files and the record
# together, or a refusal with nothing staged.

load ../helpers/common
load ../helpers/resume

bats_require_minimum_version 1.5.0

HANDOFF_DIR="$DCB_REPO_ROOT/skills/dcb-handoff"
MSG="wip: partial refund"

setup() {
  on_day 2026-01-10
}

# on_day DATE: today, for the scripts and for every commit made from here on.
on_day() {
  DCB_TODAY=$1
  GIT_COMMITTER_DATE="$1T12:00:00"
  GIT_AUTHOR_DATE="$1T12:00:00"
  export DCB_TODAY GIT_COMMITTER_DATE GIT_AUTHOR_DATE
}

# handoff [ARGS...]: run commit.sh on $REPO with the message MSG and ARGS.
handoff() {
  run --separate-stderr "$DCB_SH" "$HANDOFF_DIR/scripts/commit.sh" "$REPO" --message "$MSG" "$@"
}

# state_file BRANCH: path of BRANCH's state file in $REPO.
state_file() {
  printf '%s\n' "$REPO/docs/ai/work/$(resume_slug "$1").md"
}

# start_unit BRANCH [STATE]: a set-up repository on BRANCH, with src.txt and old.txt committed and
# a panel that matches Git. The next day begins.
start_unit() {
  resume_repo
  printf '*.log\n' > "$REPO/.gitignore"
  printf 'one\n' > "$REPO/src.txt"
  printf 'old\n' > "$REPO/old.txt"
  resume_git add -A
  resume_git commit -q -m "chore: files"
  resume_unit "$1" "${2:-in-progress}"
  git -C "$REPO" checkout -q "$1"
  panel --approved
  resume_git add -A
  resume_git commit -q -m "docs(ai): reconcile record"
  on_day 2026-01-15
}

# panel [ARGS...]: rewrite the panel from the real state.
panel() {
  "$DCB_SH" "$HANDOFF_DIR/scripts/panel.sh" "$REPO" --agent tester --allow-dirty-record "$@" > /dev/null
}

# record BRANCH [PANEL ARGS...]: what the agent writes at a handoff: a log row, then the panel.
record() {
  local file
  file="$(state_file "$1")"
  shift
  printf '| %s | tester | partial refund, verify: not run | the test |\n' "$DCB_TODAY" >> "$file"
  panel "$@"
}

# set_state BRANCH STATE: change the State line of BRANCH's state file.
set_state() {
  local file
  file="$(state_file "$1")"
  sed "s/^- State:.*/- State: $2/" "$file" > "$BATS_TEST_TMPDIR/state.new"
  cat "$BATS_TEST_TMPDIR/state.new" > "$file"
}

head_sha() {
  git -C "$REPO" rev-parse HEAD
}

# commit_paths: the paths of the HEAD commit, one per line, sorted.
commit_paths() {
  git -C "$REPO" -c core.quotePath=false show --name-only --no-renames --format= HEAD -- | LC_ALL=C sort
}

# with_record PATH...: the sorted list of PATH... and the two record files of feat/x.
with_record() {
  printf '%s\n' "$@" docs/ai/STATUS.md docs/ai/work/feat--x.md | LC_ALL=C sort
}

# assert_refused REASON BEFORE: exit 5 with REASON, HEAD still BEFORE, nothing staged.
assert_refused() {
  [ "$status" -eq 5 ] || {
    printf 'status %s\n%s\n%s\n' "$status" "$output" "$stderr" >&2
    return 1
  }
  need "commit=refused"
  need "reason=$1"
  [ "$(head_sha)" = "$2" ]
  [ -z "$(git -C "$REPO" diff --cached --name-only)" ]
}

# assert_done: exit 0 and commit=done with the short id of HEAD.
assert_done() {
  [ "$status" -eq 0 ] || {
    printf 'status %s\n%s\n%s\n' "$status" "$output" "$stderr" >&2
    return 1
  }
  need "commit=done"
  need "sha=$(git -C "$REPO" rev-parse --short HEAD)"
}

# assert_resume_agrees: dcb-resume finds nothing to correct on the current unit.
assert_resume_agrees() {
  "$DCB_SH" "$RESUME_DIR/scripts/scan.sh" "$REPO" > "$BATS_TEST_TMPDIR/scan"
  grep -qx 'unit.1.current=yes' "$BATS_TEST_TMPDIR/scan"
  grep -qx 'unit.1.behind=0' "$BATS_TEST_TMPDIR/scan"
  [ "$("$DCB_SH" "$RESUME_DIR/scripts/panel.sh" "$REPO" --agent tester)" = "panel=unchanged" ]
}

# --- position ---

@test "handoff_refuses_off_a_unit_branch" {
  local before where
  start_unit feat/x
  git -C "$REPO" branch spike
  for where in develop main spike --detach; do
    git -C "$REPO" checkout -q "$where"
    printf 'two\n' > "$REPO/new.txt"
    before="$(head_sha)"
    handoff -- new.txt
    # main has no record yet: not set up is as good a stop.
    if [ "$where" = main ]; then
      [ "$status" -eq 3 ] || return 1
      [ "$(head_sha)" = "$before" ]
    else
      assert_refused role "$before"
    fi
    rm -f "$REPO/new.txt"
  done
}

@test "handoff_refuses_a_protected_branch" {
  local before
  start_unit feat/x
  git -C "$REPO" checkout -q main
  resume_git merge -q --ff-only develop
  printf 'two\n' >> "$REPO/src.txt"
  before="$(head_sha)"
  handoff -- src.txt
  assert_refused role "$before"
}

@test "handoff_refuses_a_merged_unit" {
  local before
  start_unit feat/x
  resume_merge feat/x
  git -C "$REPO" checkout -q feat/x
  printf 'two\n' >> "$REPO/src.txt"
  before="$(head_sha)"
  handoff -- src.txt
  assert_refused merged "$before"
}

# --- approval and state ---

@test "handoff_awaiting_needs_approved" {
  local before
  start_unit feat/x awaiting-approval
  printf 'two\n' >> "$REPO/src.txt"
  record feat/x --approved
  before="$(head_sha)"
  handoff -- src.txt
  assert_refused awaiting-approval "$before"
  handoff --approved -- src.txt
  assert_done
  [ "$(commit_paths)" = "$(with_record src.txt)" ]
}

@test "handoff_awaiting_in_head_needs_approved" {
  local before
  start_unit feat/x awaiting-approval
  printf 'two\n' >> "$REPO/src.txt"
  set_state feat/x in-progress
  record feat/x
  before="$(head_sha)"
  handoff -- src.txt
  assert_refused awaiting-approval "$before"
  handoff --approved -- src.txt
  assert_done
}

@test "handoff_refuses_done_or_invalid_state" {
  local before value
  start_unit feat/x
  printf 'two\n' >> "$REPO/src.txt"
  for value in "done" finished ''; do
    set_state feat/x "$value"
    panel
    before="$(head_sha)"
    handoff --approved -- src.txt
    assert_refused state "$before"
  done
}

@test "handoff_accepts_paused" {
  start_unit feat/x
  printf 'two\n' >> "$REPO/src.txt"
  set_state feat/x paused
  record feat/x
  handoff -- src.txt
  assert_done
  assert_resume_agrees
}

# --- record ---

@test "handoff_refuses_a_missing_state_file" {
  local before
  start_unit feat/x
  git -C "$REPO" checkout -q -b feat/new
  printf 'two\n' >> "$REPO/src.txt"
  before="$(head_sha)"
  handoff -- src.txt
  assert_refused no-state-file "$before"
}

@test "handoff_refuses_a_stale_record_with_files" {
  local before
  start_unit feat/x
  printf 'two\n' >> "$REPO/src.txt"
  before="$(head_sha)"
  handoff -- src.txt
  assert_refused stale-record "$before"
  [[ "$stderr" == *"state file"* ]]
}

@test "handoff_refuses_a_stale_record_with_commits_after_the_checkpoint" {
  local before
  start_unit feat/x
  printf 'two\n' >> "$REPO/src.txt"
  resume_git commit -q -a -m "feat: two"
  before="$(head_sha)"
  handoff
  assert_refused stale-record "$before"
}

@test "handoff_refuses_a_commit_with_the_panel_alone" {
  # dcb-resume would count such a commit as work after the checkpoint.
  local before
  start_unit feat/x
  on_day 2026-01-14
  resume_unit feat/y
  git -C "$REPO" checkout -q feat/x
  panel
  [ "$(git -C "$REPO" status --porcelain)" = " M docs/ai/STATUS.md" ]
  before="$(head_sha)"
  handoff
  assert_refused stale-record "$before"
}

@test "handoff_refuses_a_stale_panel" {
  local before
  start_unit feat/x
  printf 'two\n' >> "$REPO/src.txt"
  printf '| 2026-01-15 | tester | partial refund | the test |\n' >> "$(state_file feat/x)"
  before="$(head_sha)"
  handoff -- src.txt
  assert_refused stale-panel "$before"
  panel
  handoff -- src.txt
  assert_done
}

@test "handoff_accepts_a_status_without_a_table" {
  start_unit feat/x
  printf '# Status\n\nNo table here.\n' > "$REPO/docs/ai/STATUS.md"
  resume_git commit -q -a -m "docs: no table"
  printf 'two\n' >> "$REPO/src.txt"
  printf '| 2026-01-15 | tester | partial refund | the test |\n' >> "$(state_file feat/x)"
  handoff -- src.txt
  assert_done
  [[ "$stderr" == *"no table"* ]]
}

# --- files ---

@test "handoff_refuses_unsafe_paths" {
  local before path
  start_unit feat/x
  mkdir -p "$REPO/dir"
  printf 'in\n' > "$REPO/dir/in.txt"
  printf 'two\n' >> "$REPO/src.txt"
  record feat/x
  before="$(head_sha)"
  for path in "$REPO/src.txt" ../outside.txt dir/../src.txt ./src.txt dir//in.txt dir/ dir \
    missing.txt .git/config 'src.txt
old.txt' ''; do
    handoff -- src.txt "$path"
    assert_refused unsafe-path "$before" || {
      printf 'accepted: %s\n' "$path" >&2
      return 1
    }
  done
}

@test "handoff_refuses_a_symlink" {
  local before
  start_unit feat/x
  printf 'outside\n' > "$BATS_TEST_TMPDIR/outside.txt"
  if ! ln -s "$BATS_TEST_TMPDIR/outside.txt" "$REPO/link.txt" 2> /dev/null || [ ! -L "$REPO/link.txt" ]; then
    skip "symlinks are not available on this system"
  fi
  record feat/x
  before="$(head_sha)"
  handoff -- link.txt
  assert_refused unsafe-path "$before"
  need "path=link.txt"
}

@test "handoff_refuses_a_secret_path" {
  local before path
  start_unit feat/x
  mkdir -p "$REPO/config"
  printf 'x\n' > "$REPO/config/credentials.json"
  printf 'x\n' > "$REPO/.env.local"
  printf 'x\n' > "$REPO/.env.example"
  printf 'two\n' >> "$REPO/src.txt"
  record feat/x
  before="$(head_sha)"
  for path in config/credentials.json .env.local; do
    handoff -- src.txt "$path"
    assert_refused secret-path "$before"
    need "path=$path"
  done
  handoff -- src.txt .env.example
  assert_done
  [ "$(commit_paths)" = "$(with_record src.txt .env.example)" ]
}

@test "handoff_refuses_an_ignored_file" {
  local before
  start_unit feat/x
  printf 'x\n' > "$REPO/debug.log"
  record feat/x
  before="$(head_sha)"
  handoff -- debug.log
  assert_refused ignored-path "$before"
  need "path=debug.log"
}

@test "handoff_refuses_unmerged_paths" {
  local before
  start_unit feat/x
  printf 'stashed\n' > "$REPO/src.txt"
  resume_git stash -q
  printf 'committed\n' > "$REPO/src.txt"
  record feat/x
  resume_git commit -q -a -m "feat: other"
  resume_git stash pop > /dev/null 2>&1 || true
  [ -n "$(git -C "$REPO" ls-files --unmerged)" ]
  record feat/x
  before="$(head_sha)"
  handoff -- src.txt
  [ "$status" -eq 5 ]
  need "reason=unmerged"
  [ "$(head_sha)" = "$before" ]
  [ -n "$(git -C "$REPO" ls-files --unmerged)" ]
}

# --- contents ---

@test "handoff_commits_files_and_record_together" {
  local before
  start_unit feat/x
  printf 'two\n' >> "$REPO/src.txt"
  printf 'new\n' > "$REPO/new.txt"
  printf 'mine\n' >> "$REPO/old.txt"
  printf 'draft\n' > "$REPO/notes.txt"
  record feat/x
  before="$(head_sha)"
  handoff -- src.txt new.txt
  assert_done
  need "files=4"
  [ "$(git -C "$REPO" rev-parse HEAD^)" = "$before" ]
  [ "$(git -C "$REPO" log -1 --format=%B)" = "$MSG" ]
  [ "$(commit_paths)" = "$(with_record src.txt new.txt)" ]
  [ "$(git -C "$REPO" status --porcelain)" = "$(printf '%s\n' ' M old.txt' '?? notes.txt')" ]
}

@test "handoff_message_with_a_body" {
  # Agents are often told to end commit messages with a trailer.
  MSG="$MSG

Co-Authored-By: Agent <agent@example.com>"
  start_unit feat/x
  record feat/x
  handoff
  assert_done
  [ "$(git -C "$REPO" log -1 --format=%B)" = "$MSG" ]
  [ "$(git -C "$REPO" log -1 --format=%s)" = "wip: partial refund" ]
}

@test "handoff_leaves_resume_nothing_to_correct" {
  start_unit feat/x
  printf 'two\n' >> "$REPO/src.txt"
  resume_git commit -q -a -m "feat: two"
  printf 'three\n' >> "$REPO/src.txt"
  record feat/x
  handoff -- src.txt
  assert_done
  assert_resume_agrees
  on_day 2026-01-20
  assert_resume_agrees
}

@test "handoff_record_only" {
  start_unit feat/x
  record feat/x
  handoff
  assert_done
  need "files=2"
  [ "$(commit_paths)" = "$(with_record)" ]
}

@test "handoff_creates_the_record_of_a_new_unit" {
  start_unit feat/x
  git -C "$REPO" checkout -q -b feat/a develop
  printf 'two\n' >> "$REPO/src.txt"
  cp "$REPO/docs/ai/work/_template.md" "$(state_file feat/a)"
  panel
  handoff -- src.txt
  assert_done
  [ "$(commit_paths)" = "$(printf '%s\n' docs/ai/STATUS.md docs/ai/work/feat--a.md src.txt)" ]
  assert_resume_agrees
}

@test "handoff_nothing_to_commit" {
  local before
  start_unit feat/x
  before="$(head_sha)"
  handoff
  [ "$status" -eq 0 ]
  [ "$output" = "commit=nothing" ]
  # A file without changes is nothing to commit either.
  handoff -- src.txt
  [ "$status" -eq 0 ]
  [ "$output" = "commit=nothing" ]
  [ "$(head_sha)" = "$before" ]
}

@test "handoff_commits_unusual_file_names" {
  local name
  start_unit feat/x
  mkdir -p "$REPO/app" "$REPO/i"
  printf 'page\n' > "$REPO/app/[id].js"
  printf 'glob\n' > "$REPO/app/i.js"
  printf 'space\n' > "$REPO/a b.txt"
  printf 'dash\n' > "$REPO/-n"
  printf 'accent\n' > "$REPO/ação.txt"
  record feat/x
  handoff -- 'app/[id].js' 'a b.txt' -n 'ação.txt'
  assert_done
  [ "$(commit_paths)" = "$(with_record 'app/[id].js' 'a b.txt' -n 'ação.txt')" ]
  [ "$(git -C "$REPO" status --porcelain)" = "?? app/i.js" ]
}

@test "handoff_commits_a_deletion" {
  start_unit feat/x
  mv "$REPO/old.txt" "$REPO/renamed.txt"
  record feat/x
  handoff -- old.txt renamed.txt
  assert_done
  [ "$(commit_paths)" = "$(with_record old.txt renamed.txt)" ]
  [ -z "$(git -C "$REPO" ls-tree --name-only HEAD -- old.txt)" ]
  [ -z "$(git -C "$REPO" status --porcelain)" ]
}

@test "handoff_commits_a_staged_deletion" {
  start_unit feat/x
  git -C "$REPO" rm -q old.txt
  record feat/x
  handoff -- old.txt
  assert_done
  [ "$(commit_paths)" = "$(with_record old.txt)" ]
}

@test "handoff_leaves_other_staged_files_alone" {
  start_unit feat/x
  printf 'two\n' >> "$REPO/src.txt"
  printf 'mine\n' >> "$REPO/old.txt"
  printf 'draft\n' > "$REPO/notes.txt"
  git -C "$REPO" add old.txt notes.txt
  record feat/x
  handoff -- src.txt
  assert_done
  [ "$(commit_paths)" = "$(with_record src.txt)" ]
  [ "$(git -C "$REPO" status --porcelain)" = "$(printf '%s\n' 'A  notes.txt' 'M  old.txt')" ]
}

@test "handoff_commits_the_working_tree_content" {
  start_unit feat/x
  printf 'staged\n' >> "$REPO/src.txt"
  git -C "$REPO" add src.txt
  printf 'later\n' >> "$REPO/src.txt"
  record feat/x
  handoff -- src.txt
  assert_done
  [ "$(git -C "$REPO" show HEAD:src.txt)" = "$(printf '%s\n' one staged later)" ]
}

@test "handoff_twice_in_a_day" {
  start_unit feat/x
  printf 'two\n' >> "$REPO/src.txt"
  printf 'draft\n' > "$REPO/notes.txt"
  record feat/x
  handoff -- src.txt
  assert_done
  record feat/x
  handoff -- notes.txt
  assert_done
  [ "$(commit_paths)" = "$(printf '%s\n' docs/ai/work/feat--x.md notes.txt)" ]
  assert_resume_agrees
}

# --- Git ---

@test "handoff_runs_hooks" {
  local before
  start_unit feat/x
  mkdir -p "$BATS_TEST_TMPDIR/hooks"
  printf '#!/bin/sh\nexit 1\n' > "$BATS_TEST_TMPDIR/hooks/pre-commit"
  chmod +x "$BATS_TEST_TMPDIR/hooks/pre-commit"
  git -C "$REPO" config core.hooksPath "$BATS_TEST_TMPDIR/hooks"
  printf 'two\n' >> "$REPO/src.txt"
  record feat/x
  before="$(head_sha)"
  handoff -- src.txt
  [ "$status" -eq 1 ]
  need "commit=failed"
  lack "commit=done"
  [ "$(head_sha)" = "$before" ]
  [ "$(cat "$REPO/src.txt")" = "$(printf '%s\n' one two)" ]
  printf '#!/bin/sh\nexit 0\n' > "$BATS_TEST_TMPDIR/hooks/pre-commit"
  handoff -- src.txt
  assert_done
}

@test "handoff_refuses_when_head_changes" {
  start_unit feat/x
  printf 'two\n' >> "$REPO/src.txt"
  record feat/x
  local before real_git stub="$BATS_TEST_TMPDIR/git-stub"
  before="$(head_sha)"
  real_git="$(command -v git)"
  mkdir -p "$stub"
  cat > "$stub/git" <<'EOF'
#!/bin/sh
case " $* " in
  *' ls-files --unmerged '*) : > "$DCB_HEAD_CHECKPOINT" ;;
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
  DCB_REAL_GIT="$real_git" DCB_HEAD_CHECKPOINT="$stub/checkpoint" PATH="$stub:$PATH" handoff -- src.txt
  assert_refused changed-head "$before"
}

@test "handoff_works_in_a_linked_worktree" {
  local main_repo
  start_unit feat/x
  main_repo="$REPO"
  git -C "$REPO" checkout -q develop
  git -C "$REPO" worktree add -q "$BATS_TEST_TMPDIR/linked" feat/x
  REPO="$BATS_TEST_TMPDIR/linked"
  printf 'two\n' >> "$REPO/src.txt"
  record feat/x
  handoff -- src.txt
  assert_done
  [ "$(commit_paths)" = "$(with_record src.txt)" ]
  [ -z "$(git -C "$main_repo" status --porcelain)" ]
}

@test "handoff_operation_in_progress_exits_4" {
  local before
  start_unit feat/x
  before="$(head_sha)"
  printf '%s\n' "$before" > "$REPO/.git/MERGE_HEAD"
  handoff
  [ "$status" -eq 4 ]
  [ "$(head_sha)" = "$before" ]
}

@test "handoff_usage" {
  local long
  start_unit feat/x
  run "$DCB_SH" "$HANDOFF_DIR/scripts/commit.sh"
  [ "$status" -eq 2 ]
  run "$DCB_SH" "$HANDOFF_DIR/scripts/commit.sh" "$REPO"
  [ "$status" -eq 2 ]
  handoff src.txt
  [ "$status" -eq 2 ]
  handoff --all
  [ "$status" -eq 2 ]
  long="$(printf '%0201d' 0)"
  for MSG in '' ' ' "$long" "one$(printf '\033')[1m" 'one
two' '

two' "one

$(printf '%01001d' 0)"; do
    handoff
    [ "$status" -eq 2 ]
  done
}
