#!/usr/bin/env bats
# Unit tests for dcb-resume's read-only scan (scripts/scan.sh, scripts/lib/resume.sh).

load ../helpers/common
load ../helpers/resume

bats_require_minimum_version 1.5.0

# scan [ROOT]: run scan.sh on ROOT (default $REPO), stdout and stderr kept apart.
scan() {
  run --separate-stderr "$DCB_SH" "$RESUME_DIR/scripts/scan.sh" "${1:-$REPO}"
}

# unit_index BRANCH: print i for the output line unit.<i>.branch=BRANCH.
unit_index() {
  printf '%s\n' "$output" | awk -v b="$1" '
    match($0, /^unit\.[0-9]+\.branch=/) {
      if (substr($0, RLENGTH + 1) == b) {
        print substr($0, 6, RLENGTH - 13)
        exit
      }
    }'
}

# needu BRANCH KEY VALUE: require the line unit.<i>.KEY=VALUE for the unit named BRANCH.
needu() {
  local i
  i="$(unit_index "$1")"
  [ -n "$i" ] || {
    echo "no unit for branch: $1" >&2
    echo "$output" >&2
    return 1
  }
  need "unit.$i.$2=$3"
}

# uval BRANCH KEY: print the value of unit.<i>.KEY for the unit named BRANCH.
uval() {
  local i
  i="$(unit_index "$1")"
  [ -n "$i" ] || return 1
  printf '%s\n' "$output" | awk -v k="unit.$i.$2=" 'index($0, k) == 1 { print substr($0, length(k) + 1); exit }'
}

# commit_file PATH TEXT: write TEXT to PATH in $REPO and commit it on the current branch.
commit_file() {
  mkdir -p "$REPO/$(dirname "$1")"
  printf '%s\n' "$2" > "$REPO/$1"
  resume_git add -A
  resume_git commit -q -m "test: $1"
}

@test "scan_usage_exits_2" {
  run --separate-stderr "$DCB_SH" "$RESUME_DIR/scripts/scan.sh"
  [ "$status" -eq 2 ]
  [ -z "$output" ]
}

@test "scan_not_set_up_exits_3" {
  make_repo empty
  scan
  [ "$status" -eq 3 ]
  [ -z "$output" ]
}

@test "scan_symlinked_docs_ai_exits_3" {
  make_repo empty
  make_symlink_escape "$REPO"
  mkdir -p "$SYMLINK_OUTSIDE/work"
  cp "$DCB_TESTS_DIR/fixtures/policy/valid.conf" "$SYMLINK_OUTSIDE/policy.conf"
  : > "$SYMLINK_OUTSIDE/STATUS.md"
  scan
  [ "$status" -eq 3 ]
  [ -z "$output" ]
}

@test "scan_symlinked_status_exits_3" {
  local outside="$BATS_TEST_TMPDIR/outside-status.md"
  resume_repo
  : > "$outside"
  rm -f "$REPO/docs/ai/STATUS.md"
  if ! ln -s "$outside" "$REPO/docs/ai/STATUS.md" 2> /dev/null || [ ! -L "$REPO/docs/ai/STATUS.md" ]; then
    skip "symlinks are not available on this system"
  fi
  scan
  [ "$status" -eq 3 ]
  [ -z "$output" ]
}

@test "scan_root_not_top_level_exits_1" {
  resume_repo
  scan "$REPO/docs"
  [ "$status" -eq 1 ]
  [ -z "$output" ]
}

@test "scan_operation_in_progress_exits_4" {
  resume_repo
  git -C "$REPO" checkout -q -b side
  commit_file conflict.txt side
  git -C "$REPO" checkout -q develop
  commit_file conflict.txt develop
  run resume_git merge -q --no-ff -m "merge: side" side
  [ "$status" -ne 0 ]
  [ -f "$REPO/.git/MERGE_HEAD" ]
  scan
  [ "$status" -eq 4 ]
  [ -z "$output" ]
}

@test "scan_invalid_policy_exits_1" {
  resume_repo
  grep -v '^integration_branch' "$REPO/docs/ai/policy.conf" > "$BATS_TEST_TMPDIR/policy"
  cat "$BATS_TEST_TMPDIR/policy" > "$REPO/docs/ai/policy.conf"
  scan
  [ "$status" -eq 1 ]
  [ -z "$output" ]
}

@test "scan_header_keys_in_order" {
  local root
  resume_repo pt-BR
  scan
  [ "$status" -eq 0 ]
  root="$(cd "$REPO" && pwd -P)"
  printf '%s\n' "root=$root" branch=develop role=integration integration=develop language=pt-BR \
    tree=clean record_dirty=no unrecorded=0 units=0 > "$BATS_TEST_TMPDIR/want"
  printf '%s\n' "$output" > "$BATS_TEST_TMPDIR/got"
  cmp "$BATS_TEST_TMPDIR/want" "$BATS_TEST_TMPDIR/got"
}

@test "scan_roles" {
  resume_repo
  scan
  [ "$status" -eq 0 ]
  need "role=integration"
  git -C "$REPO" branch -f main develop
  git -C "$REPO" checkout -q main
  scan
  [ "$status" -eq 0 ]
  need "branch=main"
  need "role=protected"
  git -C "$REPO" checkout -q -b feat/x develop
  scan
  [ "$status" -eq 0 ]
  need "branch=feat/x"
  need "role=unit"
  git -C "$REPO" checkout -q -b spike develop
  scan
  [ "$status" -eq 0 ]
  need "branch=spike"
  need "role=other"
  git -C "$REPO" checkout -q -b release/1.2 develop
  scan
  [ "$status" -eq 0 ]
  need "role=other"
  git -C "$REPO" checkout -q --detach develop
  scan
  [ "$status" -eq 0 ]
  need "branch="
  need "role=detached"
}

@test "scan_unit_fields_in_order" {
  resume_repo
  resume_unit feat/a
  scan
  [ "$status" -eq 0 ]
  need "units=1"
  printf '%s\n' "$output" | sed -n '10,$p' | sed 's/=.*//' > "$BATS_TEST_TMPDIR/keys"
  printf '%s\n' unit.1.branch unit.1.ref unit.1.file unit.1.file_state unit.1.next \
    unit.1.merged unit.1.state unit.1.checkpoint unit.1.behind unit.1.last_date \
    unit.1.in_panel unit.1.panel_state unit.1.current > "$BATS_TEST_TMPDIR/want"
  cmp "$BATS_TEST_TMPDIR/keys" "$BATS_TEST_TMPDIR/want"
  needu feat/a ref local
  needu feat/a file yes
  needu feat/a file_state in-progress
  needu feat/a next "next for feat/a"
  needu feat/a merged no
  needu feat/a state in-progress
  needu feat/a in_panel no
  needu feat/a panel_state ""
  needu feat/a current no
  needu feat/a behind 0
  needu feat/a checkpoint "$(git -C "$REPO" rev-parse feat/a)"
  needu feat/a last_date "$(git -C "$REPO" log -1 --format=%cd --date=short feat/a)"
}

@test "scan_merged_branch_done" {
  resume_repo
  resume_unit feat/m
  resume_merge feat/m
  scan
  [ "$status" -eq 0 ]
  needu feat/m ref local
  needu feat/m merged yes
  needu feat/m state done
}

@test "scan_deleted_after_merge_done" {
  resume_repo
  resume_unit feat/m
  resume_merge feat/m
  git -C "$REPO" branch -q -d feat/m
  resume_status_row feat/m in-progress
  scan
  [ "$status" -eq 0 ]
  needu feat/m ref none
  needu feat/m merged yes
  needu feat/m state done
  needu feat/m in_panel yes
  needu feat/m panel_state in-progress
  needu feat/m last_date "$(git -C "$REPO" log -1 --format=%cd --date=short develop -- docs/ai/work/feat--m.md)"
}

@test "scan_squash_deleted_done" {
  resume_repo
  resume_unit feat/s
  git -C "$REPO" checkout -q develop
  resume_git merge -q --squash feat/s
  resume_git commit -q -m "feat: squashed"
  git -C "$REPO" branch -q -D feat/s
  resume_status_row feat/s in-progress
  scan
  [ "$status" -eq 0 ]
  needu feat/s ref none
  needu feat/s merged yes
  needu feat/s state done
}

@test "scan_squash_kept_not_merged" {
  resume_repo
  resume_unit feat/s
  git -C "$REPO" checkout -q develop
  resume_git merge -q --squash feat/s
  resume_git commit -q -m "feat: squashed"
  scan
  [ "$status" -eq 0 ]
  needu feat/s ref local
  needu feat/s merged no
}

@test "scan_fresh_branch_not_merged" {
  resume_repo
  git -C "$REPO" checkout -q -b feat/fresh
  scan
  [ "$status" -eq 0 ]
  need "units=1"
  needu feat/fresh current yes
  needu feat/fresh file no
  needu feat/fresh file_state ""
  needu feat/fresh next ""
  needu feat/fresh merged no
  needu feat/fresh state in-progress
  needu feat/fresh checkpoint ""
  needu feat/fresh behind 0
}

@test "scan_reused_name_not_merged" {
  resume_repo
  resume_unit fix/a
  resume_merge fix/a
  git -C "$REPO" branch -q -d fix/a
  git -C "$REPO" checkout -q -b fix/a
  commit_file docs/ai/work/fix--a.md "$(printf -- '- State: paused\n## Next step (exact)\nsecond round')"
  git -C "$REPO" checkout -q develop
  scan
  [ "$status" -eq 0 ]
  needu fix/a ref local
  needu fix/a merged no
  needu fix/a state paused
  needu fix/a next "second round"
}

@test "scan_remote_only_kept" {
  resume_repo
  resume_unit feat/r paused
  git -C "$REPO" update-ref refs/remotes/origin/feat/r refs/heads/feat/r
  git -C "$REPO" branch -q -D feat/r
  resume_status_row feat/r in-progress
  scan
  [ "$status" -eq 0 ]
  needu feat/r ref remote
  needu feat/r file yes
  needu feat/r file_state paused
  needu feat/r next "next for feat/r"
  needu feat/r merged no
  needu feat/r state paused
  needu feat/r panel_state in-progress
}

@test "scan_gone_unmerged_abandoned" {
  resume_repo
  resume_status_row feat/gone in-progress
  scan
  [ "$status" -eq 0 ]
  needu feat/gone ref none
  needu feat/gone file no
  needu feat/gone merged no
  needu feat/gone state abandoned
  needu feat/gone in_panel yes
  needu feat/gone panel_state in-progress
  needu feat/gone last_date ""
}

@test "scan_merged_via_remote_integration" {
  resume_repo
  resume_unit feat/m
  resume_merge feat/m
  git -C "$REPO" update-ref refs/remotes/origin/develop refs/heads/develop
  git -C "$REPO" checkout -q -b feat/x
  git -C "$REPO" branch -q -D develop
  scan
  [ "$status" -eq 0 ]
  need "role=unit"
  needu feat/m merged yes
  needu feat/m state done
}

@test "scan_no_integration_ref_not_merged" {
  resume_repo
  resume_unit feat/m
  resume_merge feat/m
  git -C "$REPO" checkout -q -b feat/x
  git -C "$REPO" branch -q -D develop
  scan
  [ "$status" -eq 0 ]
  needu feat/m merged no
}

@test "scan_behind_counts_commits" {
  resume_repo
  resume_unit feat/b
  git -C "$REPO" checkout -q feat/b
  commit_file src/one.txt one
  commit_file src/two.txt two
  scan
  [ "$status" -eq 0 ]
  needu feat/b behind 2
  needu feat/b checkpoint "$(git -C "$REPO" log -1 --format=%H -- docs/ai/work/feat--b.md)"
  needu feat/b current yes
}

@test "scan_behind_without_checkpoint_counts_unintegrated" {
  resume_repo
  git -C "$REPO" checkout -q -b feat/nofile
  commit_file src/one.txt one
  commit_file src/two.txt two
  commit_file src/three.txt three
  scan
  [ "$status" -eq 0 ]
  needu feat/nofile file no
  needu feat/nofile checkpoint ""
  needu feat/nofile behind 3
}

@test "scan_file_state_unknown_is_in_progress" {
  resume_repo
  resume_unit feat/d done
  scan
  [ "$status" -eq 0 ]
  needu feat/d file_state done
  needu feat/d merged no
  needu feat/d state in-progress
}

@test "scan_awaiting_approval_kept" {
  resume_repo
  resume_unit feat/w awaiting-approval
  scan
  [ "$status" -eq 0 ]
  needu feat/w state awaiting-approval
}

@test "scan_next_step_first_line_capped" {
  local long esc next
  resume_repo
  resume_unit feat/n
  git -C "$REPO" checkout -q feat/n
  esc="$(printf '\033')"
  long="$(printf '%0500d' 0 | tr 0 a)"
  long="${esc}[31m${long}"
  printf -- '- State: in-progress\n\n## Next step (exact)\n\n%s\nsecond line\n## Open questions\n' "$long" \
    > "$REPO/docs/ai/work/feat--n.md"
  resume_git commit -q -a -m "docs: long next step"
  scan
  [ "$status" -eq 0 ]
  next="$(uval feat/n next)"
  [ "$(printf '%s' "$next" | wc -c | tr -d ' ')" -eq 200 ]
  [ "$(printf '%s' "$next" | LC_ALL=C tr -d '\000-\037\177' | wc -c | tr -d ' ')" -eq 200 ]
  case "$next" in "[31maaaa"*) ;; *) return 1 ;; esac
}

@test "scan_next_step_cut_on_character_boundary" {
  local line next
  resume_repo
  resume_unit feat/u
  git -C "$REPO" checkout -q feat/u
  # 199 ASCII bytes, then a 2-byte character that would straddle the 200-byte cap.
  line="$(printf '%0199d' 0 | tr 0 a)ção"
  printf -- '- State: in-progress\n## Next step (exact)\n%s\n' "$line" > "$REPO/docs/ai/work/feat--u.md"
  scan
  [ "$status" -eq 0 ]
  next="$(uval feat/u next)"
  [ "$(printf '%s' "$next" | wc -c | tr -d ' ')" -eq 199 ]
}

@test "scan_empty_next_step_section" {
  resume_repo
  resume_unit feat/e
  git -C "$REPO" checkout -q feat/e
  printf -- '- State: paused\n## Next step (exact)\n\n## Open questions\nnot a step\n' > "$REPO/docs/ai/work/feat--e.md"
  scan
  [ "$status" -eq 0 ]
  needu feat/e next ""
  needu feat/e file_state paused
}

@test "scan_counts_unrecorded_branches" {
  local n=1
  resume_repo
  while [ "$n" -le 30 ]; do
    git -C "$REPO" branch "feat/old-$n" develop
    n=$((n + 1))
  done
  git -C "$REPO" branch spike-old develop
  scan
  [ "$status" -eq 0 ]
  need "unrecorded=30"
  need "units=0"
  lack_re 'feat/old'
}

@test "scan_unrecorded_excludes_current" {
  resume_repo
  git -C "$REPO" branch feat/old develop
  git -C "$REPO" checkout -q -b feat/now
  scan
  [ "$status" -eq 0 ]
  need "unrecorded=1"
  need "units=1"
  needu feat/now current yes
}

@test "scan_unrecorded_excludes_panel_rows" {
  resume_repo
  resume_git branch feat/old develop
  resume_status_row feat/old in-progress
  scan
  [ "$status" -eq 0 ]
  need "unrecorded=0"
  needu feat/old in_panel yes
  needu feat/old file no
}

@test "scan_treats_option_like_panel_names_as_data" {
  resume_repo
  resume_status_row --output=ignored in-progress
  scan
  [ "$status" -eq 0 ]
  needu --output=ignored state abandoned
  [ ! -e "$REPO/ignored" ]
}

@test "scan_dirty_tree_lists_names" {
  resume_repo
  printf 'new\n' > "$REPO/staged.txt"
  git -C "$REPO" add staged.txt
  printf 'more\n' >> "$REPO/docs/ai/work/_template.md"
  printf 'u\n' > "$REPO/untracked.txt"
  scan
  [ "$status" -eq 0 ]
  printf '%s\n' tree=dirty staged=staged.txt changed=docs/ai/work/_template.md \
    untracked=untracked.txt record_dirty=no > "$BATS_TEST_TMPDIR/want"
  printf '%s\n' "$output" | sed -n '6,10p' > "$BATS_TEST_TMPDIR/got"
  cmp "$BATS_TEST_TMPDIR/want" "$BATS_TEST_TMPDIR/got"
  printf 'edit\n' >> "$REPO/docs/ai/STATUS.md"
  scan
  [ "$status" -eq 0 ]
  need "changed=docs/ai/STATUS.md"
  need "record_dirty=yes"
}

@test "scan_record_dirty_current_state_file" {
  resume_repo
  resume_unit feat/c
  git -C "$REPO" checkout -q feat/c
  printf 'x\n' >> "$REPO/docs/ai/work/feat--c.md"
  git -C "$REPO" add docs/ai/work/feat--c.md
  scan
  [ "$status" -eq 0 ]
  need "staged=docs/ai/work/feat--c.md"
  need "record_dirty=yes"
}

@test "scan_current_reads_working_tree_record" {
  resume_repo
  resume_unit feat/c
  git -C "$REPO" checkout -q feat/c
  sed 's/^next for feat\/c$/edited next step/' "$REPO/docs/ai/work/feat--c.md" > "$BATS_TEST_TMPDIR/f"
  cat "$BATS_TEST_TMPDIR/f" > "$REPO/docs/ai/work/feat--c.md"
  scan
  [ "$status" -eq 0 ]
  needu feat/c next "edited next step"
  needu feat/c file yes
}

@test "scan_current_symlinked_record_exits_3" {
  local outside="$BATS_TEST_TMPDIR/outside-record.md"
  resume_repo
  resume_unit feat/c
  git -C "$REPO" checkout -q feat/c
  printf -- '- State: paused\n## Next step (exact)\noutside text\n' > "$outside"
  rm -f "$REPO/docs/ai/work/feat--c.md"
  if ! ln -s "$outside" "$REPO/docs/ai/work/feat--c.md" 2> /dev/null || [ ! -L "$REPO/docs/ai/work/feat--c.md" ]; then
    skip "symlinks are not available on this system"
  fi
  scan
  [ "$status" -eq 3 ]
  lack_re 'outside text'
  [[ "$stderr" == *'state file is a symlink'* ]]
}

@test "scan_refuses_a_panel_marked_secret" {
  resume_repo
  printf '%s\n' 'secret_path = **/STATUS.md' >> "$REPO/docs/ai/policy.conf"
  scan
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  [[ "$stderr" == *'record path blocked by policy'* ]]
}

@test "scan_refuses_a_committed_state_file_marked_secret" {
  resume_repo
  resume_unit feat/c
  printf '%s\n' 'secret_path = docs/ai/work/feat--c.md' >> "$REPO/docs/ai/policy.conf"
  scan
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  [[ "$stderr" == *'record path blocked by policy'* ]]
}

@test "scan_refuses_a_panel_larger_than_64_kib" {
  resume_repo
  dd if=/dev/zero bs=1024 count=64 >> "$REPO/docs/ai/STATUS.md" 2>/dev/null
  scan
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  [[ "$stderr" == *'STATUS.md is larger than 64 KiB'* ]]
}

@test "scan_refuses_an_indirect_current_unit_ref" {
  resume_repo
  resume_unit feat/direct
  resume_git symbolic-ref refs/heads/feat/alias refs/heads/feat/direct
  resume_git symbolic-ref HEAD refs/heads/feat/alias
  scan
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  [[ "$stderr" == *'branch must point directly to a commit'* ]]
}

@test "scan_refuses_an_unreadable_current_state_file" {
  resume_repo
  resume_unit feat/c awaiting-approval
  resume_git checkout -q feat/c
  local state="$REPO/docs/ai/work/feat--c.md"
  chmod 000 "$state"
  if [ -r "$state" ]; then
    chmod 644 "$state"
    skip "the filesystem or user does not enforce read permissions"
  fi
  scan
  chmod 644 "$state"
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  [[ "$stderr" == *'cannot read the state file'* ]]
}

@test "scan_reads_empty_committed_state_file_without_an_error" {
  resume_repo
  resume_unit feat/c
  resume_git checkout -q feat/c
  : > "$REPO/docs/ai/work/feat--c.md"
  resume_git add -- docs/ai/work/feat--c.md
  resume_git commit -q -m 'test: empty record'
  resume_git checkout -q develop
  scan
  [ "$status" -eq 0 ]
  [ -z "$stderr" ]
  needu feat/c file yes
  needu feat/c state in-progress
}

@test "scan_excludes_panel_only_reconciliation_from_checkpoint_work" {
  resume_repo
  resume_unit feat/c
  resume_git checkout -q feat/c
  commit_file src.txt "work after the checkpoint"
  printf '\nPanel correction.\n' >> "$REPO/docs/ai/STATUS.md"
  resume_git add -- docs/ai/STATUS.md
  resume_git commit -q -m 'docs(ai): reconcile record'
  scan
  [ "$status" -eq 0 ]
  needu feat/c behind 1
}

@test "scan_other_branch_reads_committed_record" {
  resume_repo
  resume_unit feat/o
  git -C "$REPO" checkout -q feat/o
  git -C "$REPO" checkout -q -b feat/p
  sed 's/^next for feat\/o$/uncommitted/' "$REPO/docs/ai/work/feat--o.md" > "$BATS_TEST_TMPDIR/f"
  cat "$BATS_TEST_TMPDIR/f" > "$REPO/docs/ai/work/feat--o.md"
  scan
  [ "$status" -eq 0 ]
  needu feat/o next "next for feat/o"
}

@test "scan_panel_order" {
  resume_repo
  GIT_COMMITTER_DATE="2026-01-01T12:00:00Z" GIT_AUTHOR_DATE="2026-01-01T12:00:00Z" resume_unit feat/old
  GIT_COMMITTER_DATE="2026-03-01T12:00:00Z" GIT_AUTHOR_DATE="2026-03-01T12:00:00Z" resume_unit feat/new
  GIT_COMMITTER_DATE="2026-05-01T12:00:00Z" GIT_AUTHOR_DATE="2026-05-01T12:00:00Z" resume_unit feat/done
  resume_merge feat/done
  GIT_COMMITTER_DATE="2026-03-01T12:00:00Z" GIT_AUTHOR_DATE="2026-03-01T12:00:00Z" resume_unit feat/also-new
  scan
  [ "$status" -eq 0 ]
  need "units=4"
  need "unit.1.branch=feat/also-new"
  need "unit.2.branch=feat/new"
  need "unit.3.branch=feat/old"
  need "unit.4.branch=feat/done"
  need "unit.1.last_date=2026-03-01"
  need "unit.3.last_date=2026-01-01"
}

@test "scan_panel_rows_by_structure" {
  resume_repo pt-BR
  {
    printf '| `feat/tick` | paused | 2026-01-01 | x | f |\n'
    printf '| feat/pipe\\|y | in-progress | 2026-01-01 | x | f |\n'
    printf '\nprose after the table\n| feat/later | in-progress | 2026-01-01 | x | f |\n'
  } >> "$REPO/docs/ai/STATUS.md"
  scan
  [ "$status" -eq 0 ]
  need "units=2"
  needu feat/tick panel_state paused
  needu feat/tick in_panel yes
  needu 'feat/pipe|y' panel_state in-progress
  lack_re 'feat/later'
  lack_re 'branch=Branch'
}

@test "scan_slug_matches_dcb_slug" {
  local b='feat/ação/x' slug
  resume_repo
  slug="$(resume_slug "$b")"
  [ "$slug" = "feat--a----o--x" ]
  resume_unit "$b" paused
  scan
  [ "$status" -eq 0 ]
  needu "$b" file yes
  needu "$b" file_state paused
  needu "$b" next "next for $b"
}

@test "scan_in_linked_worktree" {
  local wt="$BATS_TEST_TMPDIR/linked tree"
  resume_repo
  resume_unit feat/w
  git -C "$REPO" worktree add -q "$wt" feat/w
  scan "$wt"
  [ "$status" -eq 0 ]
  need "root=$(cd "$wt" && pwd -P)"
  need "branch=feat/w"
  need "role=unit"
  needu feat/w current yes
}

@test "scan_never_writes" {
  local before after
  resume_repo
  resume_unit feat/a
  resume_unit feat/b
  resume_merge feat/b
  git -C "$REPO" checkout -q feat/a
  printf 'u\n' > "$REPO/untracked.txt"
  printf 'x\n' >> "$REPO/docs/ai/STATUS.md"
  # Make the index stat data stale so an opportunistic refresh would rewrite it.
  touch "$REPO/docs/ai/policy.conf"
  before="$(GIT_OPTIONAL_LOCKS=0 git -C "$REPO" status --porcelain)"
  sleep 1
  touch "$BATS_TEST_TMPDIR/stamp"
  sleep 1
  scan
  [ "$status" -eq 0 ]
  [ -z "$(find "$REPO/.git" -newer "$BATS_TEST_TMPDIR/stamp")" ]
  after="$(GIT_OPTIONAL_LOCKS=0 git -C "$REPO" status --porcelain)"
  [ "$before" = "$after" ]
}

@test "scan_record_dirty_untracked_state_file" {
  resume_repo
  git -C "$REPO" checkout -q -b feat/new
  printf 'u\n' > "$REPO/elsewhere.txt"
  scan
  [ "$status" -eq 0 ]
  need "untracked=elsewhere.txt"
  need "record_dirty=no"
  printf -- '- State: in-progress\n## Next step (exact)\nfirst step\n' > "$REPO/docs/ai/work/feat--new.md"
  scan
  [ "$status" -eq 0 ]
  need "untracked=docs/ai/work/feat--new.md"
  need "record_dirty=yes"
  needu feat/new next "first step"
  # The work directory holds no tracked file: git status shows the directory only.
  resume_git rm -q --cached docs/ai/work/_template.md
  resume_git commit -q -m "test: untrack the template"
  rm -f "$REPO/docs/ai/work/_template.md"
  scan
  [ "$status" -eq 0 ]
  need "untracked=docs/ai/work/"
  need "record_dirty=yes"
}

@test "scan_record_dirty_untracked_status" {
  resume_repo
  git -C "$REPO" checkout -q -b feat/s
  resume_git rm -q --cached docs/ai/STATUS.md
  resume_git commit -q -m "test: STATUS.md not committed on this branch"
  [ -f "$REPO/docs/ai/STATUS.md" ]
  scan
  [ "$status" -eq 0 ]
  need "untracked=docs/ai/STATUS.md"
  need "record_dirty=yes"
}

@test "scan_ref_path_collision_in_worktree" {
  resume_repo
  resume_unit feat/c
  mkdir -p "$REPO/refs/heads/feat"
  printf 'x\n' > "$REPO/refs/heads/feat/c"
  scan
  [ "$status" -eq 0 ]
  needu feat/c last_date "$(git -C "$REPO" log -1 --format=%cd --date=short refs/heads/feat/c --)"
  needu feat/c behind 0
}
