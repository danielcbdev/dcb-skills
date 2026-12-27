#!/usr/bin/env bats
# Unit tests for dcb-learn's study folder (scripts/study.sh).

load ../helpers/common
load ../helpers/resume
load ../helpers/learn

bats_require_minimum_version 1.5.0

study() {
  learn_script study.sh "$REPO" "$@"
}

# refused REASON: the last run was refused for REASON.
refused() {
  [ "$status" -eq 5 ] || return 1
  need "study=refused" || return 1
  need "reason=$1"
}

@test "study_usage" {
  learn_repo
  learn_script study.sh
  [ "$status" -eq 2 ]
  study
  [ "$status" -eq 2 ]
  study start
  [ "$status" -eq 2 ]
  study init now
  [ "$status" -eq 2 ]
  [ ! -e "$REPO/.dcb-learn" ]
}

@test "study_init_creates_ignored_folder" {
  local before s
  resume_repo
  resume_unit feat/x
  git -C "$REPO" checkout -q feat/x
  before="$(git -C "$REPO" ls-files -s)"
  study init
  [ "$status" -eq 0 ]
  need "study=created"
  need "path=$(cd "$REPO" && pwd -P)/.dcb-learn"
  [ "$(cat "$REPO/.dcb-learn/.gitignore")" = '*' ]
  printf 'x\n' > "$REPO/.dcb-learn/summary.md"
  [ -z "$(git -C "$REPO" status --porcelain)" ]
  git -C "$REPO" add -A
  [ "$before" = "$(git -C "$REPO" ls-files -s)" ]
  [ -z "$(git -C "$REPO" ls-files --others --exclude-standard)" ]
  for s in dcb-resume dcb-handoff; do
    run "$DCB_SH" "$DCB_REPO_ROOT/skills/$s/scripts/scan.sh" "$REPO"
    [ "$status" -eq 0 ]
    need "tree=clean"
  done
}

@test "study_init_ignores_a_project_rule_that_shows_it" {
  learn_repo
  printf '!.dcb-learn\n!*.md\n' > "$REPO/.gitignore"
  learn_git add -A
  learn_git commit -q -m "chore: ignore rules"
  study init
  [ "$status" -eq 0 ]
  printf 'x\n' > "$REPO/.dcb-learn/summary.md"
  [ -z "$(git -C "$REPO" status --porcelain)" ]
}

@test "study_init_again_is_ready" {
  local before
  learn_repo
  study init
  printf 'my sentence\n' > "$REPO/.dcb-learn/summary.md"
  before="$(learn_tree)"
  study init
  [ "$status" -eq 0 ]
  need "study=ready"
  [ "$before" = "$(learn_tree)" ]
}

@test "study_init_completes_empty_folder" {
  learn_repo
  mkdir "$REPO/.dcb-learn"
  study init
  [ "$status" -eq 0 ]
  need "study=created"
  [ "$(cat "$REPO/.dcb-learn/.gitignore")" = '*' ]
}

@test "study_refusals_change_nothing" {
  local before action outside="$BATS_TEST_TMPDIR/outside"
  skip_on_windows
  learn_repo

  # check REASON: both actions refuse and change nothing.
  check() {
    before="$(learn_tree)"
    for action in init restart; do
      study "$action"
      refused "$1" || return 1
      [ "$before" = "$(learn_tree)" ] || return 1
    done
  }

  mkdir "$outside"
  printf '*\n' > "$outside/.gitignore"
  printf 'x\n' > "$outside/summary.md"
  ln -s "$outside" "$REPO/.dcb-learn"
  check symlink
  [ -f "$outside/summary.md" ]
  rm "$REPO/.dcb-learn"

  ln -s "$BATS_TEST_TMPDIR/nowhere" "$REPO/.dcb-learn"
  check symlink
  [ ! -e "$BATS_TEST_TMPDIR/nowhere" ]
  rm "$REPO/.dcb-learn"

  printf 'x\n' > "$REPO/.dcb-learn"
  check not-a-folder
  rm "$REPO/.dcb-learn"

  mkdir "$REPO/.dcb-learn"
  printf 'mine\n' > "$REPO/.dcb-learn/summary.md"
  check foreign

  printf '*\n' > "$REPO/.dcb-learn/.gitignore"
  learn_git add -f .dcb-learn/summary.md
  check tracked
  learn_git rm -q --cached .dcb-learn/summary.md

  rm "$REPO/.dcb-learn/summary.md"
  ln -s "$REPO/README.md" "$REPO/.dcb-learn/summary.md"
  check symlink
  rm "$REPO/.dcb-learn/summary.md"

  dd if=/dev/zero of="$REPO/.dcb-learn/summary.md" bs=1024 count=65 2> /dev/null
  check oversized
}

@test "study_restart_keeps_previous_summary" {
  learn_repo
  study init
  printf 'first\n' > "$REPO/.dcb-learn/summary.md"
  printf 'progress\n' > "$REPO/.dcb-learn/progress.md"
  printf 'map\n' > "$REPO/.dcb-learn/map.txt"
  printf 'pdf\n' > "$REPO/.dcb-learn/map.pdf"
  study restart
  [ "$status" -eq 0 ]
  need "study=restarted"
  need "previous=yes"
  [ "$(cat "$REPO/.dcb-learn/summary-previous.md")" = first ]
  [ ! -e "$REPO/.dcb-learn/summary.md" ]
  [ ! -e "$REPO/.dcb-learn/progress.md" ]
  [ -f "$REPO/.dcb-learn/map.txt" ]
  [ -f "$REPO/.dcb-learn/map.pdf" ]

  # Without a new summary, the previous one stays.
  study restart
  [ "$status" -eq 0 ]
  need "previous=no"
  [ "$(cat "$REPO/.dcb-learn/summary-previous.md")" = first ]

  # One generation.
  printf 'second\n' > "$REPO/.dcb-learn/summary.md"
  study restart
  [ "$(cat "$REPO/.dcb-learn/summary-previous.md")" = second ]
}

@test "study_restart_without_study" {
  local before
  learn_repo
  before="$(learn_tree)"
  study restart
  refused absent
  [ "$before" = "$(learn_tree)" ]
}

@test "study_in_linked_worktree" {
  local wt="$BATS_TEST_TMPDIR/linked tree"
  learn_repo
  git -C "$REPO" worktree add -q -b other "$wt"
  learn_script study.sh "$wt" init
  [ "$status" -eq 0 ]
  [ -f "$wt/.dcb-learn/.gitignore" ]
  [ ! -e "$REPO/.dcb-learn" ]
  [ -z "$(git -C "$wt" status --porcelain)" ]
}
