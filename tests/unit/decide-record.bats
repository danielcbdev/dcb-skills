#!/usr/bin/env bats
# Unit tests for dcb-decide's write script (scripts/record.sh).

load ../helpers/common
load ../helpers/resume
load ../helpers/decide

bats_require_minimum_version 1.5.0

HANDOFF_DIR="$DCB_REPO_ROOT/skills/dcb-handoff"

setup() {
  DCB_TODAY=2026-01-15
  export DCB_TODAY
}

record() {
  run --separate-stderr "$DCB_SH" "$DECIDE_DIR/scripts/record.sh" "$REPO" --request "$1"
}

# write_request FILE: the request body comes from stdin.
write_request() {
  cat > "$1"
}

tree_sum() {
  find "$REPO" -path "$REPO/.git" -prune -o -type f -exec cksum {} + | LC_ALL=C sort
}

start_unit() {
  decide_repo "${1:-en}"
  decide_unit feat/x
}

@test "record_usage_exits_2" {
  start_unit
  run --separate-stderr "$DCB_SH" "$DECIDE_DIR/scripts/record.sh" "$REPO"
  [ "$status" -eq 2 ]
}

@test "record_creates_decision" {
  local req="$BATS_TEST_TMPDIR/req"
  start_unit
  write_request "$req" << 'EOF'
action: decision
---
Use SQLite
---
The data is local and small.
---
Store the records in SQLite. Postgres was rejected: it needs a server.
---
One file, no daemon.
EOF
  record "$req"
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" | grep -qx 'record=done'
  printf '%s\n' "$output" | grep -qx 'id=D-0001'
  [ -f "$REPO/docs/ai/decisions/0001-use-sqlite.md" ]
  grep -qx '# D-0001: Use SQLite' "$REPO/docs/ai/decisions/0001-use-sqlite.md"
  grep -qx -- '- ID: D-0001' "$REPO/docs/ai/decisions/0001-use-sqlite.md"
  grep -qx -- '- Date: 2026-01-15' "$REPO/docs/ai/decisions/0001-use-sqlite.md"
  grep -qx -- '- Decided by: Example Owner' "$REPO/docs/ai/decisions/0001-use-sqlite.md"
  grep -qx -- '- Status: accepted' "$REPO/docs/ai/decisions/0001-use-sqlite.md"
  grep -q 'Postgres was rejected' "$REPO/docs/ai/decisions/0001-use-sqlite.md"
  grep -q '\[D-0001\](0001-use-sqlite.md)' "$REPO/docs/ai/decisions/README.md"
  [ -z "$(git -C "$REPO" diff --cached --name-only)" ]
}

@test "record_creates_question" {
  local req="$BATS_TEST_TMPDIR/req"
  start_unit
  write_request "$req" << 'EOF'
action: question
blocks: no
---
Which cache
---
Reads are slow.
---
Redis or in-process.
---
Start in-process.
---
Latency of the list page.
EOF
  record "$req"
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" | grep -qx 'id=Q-0001'
  grep -qx -- '- Status: open' "$REPO/docs/ai/questions/0001-which-cache.md"
  grep -qx -- '- Blocks: no' "$REPO/docs/ai/questions/0001-which-cache.md"
  grep -q '\[Q-0001\](0001-which-cache.md)' "$REPO/docs/ai/questions/README.md"
}

@test "record_solo_uses_owner" {
  local req="$BATS_TEST_TMPDIR/req"
  start_unit
  write_request "$req" << 'EOF'
action: decision
decided-by: Someone Else
---
Keep make
---
The verify command is already make.
---
Keep make verify.
---
No new tool.
EOF
  record "$req"
  [ "$status" -eq 0 ]
  grep -qx -- '- Decided by: Example Owner' "$REPO/docs/ai/decisions/0001-keep-make.md"
}

@test "record_team_requires_decided_by" {
  local req="$BATS_TEST_TMPDIR/req"
  start_unit
  sed 's/^team = solo/team = team/' "$REPO/docs/ai/policy.conf" > "$BATS_TEST_TMPDIR/policy"
  cat "$BATS_TEST_TMPDIR/policy" > "$REPO/docs/ai/policy.conf"
  write_request "$req" << 'EOF'
action: decision
---
Keep make
---
Context.
---
Keep make verify.
---
None.
EOF
  record "$req"
  [ "$status" -eq 5 ]
  printf '%s\n' "$output" | grep -qx 'reason=decided-by'
  [ ! -f "$REPO/docs/ai/decisions/0001-keep-make.md" ]
}

@test "record_refuses_email" {
  local req="$BATS_TEST_TMPDIR/req"
  start_unit
  sed 's/^team = solo/team = team/' "$REPO/docs/ai/policy.conf" > "$BATS_TEST_TMPDIR/policy"
  cat "$BATS_TEST_TMPDIR/policy" > "$REPO/docs/ai/policy.conf"
  write_request "$req" << 'EOF'
action: decision
decided-by: owner@example.invalid
---
Keep make
---
Context.
---
Keep make verify.
---
None.
EOF
  record "$req"
  [ "$status" -eq 5 ]
  printf '%s\n' "$output" | grep -qx 'reason=email'
}

@test "record_supersedes_accepted" {
  local req="$BATS_TEST_TMPDIR/req"
  start_unit
  decide_write_decision 0001 sqlite SQLite accepted
  printf '| [D-0001](0001-sqlite.md) | SQLite | accepted | 2026-01-10 |\n' >> "$REPO/docs/ai/decisions/README.md"
  write_request "$req" << 'EOF'
action: supersede
replaces: D-0001
---
Use Postgres
---
The data grew.
---
Move to Postgres.
---
A server is now required.
EOF
  record "$req"
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" | grep -qx 'id=D-0002'
  grep -qx -- '- Status: superseded by D-0002' "$REPO/docs/ai/decisions/0001-sqlite.md"
  grep -q 'superseded by D-0002' "$REPO/docs/ai/decisions/README.md"
  grep -q '\[D-0002\](0002-use-postgres.md)' "$REPO/docs/ai/decisions/README.md"
  grep -qx '# D-0001: SQLite' "$REPO/docs/ai/decisions/0001-sqlite.md"
  grep -qx '| \[D-0001\](0001-sqlite.md) | SQLite | superseded by D-0002 | 2026-01-10 |' \
    "$REPO/docs/ai/decisions/README.md"
}

@test "record_refuses_supersede_of_superseded" {
  local req="$BATS_TEST_TMPDIR/req" before
  start_unit
  decide_write_decision 0001 sqlite SQLite "superseded by D-0002"
  before="$(tree_sum)"
  write_request "$req" << 'EOF'
action: supersede
replaces: D-0001
---
Use something else
---
Context.
---
Change again.
---
None.
EOF
  record "$req"
  [ "$status" -eq 5 ]
  printf '%s\n' "$output" | grep -qx 'reason=not-accepted'
  [ "$before" = "$(tree_sum)" ]
}

@test "record_answers_open_question" {
  local req="$BATS_TEST_TMPDIR/req"
  start_unit
  decide_write_question 0001 cache Cache open yes
  printf '| [Q-0001](0001-cache.md) | Cache | open | 2026-01-10 |\n' >> "$REPO/docs/ai/questions/README.md"
  write_request "$req" << 'EOF'
action: answer
answers: Q-0001
---
Use in-process cache
---
The question asked which cache.
---
Use an in-process cache.
---
No new dependency.
EOF
  record "$req"
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" | grep -qx 'id=D-0001'
  grep -qx -- '- Status: answered (D-0001)' "$REPO/docs/ai/questions/0001-cache.md"
  grep -q 'answered (D-0001)' "$REPO/docs/ai/questions/README.md"
}

@test "record_refuses_answer_of_answered" {
  local req="$BATS_TEST_TMPDIR/req" before
  start_unit
  decide_write_question 0001 cache Cache "answered (D-0001)" no
  before="$(tree_sum)"
  write_request "$req" << 'EOF'
action: answer
answers: Q-0001
---
Again
---
Context.
---
Again.
---
None.
EOF
  record "$req"
  [ "$status" -eq 5 ]
  printf '%s\n' "$output" | grep -qx 'reason=not-open'
  [ "$before" = "$(tree_sum)" ]
}

@test "record_hostile_title" {
  local req="$BATS_TEST_TMPDIR/req"
  start_unit
  write_request "$req" << 'EOF'
action: decision
---
Use | "x" $(touch pwned) `id` café
and a second line
---
Context with | pipe.
---
Keep the hostile title as text.
---
None.
EOF
  record "$req"
  [ "$status" -eq 0 ]
  [ ! -e "$REPO/pwned" ]
  [ ! -e pwned ]
  grep -q 'café' "$REPO"/docs/ai/decisions/0001-*.md
  grep -q '\\|' "$REPO/docs/ai/decisions/README.md"
  grep -q 'touch pwned' "$REPO/docs/ai/decisions/README.md"
}

@test "record_pt_br_template" {
  local req="$BATS_TEST_TMPDIR/req"
  start_unit pt-BR
  write_request "$req" << 'EOF'
action: decision
---
Usar SQLite
---
Os dados são locais.
---
Guardar em SQLite.
---
Um arquivo só.
EOF
  record "$req"
  [ "$status" -eq 0 ]
  grep -qx '# D-0001: Usar SQLite' "$REPO/docs/ai/decisions/0001-usar-sqlite.md"
  grep -q '^## Context$' "$REPO/docs/ai/decisions/0001-usar-sqlite.md"
  grep -q 'Os dados são locais' "$REPO/docs/ai/decisions/0001-usar-sqlite.md"
  grep -q '| ID | Título | Status | Data |' "$REPO/docs/ai/decisions/README.md"
}

@test "record_keeps_user_index_bytes" {
  local req="$BATS_TEST_TMPDIR/req"
  start_unit
  cat > "$REPO/docs/ai/decisions/README.md" << 'EOF'
# Decisions

Keep this note.

| ID | Title | Status | Date |
|---|---|---|---|

Footer stays.
EOF
  write_request "$req" << 'EOF'
action: decision
---
Keep make
---
Context.
---
Keep make.
---
None.
EOF
  record "$req"
  [ "$status" -eq 0 ]
  grep -qx 'Keep this note.' "$REPO/docs/ai/decisions/README.md"
  grep -qx 'Footer stays.' "$REPO/docs/ai/decisions/README.md"
  grep -q '\[D-0001\](0001-keep-make.md)' "$REPO/docs/ai/decisions/README.md"
}

@test "record_escapes_index_cell" {
  local req="$BATS_TEST_TMPDIR/req"
  start_unit
  write_request "$req" << 'EOF'
action: decision
---
A | B
---
Context.
---
Decision.
---
None.
EOF
  record "$req"
  [ "$status" -eq 0 ]
  grep -q 'A \\| B' "$REPO/docs/ai/decisions/README.md"
}

@test "record_refuses_off_unit" {
  local req="$BATS_TEST_TMPDIR/req" before
  decide_repo
  write_request "$req" << 'EOF'
action: decision
---
Keep make
---
Context.
---
Keep make.
---
None.
EOF
  before="$(tree_sum)"
  record "$req"
  [ "$status" -eq 5 ]
  printf '%s\n' "$output" | grep -qx 'reason=role'
  [ "$before" = "$(tree_sum)" ]
}

@test "record_refuses_merged" {
  local req="$BATS_TEST_TMPDIR/req" before
  start_unit
  resume_git add -A
  resume_git commit -q --allow-empty -m "feat: x"
  resume_merge feat/x
  git -C "$REPO" checkout -q feat/x
  write_request "$req" << 'EOF'
action: decision
---
Keep make
---
Context.
---
Keep make.
---
None.
EOF
  before="$(tree_sum)"
  record "$req"
  [ "$status" -eq 5 ]
  printf '%s\n' "$output" | grep -qx 'reason=merged'
  [ "$before" = "$(tree_sum)" ]
}

@test "record_refuses_no_table" {
  local req="$BATS_TEST_TMPDIR/req" before
  start_unit
  printf '# Decisions\n\nno table\n' > "$REPO/docs/ai/decisions/README.md"
  write_request "$req" << 'EOF'
action: decision
---
Keep make
---
Context.
---
Keep make.
---
None.
EOF
  before="$(tree_sum)"
  record "$req"
  [ "$status" -eq 5 ]
  printf '%s\n' "$output" | grep -qx 'reason=no-table'
  [ "$before" = "$(tree_sum)" ]
}

@test "record_refuses_symlink" {
  local req="$BATS_TEST_TMPDIR/req"
  skip_on_windows
  start_unit
  rm "$REPO/docs/ai/decisions/_template.md"
  ln -s README.md "$REPO/docs/ai/decisions/_template.md"
  write_request "$req" << 'EOF'
action: decision
---
Keep make
---
Context.
---
Keep make.
---
None.
EOF
  record "$req"
  [ "$status" -eq 3 ]
}

@test "record_refuses_overflow" {
  local req="$BATS_TEST_TMPDIR/req" before
  start_unit
  decide_write_decision 9999 last Last accepted
  write_request "$req" << 'EOF'
action: decision
---
One more
---
Context.
---
No.
---
None.
EOF
  before="$(tree_sum)"
  record "$req"
  [ "$status" -eq 5 ]
  printf '%s\n' "$output" | grep -qx 'reason=overflow'
  [ "$before" = "$(tree_sum)" ]
}

@test "record_skips_number_taken_on_another_branch" {
  local req="$BATS_TEST_TMPDIR/req"
  decide_repo
  decide_unit feat/other
  decide_write_decision 0001 taken Taken accepted
  resume_git add -A
  resume_git commit -q -m "docs: taken"
  decide_unit feat/current
  write_request "$req" << 'EOF'
action: decision
---
Keep make
---
Context.
---
Keep make.
---
None.
EOF
  record "$req"
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" | grep -qx 'id=D-0002'
  [ -f "$REPO/docs/ai/decisions/0002-keep-make.md" ]
}

@test "record_in_linked_worktree" {
  local req="$BATS_TEST_TMPDIR/req" wt="$BATS_TEST_TMPDIR/linked tree"
  decide_repo
  resume_unit feat/w
  git -C "$REPO" worktree add -q "$wt" feat/w
  write_request "$req" << 'EOF'
action: decision
---
Keep make
---
Context.
---
Keep make.
---
None.
EOF
  run --separate-stderr "$DCB_SH" "$DECIDE_DIR/scripts/record.sh" "$wt" --request "$req"
  [ "$status" -eq 0 ]
  [ -f "$wt/docs/ai/decisions/0001-keep-make.md" ]
}

@test "record_handoff_commit_accepts_the_files" {
  local req="$BATS_TEST_TMPDIR/req" slug file
  start_unit
  write_request "$req" << 'EOF'
action: decision
---
Keep make
---
Context.
---
Keep make.
---
None.
EOF
  record "$req"
  [ "$status" -eq 0 ]
  slug="$(resume_slug feat/x)"
  file="$REPO/docs/ai/work/$slug.md"
  printf '| %s | tester | recorded a decision, verify: not run | next |\n' "$DCB_TODAY" >> "$file"
  "$DCB_SH" "$HANDOFF_DIR/scripts/panel.sh" "$REPO" --agent tester --allow-dirty-record > /dev/null
  run --separate-stderr "$DCB_SH" "$HANDOFF_DIR/scripts/commit.sh" "$REPO" \
    --message "docs(ai): record a decision" -- docs/ai/decisions/0001-keep-make.md \
    docs/ai/decisions/README.md
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" | grep -qx 'commit=done'
  git -C "$REPO" show --name-only --format= HEAD | grep -qx 'docs/ai/decisions/0001-keep-make.md'
  git -C "$REPO" show --name-only --format= HEAD | grep -qx 'docs/ai/decisions/README.md'
}
