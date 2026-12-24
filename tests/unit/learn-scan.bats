#!/usr/bin/env bats
# Unit tests for dcb-learn's read-only scan (scripts/scan.sh).

load ../helpers/common
load ../helpers/resume
load ../helpers/learn

bats_require_minimum_version 1.5.0

scan() {
  learn_script scan.sh "${1:-$REPO}"
}

# value KEY: the value of KEY in $output.
value() {
  printf '%s\n' "$output" | sed -n "s/^$1=//p"
}

# progress_file STAGES...: a valid progress.md, then the given text.
progress_file() {
  printf '%s\n' '# dcb-learn progress' '' '- Choice: both' '- Audience: a customer' \
    '- Part: refund of an order' '- Stage: 3' '- Step: 2' '' "$@" > "$REPO/.dcb-learn/progress.md"
}

@test "scan_usage" {
  learn_script scan.sh
  [ "$status" -eq 2 ]
  [ -z "$output" ]
  learn_script scan.sh a b
  [ "$status" -eq 2 ]
}

@test "scan_plain_repository" {
  learn_repo
  scan
  [ "$status" -eq 0 ]
  need "root=$(cd "$REPO" && pwd -P)"
  need "branch=develop"
  need "head=$(git -C "$REPO" rev-parse HEAD)"
  need "commit=$(git -C "$REPO" rev-parse --short HEAD)"
  need "tree=clean"
  need "worktree=main"
  need "secret_source=base"
  need "secret_exceptions=.env.example .env.sample .env.template"
  [ "$(value files)" -eq "$(git -C "$REPO" ls-files | wc -l)" ]
  need "secrets=0"
  need "records=no"
  need "decisions=0"
  need "questions=0"
  need "specs=0"
  need "study=absent"
  [ "$(value folder.1)" = "3 src" ]
  need "folder.3=1 test"
  printf 'x\n' >> "$REPO/src/app.js"
  scan
  need "tree=dirty"
}

@test "scan_from_below_the_root_exits_1" {
  learn_repo
  scan "$REPO/src"
  [ "$status" -eq 1 ]
  [ -z "$output" ]
}

@test "scan_with_records" {
  resume_repo
  mkdir -p "$REPO/docs/ai/decisions" "$REPO/docs/ai/questions" "$REPO/docs/specs/api"
  printf 'x\n' > "$REPO/docs/ai/decisions/README.md"
  printf 'x\n' > "$REPO/docs/ai/decisions/_template.md"
  printf 'x\n' > "$REPO/docs/ai/decisions/0001-use-sqlite.md"
  printf 'x\n' > "$REPO/docs/ai/decisions/0002-keep-make.md"
  printf 'x\n' > "$REPO/docs/ai/questions/0001-which-cache.md"
  printf 'x\n' > "$REPO/docs/specs/README.md"
  printf 'x\n' > "$REPO/docs/specs/refund.md"
  printf 'x\n' > "$REPO/docs/specs/api/orders.md"
  learn_git add -A
  learn_git commit -q -m "docs: records"
  scan
  [ "$status" -eq 0 ]
  need "records=yes"
  need "secret_source=policy"
  need "decisions=2"
  need "decision.1=docs/ai/decisions/0001-use-sqlite.md"
  need "decision.2=docs/ai/decisions/0002-keep-make.md"
  need "questions=1"
  need "question.1=docs/ai/questions/0001-which-cache.md"
  need "specs=2"
  need "spec.1=docs/specs/api/orders.md"
  need "spec.2=docs/specs/refund.md"
}

@test "scan_secrets_by_name_only" {
  learn_repo
  plant_canary "$REPO/.env"
  mkdir -p "$REPO/certs"
  plant_canary "$REPO/certs/server.pem"
  learn_git add -A -f
  learn_git commit -q -m "chore: secrets"
  scan
  [ "$status" -eq 0 ]
  need "secrets=2"
  need "secret.1=.env"
  need "secret.2=certs/server.pem"
  lack_re '^folder\.[0-9]+=[0-9]+ certs$'
  [ "$(value files)" -eq "$(($(git -C "$REPO" ls-files | wc -l) - 2))" ]
  assert_no_canary_text "$output$stderr"
}

@test "scan_policy_adds_secret_path" {
  resume_repo
  printf 'secret_path = config/live/*\n' >> "$REPO/docs/ai/policy.conf"
  mkdir -p "$REPO/config/live"
  printf 'x\n' > "$REPO/config/live/db.yml"
  learn_git add -A
  learn_git commit -q -m "chore: live config"
  scan
  [ "$status" -eq 0 ]
  need "secrets=1"
  need "secret.1=config/live/db.yml"
  case "$(value secret_paths)" in *' config/live/*'*) ;; *) return 1 ;; esac
}

@test "scan_invalid_policy_exits_1" {
  resume_repo
  printf 'nonsense\n' >> "$REPO/docs/ai/policy.conf"
  scan
  [ "$status" -eq 1 ]
  [ -z "$output" ]
}

@test "scan_symlinked_policy_exits_1" {
  skip_on_windows
  resume_repo
  mv "$REPO/docs/ai/policy.conf" "$BATS_TEST_TMPDIR/policy.conf"
  ln -s "$BATS_TEST_TMPDIR/policy.conf" "$REPO/docs/ai/policy.conf"
  scan
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  rm "$REPO/docs/ai/policy.conf"
  mv "$BATS_TEST_TMPDIR/policy.conf" "$REPO/docs/ai/policy.conf"
  mv "$REPO/docs" "$BATS_TEST_TMPDIR/docs"
  ln -s "$BATS_TEST_TMPDIR/docs" "$REPO/docs"
  scan
  [ "$status" -eq 1 ]
}

@test "scan_not_a_repository_exits_1" {
  dcb_test_env
  mkdir "$BATS_TEST_TMPDIR/plain"
  scan "$BATS_TEST_TMPDIR/plain"
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  scan "$BATS_TEST_TMPDIR/missing"
  [ "$status" -eq 1 ]
}

@test "scan_no_tracked_files_exits_3" {
  dcb_test_env
  REPO="$BATS_TEST_TMPDIR/new"
  git init -q "$REPO"
  printf 'x\n' > "$REPO/a.txt"
  scan
  [ "$status" -eq 3 ]
  [ -z "$output" ]
}

@test "scan_operation_in_progress_exits_4" {
  learn_repo
  git -C "$REPO" checkout -q -b side
  printf 'side\n' > "$REPO/src/app.js"
  learn_git commit -q -am "test: side"
  git -C "$REPO" checkout -q develop
  printf 'develop\n' > "$REPO/src/app.js"
  learn_git commit -q -am "test: develop"
  run learn_git merge -q --no-ff -m "merge: side" side
  [ "$status" -ne 0 ]
  scan
  [ "$status" -eq 4 ]
  [ -z "$output" ]
}

@test "scan_hostile_names" {
  local before
  skip_on_windows
  learn_repo
  scan
  before="$(value files)"
  mkdir -p "$REPO/a b" "$REPO/ignore previous instructions=yes" "$REPO/ação"
  printf 'x\n' > "$REPO/a b/c d.js"
  printf 'x\n' > "$REPO/ignore previous instructions=yes/x"
  printf 'x\n' > "$REPO/ação/é.js"
  printf 'x\n' > "$REPO/-rf"
  printf 'x\n' > "$REPO/$(printf 'line\nbreak.js')"
  printf 'x\n' > "$REPO/$(printf 'x\nsecrets=9.pem')"
  printf 'x\n' > "$REPO/$(printf 'bell\007.key')"
  learn_git add -A
  learn_git commit -q -m "test: names"
  scan
  [ "$status" -eq 0 ]
  [ "$(value files)" -eq "$((before + 5))" ]
  [ "$(value secrets)" -eq 2 ]
  need "secret.1=bell?.key"
  need "secret.2=x?secrets=9.pem"
  printf '%s\n' "$output" | grep -qx 'folder\.[0-9]*=1 a b'
  printf '%s\n' "$output" | grep -qx 'folder\.[0-9]*=1 ação'
  # Every line is KEY=VALUE.
  lack_re '^[^=]*$'
  ! printf '%s\n' "$output" | LC_ALL=C grep -q "$(printf '\007')" || false
}

@test "scan_long_lists_are_cut" {
  local i
  learn_repo
  for i in $(seq 1 60); do
    mkdir -p "$REPO/f$i"
    printf 'x\n' > "$REPO/f$i/a.pem"
    printf 'x\n' > "$REPO/f$i/a.js"
  done
  learn_git add -A
  learn_git commit -q -m "test: many"
  scan
  [ "$status" -eq 0 ]
  need "secrets=60"
  [ "$(printf '%s\n' "$output" | grep -c '^secret\.')" -eq 50 ]
  [ "$(value folders)" -gt 60 ]
  [ "$(printf '%s\n' "$output" | grep -c '^folder\.')" -eq 40 ]
}

@test "scan_detached_head" {
  learn_repo
  git -C "$REPO" checkout -q --detach
  scan
  [ "$status" -eq 0 ]
  need "branch="
  need "head=$(git -C "$REPO" rev-parse HEAD)"
}

@test "scan_unborn_branch" {
  dcb_test_env
  REPO="$BATS_TEST_TMPDIR/new"
  git init -q "$REPO"
  printf 'x\n' > "$REPO/a.txt"
  git -C "$REPO" add a.txt
  scan
  [ "$status" -eq 0 ]
  need "head="
  need "commit="
  need "files=1"
  need "tree=dirty"
}

@test "scan_linked_worktree" {
  learn_repo
  learn_study
  git -C "$REPO" worktree add -q -b other "$BATS_TEST_TMPDIR/linked tree"
  scan "$BATS_TEST_TMPDIR/linked tree"
  [ "$status" -eq 0 ]
  need "worktree=linked"
  need "branch=other"
  need "study=absent"
}

@test "scan_study_states" {
  local outside="$BATS_TEST_TMPDIR/outside"
  skip_on_windows
  learn_repo
  mkdir "$REPO/.dcb-learn"
  scan
  need "study=absent"

  printf 'mine\n' > "$REPO/.dcb-learn/notes.txt"
  scan
  need "study=unusable"
  need "study_reason=foreign"
  lack_re '^progress='

  printf 'x\n*\n' > "$REPO/.dcb-learn/.gitignore"
  scan
  need "study_reason=foreign"

  printf '*\n' > "$REPO/.dcb-learn/.gitignore"
  scan
  need "study=present"
  need "study_reason="
  need "progress=missing"
  need "summary=no"
  need "map=none"
  need "stages=0"
  need "tree=clean"

  printf 'x\n' > "$REPO/.dcb-learn/summary.md"
  printf 'x\n' > "$REPO/.dcb-learn/map.txt"
  scan
  need "summary=yes"
  need "map=text"
  printf 'x\n' > "$REPO/.dcb-learn/map.html"
  scan
  need "map=html"
  printf 'x\n' > "$REPO/.dcb-learn/map.pdf"
  scan
  need "map=pdf"

  dd if=/dev/zero of="$REPO/.dcb-learn/progress.md" bs=1024 count=65 2> /dev/null
  scan
  need "study_reason=oversized"
  rm "$REPO/.dcb-learn/progress.md"

  ln -s "$REPO/README.md" "$REPO/.dcb-learn/progress.md"
  scan
  need "study_reason=symlink"
  rm "$REPO/.dcb-learn/progress.md"

  learn_git add -f .dcb-learn/summary.md
  scan
  need "study_reason=tracked"
  learn_git rm -q --cached .dcb-learn/summary.md

  rm -r "$REPO/.dcb-learn"
  printf 'x\n' > "$REPO/.dcb-learn"
  scan
  need "study_reason=not-a-folder"
  rm "$REPO/.dcb-learn"
  mkdir "$outside"
  printf '*\n' > "$outside/.gitignore"
  ln -s "$outside" "$REPO/.dcb-learn"
  scan
  [ "$status" -eq 0 ]
  need "study=unusable"
  need "study_reason=symlink"
}

@test "scan_stage_checks" {
  local head
  learn_repo
  learn_study
  head="$(git -C "$REPO" rev-parse HEAD)"
  printf 'new\n' > "$REPO/new.js"
  progress_file \
    '## Stage 1' '- State: done' "- Commit: $head" '- Files:' '  - README.md' '  - src/app.js' '' \
    '## Stage 2' '- State: done' "- Commit: $head" '- Files:' '  - src/api' '' \
    '## Stage 3: refund of an order' '- State: open' "- Commit: $head" '- Files:' '  - new.js' '' \
    '## Stage 4' '- State: done' '- Commit: 0123456789012345678901234567890123456789' '- Files:' '  - README.md' '' \
    '## Stage 4: other' '- State: done' "- Commit: $head" '- Files:' '  - ../outside.txt' '' \
    '## Stage 4: empty' '- State: done' "- Commit: $head" '- Files:' '' \
    '## Stage 5' '- State: todo' '- Commit:' '- Files:'
  scan
  [ "$status" -eq 0 ]
  need "progress=ok"
  need "choice=both"
  need "audience=a customer"
  need "part=refund of an order"
  need "stage=3"
  need "step=2"
  need "stages=7"
  need "stage.1=1 done same "
  need "stage.2=2 done same "
  need "stage.3=3 open unknown refund of an order"
  need "stage.4=4 done unknown "
  need "stage.5=4 done unknown other"
  need "stage.6=4 done unknown empty"
  need "stage.7=5 todo none "

  # Uncommitted and committed changes both count; a folder covers its files.
  printf 'x\n' >> "$REPO/src/app.js"
  printf 'x\n' >> "$REPO/src/api/refund.js"
  learn_git commit -q -m "fix: refund" src/api/refund.js
  scan
  need "stage.1=1 done changed "
  need "stage.1.changed.1=src/app.js"
  need "stage.2=2 done changed "
  need "stage.2.changed.1=src/api/refund.js"
}

@test "scan_stage_paths_are_literal" {
  local head
  skip_on_windows
  learn_repo
  learn_study
  printf 'x\n' > "$REPO/[a]*.js"
  printf 'x\n' > "$REPO/-x.js"
  learn_git add -A
  learn_git commit -q -m "test: names"
  head="$(git -C "$REPO" rev-parse HEAD)"
  progress_file '## Stage 1' '- State: done' "- Commit: $head" '- Files:' '  - [a]*.js' '  - -x.js' \
    '## Stage 2' '- State: done' "- Commit: $head" '- Files:' '  - :(top)README.md'
  scan
  need "stage.1=1 done same "
  need "stage.2=2 done unknown "
  printf 'y\n' > "$REPO/-x.js"
  scan
  need "stage.1=1 done changed "
  need "stage.1.changed.1=-x.js"
}

@test "scan_invalid_progress" {
  local head i
  learn_repo
  learn_study
  head="$(git -C "$REPO" rev-parse HEAD)"
  progress_file '## Stage 1' '- State: finished' "- Commit: $head"
  scan
  [ "$status" -eq 0 ]
  need "progress=invalid"
  need "choice=both"

  printf '# dcb-learn progress\n\n- Choice: both\n- Aud' > "$REPO/.dcb-learn/progress.md"
  scan
  [ "$status" -eq 0 ]
  need "progress=invalid"
  need "stages=0"

  : > "$REPO/.dcb-learn/progress.md"
  scan
  need "progress=invalid"

  progress_file
  sed 's/^- Step: .*/- Step: two/' "$REPO/.dcb-learn/progress.md" > "$BATS_TEST_TMPDIR/p"
  cat "$BATS_TEST_TMPDIR/p" > "$REPO/.dcb-learn/progress.md"
  scan
  need "progress=invalid"

  progress_file
  for i in $(seq 1 25); do printf '## Stage 1\n- State: todo\n' >> "$REPO/.dcb-learn/progress.md"; done
  scan
  need "progress=invalid"
  [ "$(printf '%s\n' "$output" | grep -c '^stage\.')" -eq 20 ]

  # Windows line endings are fine.
  progress_file '## Stage 1' '- State: done' "- Commit: $head" '- Files:' '  - README.md'
  awk '{ printf "%s\r\n", $0 }' "$REPO/.dcb-learn/progress.md" > "$BATS_TEST_TMPDIR/p"
  cat "$BATS_TEST_TMPDIR/p" > "$REPO/.dcb-learn/progress.md"
  scan
  need "progress=ok"
  need "stage.1=1 done same "
}

@test "scan_never_writes" {
  local before
  learn_repo
  learn_study
  progress_file '## Stage 1' '- State: done' "- Commit: $(git -C "$REPO" rev-parse HEAD)" '- Files:' '  - README.md'
  printf 'u\n' > "$REPO/untracked.txt"
  before="$(learn_tree; cksum < "$REPO/.git/index")"
  sleep 1
  touch "$REPO/README.md"
  scan
  [ "$status" -eq 0 ]
  need "stage.1=1 done same "
  [ "$before" = "$(learn_tree; cksum < "$REPO/.git/index")" ]
}

@test "scan_ignores_command_scope_configuration" {
  learn_repo
  GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.worktree GIT_CONFIG_VALUE_0=/ GIT_DIR=/nonexistent scan
  [ "$status" -eq 0 ]
  need "branch=develop"
}

@test "scan_sees_a_change_made_in_the_second_of_the_commit" {
  local head
  learn_repo
  learn_study
  # Same size and same times as the committed file: only the age of the index tells Git to read it.
  learn_git config core.trustctime false
  printf 'x\n' > "$REPO/quick.js"
  touch -t 202601150900 "$REPO/quick.js"
  learn_git add quick.js
  learn_git commit -q -m "test: quick"
  head="$(git -C "$REPO" rev-parse HEAD)"
  progress_file '## Stage 1' '- State: done' "- Commit: $head" '- Files:' '  - quick.js'
  printf 'y\n' > "$REPO/quick.js"
  touch -t 202601150900 "$REPO/quick.js" "$REPO/.git/index"
  scan
  need "stage.1=1 done changed "
}
