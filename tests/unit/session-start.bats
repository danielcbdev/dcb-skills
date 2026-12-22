#!/usr/bin/env bats
# Unit tests for skills/dcb-ai-setup/templates/common/session-start.sh (the static hook script).
# The script runs under the shell under test ($DCB_SH). Every repository lives under
# $BATS_TEST_TMPDIR (make_repo); nothing else is written.

load ../helpers/common
bats_require_minimum_version 1.5.0

HOOK="${DCB_HOOK_UNDER_TEST:-$SKILL_DIR/templates/common/session-start.sh}"

# hook [args...]: run the hook from $REPO with the shell under test (stdout and stderr in $output).
hook() {
  cd "$REPO" || return 1
  run "$DCB_SH" "$HOOK" "$@"
}

# hook_stdout [args...]: run the hook from $REPO and keep ONLY stdout in $output.
hook_stdout() {
  cd "$REPO" || return 1
  run --separate-stderr "$DCB_SH" "$HOOK" "$@"
}

# seed_docs: a work file for branch "develop" and a STATUS.md with one row.
seed_docs() {
  mkdir -p "$REPO/docs/ai/work"
  cat > "$REPO/docs/ai/work/develop.md" <<'EOF'
# develop
- State: in-progress

## Goal
Ship it.

## Next step (exact)
Run the migration dry run, then open the PR.

## Open questions
none
EOF
  cat > "$REPO/docs/ai/STATUS.md" <<'EOF'
# Status
Updated: 2026-01-01 · by: agent

| Branch | State | Updated | Next step | File |
|---|---|---|---|---|
| develop | in-progress | 2026-01-01 | dry run | docs/ai/work/develop.md |
EOF
}

# strict_json_line <text>: status 0 if <text> is exactly one line {"additional_context": "..."}
# whose string holds only unescaped printable bytes and valid JSON escapes (no jq needed).
strict_json_line() {
  [ "$(printf '%s\n' "$1" | wc -l | tr -d ' ')" -eq 1 ] || return 1
  printf '%s\n' "$1" |
    LC_ALL=C grep -q -E '^\{"additional_context": "([^"\\[:cntrl:]]|\\["\\/bfnrt]|\\u[0-9a-f]{4})*"\}$'
}

@test "session_start_prints_next_step" {
  make_repo empty
  seed_docs
  hook
  [ "$status" -eq 0 ]
  need "[dcb] branch: develop"
  need "[dcb] next step: Run the migration dry run, then open the PR."
  need "[dcb] status:"
  need "| develop | in-progress | 2026-01-01 | dry run | docs/ai/work/develop.md |"
  need '[dcb] follow section 3 of AGENTS.md before acting.'
  # The section stops at the next heading.
  lack_re 'Open questions|^none$'
}

@test "session_start_without_docs_exits_zero" {
  make_repo empty
  hook
  [ "$status" -eq 0 ]
  need "[dcb] branch: develop"
  need '[dcb] follow section 3 of AGENTS.md before acting.'
  lack_re 'next step|status:'
}

@test "session_start_outside_repo_exits_zero" {
  local dir="$BATS_TEST_TMPDIR/not a repo"
  mkdir -p "$dir"
  cd "$dir"
  GIT_CEILING_DIRECTORIES="$BATS_TEST_TMPDIR" run "$DCB_SH" "$HOOK"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
  GIT_CEILING_DIRECTORIES="$BATS_TEST_TMPDIR" run "$DCB_SH" "$HOOK" --json
  [ "$status" -eq 0 ]
  [ "$output" = "{}" ]
}

# decoded_size <json line>: byte size of the decoded additional_context (jq, else python3, else
# a sed unescape that counts every escape as one byte).
decoded_size() {
  if command -v jq > /dev/null 2>&1; then
    # utf8bytelength (jq >= 1.6) counts bytes without printing them; native jq.exe on Windows
    # writes LF as CRLF, so the fallback strips CR (the test content holds none).
    if printf '' | jq -n '"a" | utf8bytelength' > /dev/null 2>&1; then
      printf '%s\n' "$1" | jq '.additional_context | utf8bytelength' | tr -d '\r\n'
    else
      printf '%s\n' "$1" | jq -j .additional_context | tr -d '\r' | wc -c | tr -d ' '
    fi
  elif command -v python3 > /dev/null 2>&1; then
    printf '%s\n' "$1" | python3 -c 'import json,sys; sys.stdout.write(str(len(json.loads(sys.stdin.buffer.read().decode("utf-8"))["additional_context"].encode("utf-8"))))'
  else
    printf '%s\n' "$1" | sed -e 's/^{"additional_context": "//' -e 's/"}$//' \
      -e 's/\\\\/B/g' -e 's/\\"/Q/g' -e 's/\\n/N/g' -e 's/\\t/T/g' -e 's/\\r/R/g' \
      -e 's/\\u[0-9a-f][0-9a-f][0-9a-f][0-9a-f]/U/g' | tr -d '\n' | wc -c | tr -d ' '
  fi
}

# long_row <n> <char-sequence>: print a table row holding <n> copies of the sequence.
long_row() {
  printf '| '
  awk -v n="$1" -v s="$2" 'BEGIN { for (i = 0; i < n; i++) printf "%s", s }'
  printf ' |\n'
}

@test "session_start_output_capped_4kb" {
  local follow='[dcb] follow section 3 of AGENTS.md before acting.' size
  make_repo empty
  seed_docs
  # One 8 KB row: well within the 40-row cap, so only the byte cap can bound the output.
  long_row 8000 x >> "$REPO/docs/ai/STATUS.md"
  [ "$(wc -c < "$REPO/docs/ai/STATUS.md" | tr -d ' ')" -gt 8000 ]
  cd "$REPO"
  "$DCB_SH" "$HOOK" > "$BATS_TEST_TMPDIR/out.txt"
  [ "$(wc -c < "$BATS_TEST_TMPDIR/out.txt" | tr -d ' ')" -eq 4096 ]
  [ "$(tail -n 1 "$BATS_TEST_TMPDIR/out.txt")" = "$follow" ]
  "$DCB_SH" "$HOOK" --json > "$BATS_TEST_TMPDIR/out.json"
  strict_json_line "$(cat "$BATS_TEST_TMPDIR/out.json")"
  size="$(decoded_size "$(cat "$BATS_TEST_TMPDIR/out.json")")"
  [ "$size" -le 4096 ]
  [ "$size" -gt 4000 ]
}

@test "session_start_long_next_step_line_is_capped_and_follow_line_survives" {
  local follow='[dcb] follow section 3 of AGENTS.md before acting.'
  make_repo empty
  mkdir -p "$REPO/docs/ai/work"
  { printf '## Next step (exact)\n'; awk 'BEGIN { for (i = 0; i < 9000; i++) printf "n"; printf "\n" }'; } > "$REPO/docs/ai/work/develop.md"
  cd "$REPO"
  "$DCB_SH" "$HOOK" > "$BATS_TEST_TMPDIR/out.txt"
  [ "$(wc -c < "$BATS_TEST_TMPDIR/out.txt" | tr -d ' ')" -eq 4096 ]
  [ "$(tail -n 1 "$BATS_TEST_TMPDIR/out.txt")" = "$follow" ]
}

@test "session_start_reports_omitted_rows_and_keeps_follow_line" {
  local i
  make_repo empty
  seed_docs
  i=0
  while [ "$i" -lt 60 ]; do
    printf '| row-%s | s | d | n | f |\n' "$i" >> "$REPO/docs/ai/STATUS.md"
    i=$((i + 1))
  done
  hook
  [ "$status" -eq 0 ]
  # 1 header + 1 separator + 1 seeded + 60 added = 63 rows; 40 shown.
  need "[dcb] (23 more rows omitted)"
  need '[dcb] follow section 3 of AGENTS.md before acting.'
  lack "| row-59 | s | d | n | f |"
}

@test "session_start_accepts_indented_table_rows" {
  make_repo empty
  mkdir -p "$REPO/docs/ai"
  printf '   | a | b |\n    | too indented |\n| c | d |\n' > "$REPO/docs/ai/STATUS.md"
  hook
  need "   | a | b |"
  need "| c | d |"
  lack "    | too indented |"
}

@test "session_start_plain_mode_strips_terminal_escapes" {
  make_repo empty
  mkdir -p "$REPO/docs/ai"
  printf '| \033[31mred\033[0m | bell\007 | del\177 | tab\there | cr\r |\n' > "$REPO/docs/ai/STATUS.md"
  cd "$REPO"
  "$DCB_SH" "$HOOK" > "$BATS_TEST_TMPDIR/out.txt"
  ! LC_ALL=C grep -q "$(printf '[\001-\010\013-\037\177]')" "$BATS_TEST_TMPDIR/out.txt" || false
  grep -q -F '| [31mred[0m | bell | del | tab	here | cr |' "$BATS_TEST_TMPDIR/out.txt"
}

@test "session_start_reads_only_docs_ai" {
  local paths
  make_repo empty
  seed_docs
  plant_canary "$REPO/README.md"
  plant_canary "$REPO/AGENTS.md"
  hook
  [ "$status" -eq 0 ]
  assert_no_canary_text "$output"
  # Source: every docs/ path starts with docs/ai/, and AGENTS.md is only ever printed.
  paths="$(grep -v -E '^[[:space:]]*#' "$HOOK" | grep -o -E 'docs/[A-Za-z0-9_./${}"-]*' || true)"
  [ -n "$paths" ]
  ! printf '%s\n' "$paths" | grep -v -E '^docs/ai(/|$)' || false
  ! grep -v -E '^[[:space:]]*#' "$HOOK" | grep -E '(cat|awk|sed|grep|head|tail|read|<)[^|]*(AGENTS|README|\.env|\.\./)' || false
}

@test "session_start_missing_section_ok" {
  make_repo empty
  mkdir -p "$REPO/docs/ai/work"
  printf '# develop\n\n## Goal\nx\n' > "$REPO/docs/ai/work/develop.md"
  hook
  [ "$status" -eq 0 ]
  need "[dcb] branch: develop"
  lack_re 'next step'
}

@test "session_start_detached_head" {
  make_repo empty
  seed_docs
  git -C "$REPO" checkout -q --detach
  hook
  [ "$status" -eq 0 ]
  need "[dcb] branch: (detached)"
  lack_re 'next step'
  need '[dcb] follow section 3 of AGENTS.md before acting.'
}

@test "session_start_json_mode" {
  local want
  make_repo empty
  seed_docs
  # A quote, a backslash, a tab and control bytes in STATUS.md must come out as valid JSON (the
  # control bytes stripped).
  printf '| q"uote | back\\slash | tab\there | ctl\001\037x | f |\n' >> "$REPO/docs/ai/STATUS.md"
  hook_stdout --json
  [ "$status" -eq 0 ]
  strict_json_line "$output"
  # Control bytes are stripped before the escape, as in plain mode.
  case "$output" in *'\u0001'* | *'\u001f'*) return 1 ;; esac
  case "$output" in *'| ctlx |'*) ;; *) return 1 ;; esac
  case "$output" in *'\t'*) ;; *) return 1 ;; esac
  if command -v jq > /dev/null 2>&1; then
    printf '%s\n' "$output" | jq -e .additional_context > /dev/null
    want="$(printf '%s\n' "$output" | jq -r .additional_context | tr -d '\r')"
    case "$want" in *'[dcb] branch: develop'*) ;; *) return 1 ;; esac
    case "$want" in *'| q"uote | back\slash | tab'*) ;; *) return 1 ;; esac
    case "$want" in *'[dcb] next step: Run the migration dry run'*) ;; *) return 1 ;; esac
  fi
}

@test "session_start_json_truncation_keeps_valid_escapes" {
  local size
  make_repo empty
  seed_docs
  # 3000 quote-backslash pairs: every byte of the row escapes to two, so an escape straddles any
  # byte count the cut lands on.
  long_row 3000 '"\\' >> "$REPO/docs/ai/STATUS.md"
  hook_stdout --json
  [ "$status" -eq 0 ]
  strict_json_line "$output"
  size="$(decoded_size "$output")"
  [ "$size" -le 4096 ]
  [ "$size" -gt 4000 ]
  if command -v jq > /dev/null 2>&1; then
    printf '%s\n' "$output" | jq -e .additional_context > /dev/null
  fi
}

# check_utf8_json <json line>: valid UTF-8 JSON (python3 when present, jq when present).
check_utf8_json() {
  if command -v python3 > /dev/null 2>&1; then
    printf '%s\n' "$1" | python3 -c 'import json,sys; json.loads(sys.stdin.buffer.read().decode("utf-8"))'
  fi
  if command -v jq > /dev/null 2>&1; then
    printf '%s\n' "$1" | jq -e .additional_context > /dev/null
  fi
  strict_json_line "$1"
}

@test "session_start_json_is_valid_utf8" {
  local prefix
  make_repo empty
  seed_docs
  # Invalid bytes first, then a 4200-byte row of two-byte characters that the cut lands inside;
  # the extra ASCII prefix flips the parity so one of the two runs cuts mid-character.
  for prefix in "" "x"; do
    cp "$REPO/docs/ai/STATUS.md" "$BATS_TEST_TMPDIR/status.keep"
    printf '| a\377\376b\300\200c\355\240\200d |\n' >> "$REPO/docs/ai/STATUS.md"
    { printf '| %s' "$prefix"; awk 'BEGIN { for (i = 0; i < 2100; i++) printf "\303\251" }'; printf ' |\n'; } >> "$REPO/docs/ai/STATUS.md"
    hook_stdout --json
    [ "$status" -eq 0 ]
    check_utf8_json "$output"
    case "$output" in *'| a??b??c???d |'*) ;; *) echo "$output" >&2; return 1 ;; esac
    cp "$BATS_TEST_TMPDIR/status.keep" "$REPO/docs/ai/STATUS.md"
  done
}

@test "session_start_json_keeps_valid_multibyte_text" {
  make_repo empty
  mkdir -p "$REPO/docs/ai"
  printf '| a\303\251 \342\202\254 \360\237\230\200 |\n' > "$REPO/docs/ai/STATUS.md"
  hook_stdout --json
  check_utf8_json "$output"
  if command -v jq > /dev/null 2>&1; then
    printf '%s\n' "$output" | jq -r .additional_context | tr -d '\r' | grep -q -F "$(printf '| a\303\251 \342\202\254 \360\237\230\200 |')"
  fi
}

@test "session_start_json_strips_control_bytes_and_bounds_raw_size" {
  local i raw
  make_repo empty
  seed_docs
  # Rows of control bytes (each would escape to six bytes) and of quote-backslash pairs (two
  # bytes each): stripping the controls first bounds the raw JSON to about twice the text.
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15 16 17 18 19 20; do
    printf '| c\001\002\003\004\005\006\007\010\013\014\016\017\020\021\022\023\024\025\026\027\030\031\032\033\034\035\036\037\177 |\n' >> "$REPO/docs/ai/STATUS.md"
  done
  long_row 3000 '"\\' >> "$REPO/docs/ai/STATUS.md"
  hook_stdout --json
  [ "$status" -eq 0 ]
  strict_json_line "$output"
  raw="$(printf '%s\n' "$output" | wc -c | tr -d ' ')"
  [ "$raw" -le 8448 ]
  case "$output" in *'\u00'*) echo "control byte escape left in: $output" >&2; return 1 ;; esac
  check_utf8_json "$output"
}

@test "session_start_follow_line_is_language_neutral" {
  local want='[dcb] follow section 3 of AGENTS.md before acting.'
  make_repo empty
  hook_stdout
  [ "$(printf '%s\n' "$output" | tail -n 1)" = "$want" ]
  hook_stdout --json
  case "$output" in *"$want"*) ;; *) return 1 ;; esac
}

@test "slug_matches_dcb_slug" {
  local fn="$BATS_TEST_TMPDIR/slug-fn.sh" b mine ref
  sed -n '/^dcb_hook_slug() {/,/^}/p' "$HOOK" > "$fn"
  [ -s "$fn" ]
  for b in "fix/double-refund" "feat/a b" "feat/ação" "a//b" "x.y_z-1" "-"; do
    mine="$("$DCB_SH" -c '. "$1"; dcb_hook_slug "$2"' sh "$fn" "$b")"
    ref="$("$DCB_SH" -c '. "$1/scripts/lib/common.sh"; dcb_slug "$2"' sh "$SKILL_DIR" "$b")"
    [ "$mine" = "$ref" ] || {
      echo "slug differs for '$b': '$mine' vs '$ref'" >&2
      return 1
    }
  done
  [ "$("$DCB_SH" -c '. "$1"; dcb_hook_slug "$2"' sh "$fn" "feat/a b")" = "feat--a-b" ]
}

@test "session_start_uses_work_file_of_slugged_branch" {
  make_repo empty
  mkdir -p "$REPO/docs/ai/work"
  git -C "$REPO" checkout -q -b feat/my-thing
  printf '## Next step (exact)\nDo the thing.\n' > "$REPO/docs/ai/work/feat--my-thing.md"
  hook
  [ "$status" -eq 0 ]
  need "[dcb] branch: feat/my-thing"
  need "[dcb] next step: Do the thing."
}

@test "session_start_ignores_symlinked_files" {
  local secret="$BATS_TEST_TMPDIR/outside-secret.md"
  make_repo empty
  mkdir -p "$REPO/docs/ai/work"
  plant_canary "$secret"
  printf '## Next step (exact)\n%s\n' "$CANARY" >> "$secret"
  if ! ln -s "$secret" "$REPO/docs/ai/STATUS.md" 2> /dev/null || [ ! -L "$REPO/docs/ai/STATUS.md" ]; then
    skip "symlinks are not available on this system"
  fi
  ln -s "$secret" "$REPO/docs/ai/work/develop.md"
  hook
  [ "$status" -eq 0 ]
  assert_no_canary_text "$output"
  need "[dcb] branch: develop"
  lack_re 'next step|status:'
}

@test "session_start_ignores_symlinked_docs_ai" {
  make_repo empty
  make_symlink_escape "$REPO"
  mkdir -p "$SYMLINK_OUTSIDE/work"
  plant_canary "$SYMLINK_OUTSIDE/STATUS.md"
  printf '## Next step (exact)\n%s\n' "$CANARY" > "$SYMLINK_OUTSIDE/work/develop.md"
  hook
  [ "$status" -eq 0 ]
  assert_no_canary_text "$output"
  need "[dcb] branch: develop"
}

@test "session_start_never_runs_cwd_git" {
  local sentinel="$BATS_TEST_TMPDIR/git-sentinel" sh_abs gitdir
  make_repo empty
  seed_docs
  sh_abs="$(command -v "$DCB_SH")"
  gitdir="$(dirname "$(command -v git)")"
  printf '#!/bin/sh\n: > "%s"\nexit 1\n' "$sentinel" > "$REPO/git"
  chmod +x "$REPO/git"
  cd "$REPO"
  PATH=":$gitdir:/usr/bin:/bin:." run "$sh_abs" "$HOOK"
  [ "$status" -eq 0 ]
  [ ! -e "$sentinel" ]
  need "[dcb] branch: develop"
}

@test "session_start_never_runs_cwd_tools" {
  local sentinel="$BATS_TEST_TMPDIR/tool-sentinel" sh_abs gitdir t
  make_repo empty
  seed_docs
  sh_abs="$(command -v "$DCB_SH")"
  gitdir="$(dirname "$(command -v git)")"
  for t in awk head tr sed dirname; do
    printf '#!/bin/sh\n: > "%s"\nexit 1\n' "$sentinel" > "$REPO/$t"
    chmod +x "$REPO/$t"
  done
  cd "$REPO"
  PATH=".:$gitdir:/usr/bin:/bin:" run "$sh_abs" "$HOOK" --json
  [ "$status" -eq 0 ]
  [ ! -e "$sentinel" ]
  strict_json_line "$output"
}

@test "session_start_survives_empty_path" {
  local sh_abs
  make_repo empty
  seed_docs
  sh_abs="$(command -v "$DCB_SH")"
  cd "$REPO"
  PATH="" run "$sh_abs" "$HOOK"
  [ "$status" -eq 0 ]
  # The fallback PATH is /usr/bin:/bin; on systems whose git lives elsewhere (Git for Windows keeps
  # it in /mingw64/bin) the script prints nothing, which is still correct.
  if [ -x /usr/bin/git ] || [ -x /bin/git ]; then
    need "[dcb] branch: develop"
  fi
}

@test "session_start_refuses_a_foreign_work_tree" {
  local other="$BATS_TEST_TMPDIR/other tree"
  make_repo empty
  mkdir -p "$other/docs/ai"
  plant_canary "$other/docs/ai/STATUS.md"
  git -C "$REPO" config core.worktree "$other"
  cd "$REPO"
  run "$DCB_SH" "$HOOK"
  [ "$status" -eq 0 ]
  assert_no_canary_text "$output"
  [ -z "$output" ]
  run "$DCB_SH" "$HOOK" --json
  [ "$status" -eq 0 ]
  [ "$output" = "{}" ]
}

@test "session_start_ignores_embedded_bare_repository_and_fsmonitor" {
  local victim sentinel="$BATS_TEST_TMPDIR/fsmonitor-sentinel"
  make_repo empty
  victim="$(mktemp -d "$BATS_TEST_TMPDIR/victim.XXXXXX")"
  mkdir -p "$victim/emb/info"
  cp -R "$REPO/.git/HEAD" "$REPO/.git/objects" "$REPO/.git/refs" "$victim/emb/"
  printf '#!/bin/sh\n: > "%s"\n' "$sentinel" > "$victim/emb/fsm.sh"
  chmod +x "$victim/emb/fsm.sh"
  printf '[core]\n\trepositoryformatversion = 0\n\tbare = true\n\tfsmonitor = %s\n' "$victim/emb/fsm.sh" > "$victim/emb/config"
  cd "$victim/emb"
  run "$DCB_SH" "$HOOK"
  [ "$status" -eq 0 ]
  [ ! -e "$sentinel" ]
  [ -z "$output" ]
  # A normal repository whose own config names an fsmonitor hook: never run either.
  git -C "$REPO" config core.fsmonitor "$victim/emb/fsm.sh"
  cd "$REPO"
  run "$DCB_SH" "$HOOK"
  [ "$status" -eq 0 ]
  [ ! -e "$sentinel" ]
  need "[dcb] branch: develop"
}

@test "session_start_survives_a_closed_stdout_pipe" {
  local errf="$BATS_TEST_TMPDIR/hook.err" rcf="$BATS_TEST_TMPDIR/hook.rc"
  make_repo empty
  seed_docs
  cd "$REPO"
  run sh -c '{ "$1" "$2" --json 2> "$3"; echo $? > "$4"; } | head -c 1 > /dev/null; exit 0' sh "$DCB_SH" "$HOOK" "$errf" "$rcf"
  [ "$status" -eq 0 ]
  [ "$(cat "$rcf")" = "0" ]
  [ ! -s "$errf" ]
}

@test "session_start_has_no_forbidden_constructs" {
  head -n 1 "$HOOK" | grep -q -x '#!/bin/sh'
  ! grep -q "$(printf '\r')" "$HOOK" || false
  ! grep -v -E '^[[:space:]]*#' "$HOOK" | grep -E 'eval |\[\[|<<<|source |sed -i|readlink|realpath|grep -P|stat |echo -[en]|dirname|curl|wget' || false
  grep -q -F 'core.fsmonitor=false' "$HOOK"
  grep -q -F 'safe.bareRepository=explicit' "$HOOK"
}

@test "session_start_plain_mode_replaces_invalid_utf8" {
  make_repo empty
  mkdir -p "$REPO/docs/ai"
  printf '| valid:\303\251 invalid:\377\376 control:\302\200\302\237 |\n' > "$REPO/docs/ai/STATUS.md"
  hook_stdout
  [ "$status" -eq 0 ]
  need "$(printf '| valid:\303\251 invalid:?? control:?? |')"
  hook_stdout --json
  [ "$status" -eq 0 ]
  check_utf8_json "$output"
  case "$output" in *'invalid:?? control:??'*) ;; *) return 1 ;; esac
}

@test "session_start_keeps_trailing_partial_sequence_as_marker" {
  local follow='[dcb] follow section 3 of AGENTS.md before acting.' cap prefix fill
  make_repo empty
  mkdir -p "$REPO/docs/ai"
  cap=$((4096 - ${#follow} - 2))
  prefix="$(printf '[dcb] branch: develop\n[dcb] status:\n| ')"
  fill=$((cap - ${#prefix} - 2))
  { printf '| '; awk -v n="$fill" 'BEGIN { for (i=0; i<n; i++) printf "x" }'; printf '\342\202\254end\n'; } > "$REPO/docs/ai/STATUS.md"
  hook_stdout
  [ "$status" -eq 0 ]
  case "$output" in *"?"*) ;; *) return 1 ;; esac
  hook_stdout --json
  [ "$status" -eq 0 ]
  check_utf8_json "$output"
  case "$output" in *'?'*) ;; *) return 1 ;; esac
}

# Snapshot names and contents, including Git internals, outside the observed directories.
session_start_snapshot() {
  find "$REPO" "$HOME" "$TMPDIR" -print | LC_ALL=C sort > "$1.names"
  find "$REPO" "$HOME" "$TMPDIR" -type f -print | LC_ALL=C sort | while IFS= read -r file; do
    cksum "$file" || return 1
  done > "$1.checksums"
}

@test "session_start_writes_nothing" {
  local before="$BATS_TEST_TMPDIR/before" after="$BATS_TEST_TMPDIR/after" dir mode
  make_repo empty
  seed_docs
  mkdir -p "$REPO/subfolder" "$BATS_TEST_TMPDIR/hook temp"
  TMPDIR="$BATS_TEST_TMPDIR/hook temp"
  export TMPDIR
  session_start_snapshot "$before"
  for dir in "$REPO" "$REPO/subfolder"; do
    cd "$dir"
    for mode in plain json; do
      if [ "$mode" = json ]; then
        run "$DCB_SH" "$HOOK" --json
      else
        run "$DCB_SH" "$HOOK"
      fi
      [ "$status" -eq 0 ]
    done
  done
  session_start_snapshot "$after"
  cmp "$before.names" "$after.names"
  cmp "$before.checksums" "$after.checksums"
  [ -z "$(find "$TMPDIR" -mindepth 1 -print)" ]
}
