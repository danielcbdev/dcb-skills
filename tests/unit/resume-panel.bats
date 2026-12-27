#!/usr/bin/env bats
# Unit tests for dcb-resume's panel rewrite (scripts/panel.sh, scripts/lib/resume.sh).

load ../helpers/common
load ../helpers/resume

bats_require_minimum_version 1.5.0

setup() {
  on_day 2026-01-02
}

# on_day DATE: today, for the scripts and for every commit made from here on.
on_day() {
  DCB_TODAY=$1
  GIT_COMMITTER_DATE="$1T12:00:00"
  GIT_AUTHOR_DATE="$1T12:00:00"
  export DCB_TODAY GIT_COMMITTER_DATE GIT_AUTHOR_DATE
}

# panel [ARGS...]: run panel.sh on $REPO with --agent tester and ARGS, stdout and stderr apart.
panel() {
  run --separate-stderr "$DCB_SH" "$RESUME_DIR/scripts/panel.sh" "$REPO" --agent tester "$@"
}

# status_file: path of the panel in $REPO.
status_file() {
  printf '%s\n' "$REPO/docs/ai/STATUS.md"
}

# on_unit BRANCH: create BRANCH with its state file (resume_unit) and check it out.
on_unit() {
  resume_unit "$1"
  git -C "$REPO" checkout -q "$1"
}

# write_status TEXT: replace STATUS.md with TEXT (printf format) and commit it.
write_status() {
  # shellcheck disable=SC2059
  printf "$1" > "$(status_file)"
  resume_git add -A
  resume_git commit -q -m "test: status"
}

# has_file_line LINE: STATUS.md has the exact line LINE.
has_file_line() {
  grep -Fqx -- "$1" "$(status_file)" || {
    echo "missing file line: $1" >&2
    cat "$(status_file)" >&2
    return 1
  }
}

# last_date BRANCH: short commit date of BRANCH's tip.
last_date() {
  git -C "$REPO" log -1 --format=%cd --date=short "$1" --
}

@test "panel_refuses_off_unit" {
  resume_repo
  cp "$(status_file)" "$BATS_TEST_TMPDIR/before"
  panel
  [ "$status" -eq 5 ]
  need "panel=refused"
  need "reason=role"
  cmp "$BATS_TEST_TMPDIR/before" "$(status_file)"
}

@test "panel_refuses_merged_unit" {
  resume_repo
  resume_unit feat/x
  resume_merge feat/x
  git -C "$REPO" checkout -q feat/x
  cp "$(status_file)" "$BATS_TEST_TMPDIR/before"
  panel
  [ "$status" -eq 5 ]
  need "panel=refused"
  need "reason=merged"
  [[ "$stderr" == *merged* ]]
  cmp "$BATS_TEST_TMPDIR/before" "$(status_file)"
}

@test "panel_refuses_dirty_record" {
  resume_repo
  on_unit feat/cur
  printf 'local edit\n' >> "$(status_file)"
  cp "$(status_file)" "$BATS_TEST_TMPDIR/before"
  panel
  [ "$status" -eq 5 ]
  need "panel=refused"
  need "reason=record-dirty"
  cmp "$BATS_TEST_TMPDIR/before" "$(status_file)"
}

@test "panel_allows_dirty_record_with_flag" {
  resume_repo
  on_unit feat/cur
  printf 'local edit\n' >> "$(status_file)"
  panel --allow-dirty-record
  [ "$status" -eq 0 ]
  need "panel=rewritten"
  has_file_line "local edit"
  has_file_line "| feat/cur | in-progress | $(last_date feat/cur) | next for feat/cur | docs/ai/work/feat--cur.md |"
}

@test "panel_refuses_without_table" {
  resume_repo
  on_unit feat/cur
  write_status '# Status\nUpdated: 2026-01-01 · by: someone\n\nNo table here.\n'
  cp "$(status_file)" "$BATS_TEST_TMPDIR/before"
  panel
  [ "$status" -eq 5 ]
  need "panel=refused"
  need "reason=no-table"
  cmp "$BATS_TEST_TMPDIR/before" "$(status_file)"
}

@test "panel_symlinked_status_exits_3" {
  local outside="$BATS_TEST_TMPDIR/outside-status.md"
  resume_repo
  on_unit feat/cur
  cp "$(status_file)" "$outside"
  cp "$outside" "$BATS_TEST_TMPDIR/before"
  rm -f "$(status_file)"
  if ! ln -s "$outside" "$(status_file)" 2> /dev/null || [ ! -L "$(status_file)" ]; then
    skip "symlinks are not available on this system"
  fi
  panel --allow-dirty-record
  [ "$status" -eq 3 ]
  [ -L "$(status_file)" ]
  cmp "$BATS_TEST_TMPDIR/before" "$outside"
}

@test "panel_current_row_has_the_date_of_the_commit_that_carries_it" {
  on_day 2026-01-10
  resume_repo
  on_unit feat/cur
  on_day 2026-01-12
  resume_unit feat/other
  git -C "$REPO" checkout -q feat/cur
  on_day 2026-01-15
  panel
  [ "$status" -eq 0 ]
  need "panel=rewritten"
  # The commit makes the current unit the newest one, so its row comes first already.
  [ "$(grep '^| feat/' "$(status_file)" | sed -n 1p)" = "| feat/cur | in-progress | 2026-01-15 | next for feat/cur | docs/ai/work/feat--cur.md |" ]
  has_file_line "| feat/other | in-progress | 2026-01-12 | next for feat/other | docs/ai/work/feat--other.md |"
  resume_git add -A
  resume_git commit -q -m "docs(ai): reconcile record"
  panel
  [ "$status" -eq 0 ]
  [ "$output" = "panel=unchanged" ]
}

@test "panel_edited_state_file_moves_the_current_date" {
  on_day 2026-01-10
  resume_repo
  on_unit feat/cur
  panel
  need "panel=rewritten"
  resume_git add -A
  resume_git commit -q -m "docs(ai): reconcile record"
  on_day 2026-01-15
  printf '| 2026-01-15 | tester | record reconciled | here |\n' >> "$REPO/docs/ai/work/feat--cur.md"
  panel --allow-dirty-record
  [ "$status" -eq 0 ]
  need "panel=rewritten"
  has_file_line "| feat/cur | in-progress | 2026-01-15 | next for feat/cur | docs/ai/work/feat--cur.md |"
}

@test "panel_unchanged_writes_nothing" {
  resume_repo
  on_unit feat/cur
  panel
  [ "$status" -eq 0 ]
  need "panel=rewritten"
  resume_git add -A
  resume_git commit -q -m "docs(ai): reconcile record"
  cp "$(status_file)" "$BATS_TEST_TMPDIR/before"
  DCB_TODAY=2026-02-03
  panel --agent other
  [ "$status" -eq 0 ]
  [ "$output" = "panel=unchanged" ]
  cmp "$BATS_TEST_TMPDIR/before" "$(status_file)"
}

@test "panel_rewrites_stale_rows" {
  resume_repo
  resume_unit feat/old
  resume_merge feat/old
  on_unit feat/cur
  resume_status_row feat/old in-progress
  panel
  [ "$status" -eq 0 ]
  need "panel=rewritten"
  has_file_line "Updated: 2026-01-02 · by: tester"
  # A merged unit has no next step: the one in its state file is history.
  has_file_line "| feat/old | done | $(last_date feat/old) | - | docs/ai/work/feat--old.md |"
  has_file_line "| feat/cur | in-progress | $(last_date feat/cur) | next for feat/cur | docs/ai/work/feat--cur.md |"
  ! grep -Fq "| feat/old | in-progress |" "$(status_file)" || false
  # Not done first, then done.
  [ "$(grep -n '^| feat/cur ' "$(status_file)" | cut -d: -f1)" -lt \
    "$(grep -n '^| feat/old ' "$(status_file)" | cut -d: -f1)" ]
}

@test "panel_drops_the_old_next_step_of_a_done_row" {
  resume_repo
  resume_unit feat/old
  resume_merge feat/old
  on_unit feat/cur
  # The row as an earlier version wrote it: right state, next step of before the merge.
  write_status '# Status\nUpdated: 2026-01-01 · by: x\n\n| Branch | State | Updated | Next step | File |\n|---|---|---|---|---|\n| feat/cur | in-progress | 2026-01-02 | next for feat/cur | docs/ai/work/feat--cur.md |\n| feat/old | done | 2026-01-02 | next for feat/old | docs/ai/work/feat--old.md |\n'
  panel
  [ "$status" -eq 0 ]
  need "panel=rewritten"
  has_file_line "| feat/old | done | 2026-01-02 | - | docs/ai/work/feat--old.md |"
  has_file_line "| feat/cur | in-progress | 2026-01-02 | next for feat/cur | docs/ai/work/feat--cur.md |"
  resume_git add -A
  resume_git commit -q -m "docs(ai): reconcile record"
  panel
  [ "$output" = "panel=unchanged" ]
}

@test "panel_removes_abandoned_row" {
  resume_repo
  on_unit feat/cur
  resume_status_row feat/gone in-progress
  panel
  [ "$status" -eq 0 ]
  need "panel=rewritten"
  need "removed=feat/gone"
  ! grep -Fq "feat/gone" "$(status_file)" || false
}

@test "panel_keeps_other_lines" {
  resume_repo
  on_unit feat/cur
  write_status '# Status\nUpdated: 2026-01-01 · by: someone\n\nProse *before* the table.\n\n| Branch | State | Updated | Next step | File |\n|:--|---|---|---|--:|\n| feat/zzz | paused | 2026-01-01 | old | x |\n\n## After\nProse after | the table.\n| not | a row |\n'
  panel
  [ "$status" -eq 0 ]
  need "panel=rewritten"
  {
    printf '# Status\nUpdated: 2026-01-02 · by: tester\n\nProse *before* the table.\n\n'
    printf '| Branch | State | Updated | Next step | File |\n|:--|---|---|---|--:|\n'
    printf '| feat/cur | in-progress | %s | next for feat/cur | docs/ai/work/feat--cur.md |\n' "$(last_date feat/cur)"
    printf '\n## After\nProse after | the table.\n| not | a row |\n'
  } > "$BATS_TEST_TMPDIR/expected"
  diff "$BATS_TEST_TMPDIR/expected" "$(status_file)"
}

@test "panel_pt_br" {
  resume_repo pt-BR
  on_unit feat/cur
  panel
  [ "$status" -eq 0 ]
  need "panel=rewritten"
  has_file_line "Atualizado: 2026-01-02 · por: tester"
  has_file_line "| Branch | Estado | Atualizado | Próximo passo | Arquivo |"
  has_file_line "| feat/cur | in-progress | $(last_date feat/cur) | next for feat/cur | docs/ai/work/feat--cur.md |"
}

@test "panel_keeps_crlf" {
  resume_repo
  on_unit feat/cur
  write_status '# Status\r\nUpdated: YYYY-MM-DD · by: someone\r\n\r\n| Branch | State | Updated | Next step | File |\r\n|---|---|---|---|---|\r\n\r\nKeep this prose.\r\n'
  panel
  [ "$status" -eq 0 ]
  need "panel=rewritten"
  printf '%s\r\n' '# Status' 'Updated: 2026-01-02 · by: tester' '' \
    '| Branch | State | Updated | Next step | File |' '|---|---|---|---|---|' \
    "| feat/cur | in-progress | $(last_date feat/cur) | next for feat/cur | docs/ai/work/feat--cur.md |" \
    '' 'Keep this prose.' > "$BATS_TEST_TMPDIR/expected"
  cmp "$BATS_TEST_TMPDIR/expected" "$(status_file)"
}

@test "panel_escapes_branch_cell" {
  local branch='feat/a`b' escaped='feat/a\`b'
  resume_repo
  on_unit "$branch"
  panel
  [ "$status" -eq 0 ]
  need "panel=rewritten"
  has_file_line "| $escaped | in-progress | $(last_date "$branch") | next for $escaped | docs/ai/work/feat--a-b.md |"
}

@test "panel_rows_escape_literal_pipes" {
  # Supply scan output directly because files-backed Git refs cannot contain pipes on Windows.
  run "$DCB_SH" -c '
    . "$1/scripts/lib/common.sh"
    . "$1/scripts/lib/resume.sh"
    dcb_resume_panel_rows
  ' sh "$RESUME_DIR" <<'EOF'
units=1
unit.1.branch=feat/a|b
unit.1.state=in-progress
unit.1.last_date=2026-01-02
unit.1.next=next for feat/a|b
unit.1.in_panel=no
unit.1.current=yes
EOF
  [ "$status" -eq 0 ]
  [ "$output" = '| feat/a\|b | in-progress | 2026-01-02 | next for feat/a\|b | docs/ai/work/feat--a-b.md |' ]
}

@test "panel_print_writes_nothing" {
  resume_repo
  on_unit feat/cur
  cp "$(status_file)" "$BATS_TEST_TMPDIR/before"
  panel --print
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "panel=preview" ]
  need "Updated: 2026-01-02 · by: tester"
  need "| feat/cur | in-progress | $(last_date feat/cur) | next for feat/cur | docs/ai/work/feat--cur.md |"
  cmp "$BATS_TEST_TMPDIR/before" "$(status_file)"
  [ -z "$(find "$REPO/docs/ai" -name '.STATUS*')" ]
}

@test "panel_rejects_bad_agent_name" {
  resume_repo
  on_unit feat/cur
  run --separate-stderr "$DCB_SH" "$RESUME_DIR/scripts/panel.sh" "$REPO" --agent 'x;y'
  [ "$status" -eq 2 ]
  [ -z "$output" ]
  run --separate-stderr "$DCB_SH" "$RESUME_DIR/scripts/panel.sh" "$REPO" \
    --agent 'a-name-that-is-much-longer-than-forty-chars'
  [ "$status" -eq 2 ]
  run --separate-stderr "$DCB_SH" "$RESUME_DIR/scripts/panel.sh" "$REPO"
  [ "$status" -eq 2 ]
}

@test "panel_compares_rows_as_data" {
  resume_repo
  on_unit feat/cur
  write_status "# Status\nUpdated: 2026-01-01 · by: someone\n\n| Branch | State | Updated | Next step | File |\n|---|---|---|---|---|\n|  \`feat/cur\` |in-progress|   $(last_date feat/cur) | next for feat/cur | docs/ai/work/feat--cur.md\n"
  cp "$(status_file)" "$BATS_TEST_TMPDIR/before"
  panel
  [ "$status" -eq 0 ]
  [ "$output" = "panel=unchanged" ]
  cmp "$BATS_TEST_TMPDIR/before" "$(status_file)"
}

@test "panel_preserves_a_table_at_eof_without_a_final_newline" {
  resume_repo
  on_unit feat/x
  write_status '# Status\nUpdated: YYYY-MM-DD · by: last-agent\n\n| Branch | State | Updated | Next step | File |\n|---|---|---|---|---|\n| feat/x | paused | 2026-01-01 | old | docs/ai/work/feat--x.md |'
  panel
  [ "$status" -eq 0 ]
  need "panel=rewritten"
  [ "$(tail -c 1 "$(status_file)")" = "|" ]
  has_file_line 'Updated: 2026-01-02 · by: tester'
}

@test "panel_accepts_a_temp_directory_with_a_backslash" {
  case "$(uname -s)" in MINGW* | MSYS* | CYGWIN*) skip "Windows uses backslash as a path separator" ;; esac
  resume_repo
  on_unit feat/x
  mkdir "$BATS_TEST_TMPDIR/panel\temp"
  TMPDIR="$BATS_TEST_TMPDIR/panel\temp" panel --print
  [ "$status" -eq 0 ]
  need "panel=preview"
}

@test "panel_previews_awaiting_approval_and_writes_only_after_approval" {
  resume_repo
  resume_unit feat/x awaiting-approval
  resume_git checkout -q feat/x
  cp "$(status_file)" "$BATS_TEST_TMPDIR/before"
  panel --print
  [ "$status" -eq 0 ]
  need "panel=preview"
  cmp "$BATS_TEST_TMPDIR/before" "$(status_file)"
  panel
  [ "$status" -eq 5 ]
  need "reason=awaiting-approval"
  cmp "$BATS_TEST_TMPDIR/before" "$(status_file)"
  panel --approved
  [ "$status" -eq 0 ]
  need "panel=rewritten"
}

@test "panel_refuses_to_publish_an_oversized_rewrite" {
  resume_repo
  on_unit feat/x
  {
    printf '# Status\nUpdated: YYYY-MM-DD · by: agent\n\n'
    awk 'BEGIN { for (i = 0; i < 654; i++) printf "%099d\n", i }'
    printf '\n| Branch | State | Updated | Next step | File |\n|---|---|---|---|---|\n'
  } > "$(status_file)"
  resume_git add -- docs/ai/STATUS.md
  resume_git commit -q -m 'test: panel just below the size limit'
  cp "$(status_file)" "$BATS_TEST_TMPDIR/before"
  [ "$(wc -c < "$(status_file)")" -le 65536 ]
  panel
  [ "$status" -eq 1 ]
  cmp "$BATS_TEST_TMPDIR/before" "$(status_file)"
}

@test "panel_keeps_prose_before_the_updated_line_and_accepts_a_long_agent_name" {
  resume_repo
  on_unit feat/x
  write_status '# Status\nThis describes the panel.\nUpdated: YYYY-MM-DD · by: last-agent\n\n| Branch | State | Updated | Next step | File |\n|---|---|---|---|---|\n'
  local name='Agent.Name 01234567890123456789012345678'
  [ "${#name}" -eq 40 ]
  panel --agent "$name"
  [ "$status" -eq 0 ]
  need "panel=rewritten"
  has_file_line 'This describes the panel.'
  has_file_line "Updated: 2026-01-02 · by: $name"
}

@test "panel_refuses_binary_prose_without_a_rewrite" {
  resume_repo
  on_unit feat/x
  printf '\nBinary\000prose\n' >> "$(status_file)"
  cp "$(status_file)" "$BATS_TEST_TMPDIR/before"
  panel --allow-dirty-record
  [ "$status" -eq 1 ]
  cmp "$BATS_TEST_TMPDIR/before" "$(status_file)"
}

@test "panel_rewrite_keeps_the_file_mode" {
  case "$(uname -s)" in MINGW* | MSYS* | CYGWIN*) skip "Windows does not expose POSIX file modes" ;; esac
  resume_repo
  on_unit feat/x
  chmod 640 "$(status_file)"
  local before
  before="$(LC_ALL=C ls -ld "$(status_file)" | cut -c 1-10)"
  panel
  [ "$status" -eq 0 ]
  need "panel=rewritten"
  [ "$(LC_ALL=C ls -ld "$(status_file)" | cut -c 1-10)" = "$before" ]
}
