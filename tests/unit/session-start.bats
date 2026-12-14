#!/usr/bin/env bats
# Unit tests for skills/dcb-ai-setup/templates/common/session-start.sh (the static hook script).
# The script runs under the shell under test ($DCB_SH). Every repository lives under
# $BATS_TEST_TMPDIR (make_repo); nothing else is written.

load ../helpers/common
bats_require_minimum_version 1.5.0

HOOK="$SKILL_DIR/templates/common/session-start.sh"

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
  need '[dcb] follow "Every session" in AGENTS.md.'
  # The section stops at the next heading.
  lack_re 'Open questions|^none$'
}

@test "session_start_without_docs_exits_zero" {
  make_repo empty
  hook
  [ "$status" -eq 0 ]
  need "[dcb] branch: develop"
  need '[dcb] follow "Every session" in AGENTS.md.'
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

@test "session_start_output_capped_4kb" {
  local i
  make_repo empty
  seed_docs
  i=0
  while [ "$i" -lt 200 ]; do
    printf '| row-%s | in-progress | 2026-01-01 | %s | docs/ai/work/x.md |\n' "$i" \
      "0123456789012345678901234567890123456789" >> "$REPO/docs/ai/STATUS.md"
    i=$((i + 1))
  done
  [ "$(wc -c < "$REPO/docs/ai/STATUS.md" | tr -d ' ')" -gt 10000 ]
  cd "$REPO"
  "$DCB_SH" "$HOOK" > "$BATS_TEST_TMPDIR/out.txt"
  [ "$(wc -c < "$BATS_TEST_TMPDIR/out.txt" | tr -d ' ')" -le 4096 ]
  "$DCB_SH" "$HOOK" --json > "$BATS_TEST_TMPDIR/out.json"
  strict_json_line "$(cat "$BATS_TEST_TMPDIR/out.json")"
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
  ! printf '%s\n' "$paths" | grep -v -E '^docs/ai(/|$)'
  ! grep -v -E '^[[:space:]]*#' "$HOOK" | grep -E '(cat|awk|sed|grep|head|tail|read|<)[^|]*(AGENTS|README|\.env|\.\./)'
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
  need '[dcb] follow "Every session" in AGENTS.md.'
}

@test "session_start_json_mode" {
  local want
  make_repo empty
  seed_docs
  # A quote, a backslash, a tab and control bytes in STATUS.md must come out as valid JSON.
  printf '| q"uote | back\\slash | tab\there | ctl\001\037x | f |\n' >> "$REPO/docs/ai/STATUS.md"
  hook_stdout --json
  [ "$status" -eq 0 ]
  strict_json_line "$output"
  case "$output" in *'\u0001'*) ;; *) return 1 ;; esac
  case "$output" in *'\u001f'*) ;; *) return 1 ;; esac
  case "$output" in *'\t'*) ;; *) return 1 ;; esac
  if command -v jq > /dev/null 2>&1; then
    printf '%s\n' "$output" | jq -e .additional_context > /dev/null
    want="$(printf '%s\n' "$output" | jq -r .additional_context)"
    case "$want" in *'[dcb] branch: develop'*) ;; *) return 1 ;; esac
    case "$want" in *'| q"uote | back\slash | tab'*) ;; *) return 1 ;; esac
    case "$want" in *'[dcb] next step: Run the migration dry run'*) ;; *) return 1 ;; esac
  fi
}

@test "session_start_json_truncation_keeps_valid_escapes" {
  local i
  make_repo empty
  seed_docs
  i=0
  while [ "$i" -lt 300 ]; do
    printf '| "%s" | back\\\\slash\\ | f |\n' "$i" >> "$REPO/docs/ai/STATUS.md"
    i=$((i + 1))
  done
  hook_stdout --json
  [ "$status" -eq 0 ]
  strict_json_line "$output"
  if command -v jq > /dev/null 2>&1; then
    printf '%s\n' "$output" | jq -e .additional_context > /dev/null
  fi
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
  need "[dcb] branch: develop"
}

@test "session_start_has_no_forbidden_constructs" {
  head -n 1 "$HOOK" | grep -q -x '#!/bin/sh'
  ! grep -q "$(printf '\r')" "$HOOK"
  ! grep -v -E '^[[:space:]]*#' "$HOOK" | grep -E 'eval |\[\[|<<<|source |sed -i|readlink|realpath|grep -P|stat |echo -[en]|dirname|curl|wget'
  grep -q -F 'core.fsmonitor=false' "$HOOK"
  grep -q -F 'safe.bareRepository=explicit' "$HOOK"
}
