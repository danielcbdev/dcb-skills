#!/usr/bin/env bats
# Unit tests for skills/dcb-ai-setup/scripts/lib/common.sh (escaping, path safety, helpers).
# Functions run in the shell under test ($DCB_SH: sh, dash, bash...).

load ../helpers/common

LIB="$SKILL_DIR/scripts/lib/common.sh"

# call <function> [args...]: source the library in the shell under test and run one function.
call() {
  run "$DCB_SH" -c '. "$1"; shift; "$@"' sh "$LIB" "$@"
}

# link_target: TARGET = a small dedicated directory to point test symlinks at (never /tmp).
link_target() {
  TARGET="$(mktemp -d "$BATS_TEST_TMPDIR/link target.XXXXXX")"
}

@test "json_escape_quotes_and_backslash" {
  call dcb_json_escape 'a"b\c'
  [ "$status" -eq 0 ]
  [ "$output" = 'a\"b\\c' ]
}

@test "json_escape_control_chars" {
  call dcb_json_escape "$(printf 'a\tb\001c')"
  [ "$status" -eq 0 ]
  case "$output" in
    *'\u0009'*'\u0001'*) ;;
    *) false ;;
  esac
  [ "$output" = 'a\u0009b\u0001c' ]
}

@test "json_escape_del_and_newline" {
  run "$DCB_SH" -c '. "$1"; dcb_json_escape "$(printf "a\177b")"; printf "|"; dcb_json_escape "$(printf "x\ny")"' sh "$LIB"
  [ "$status" -eq 0 ]
  [ "$output" = 'a\u007fb|x\u000ay' ]
}

@test "json_escape_embedded_newline_arg" {
  call dcb_json_escape 'a
b'
  [ "$status" -eq 0 ]
  [ "$output" = 'a\u000ab' ]
}

@test "json_escape_empty" {
  call dcb_json_escape ''
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "json_escape_keeps_utf8" {
  call dcb_json_escape 'ção'
  [ "$status" -eq 0 ]
  [ "$output" = 'ção' ]
}

@test "json_escape_passes_high_bytes" {
  "$DCB_SH" -c '. "$1"; dcb_json_escape "$2"' sh "$LIB" "$(printf 'a\200b\377c')" > "$BATS_TEST_TMPDIR/out"
  [ "$(od -An -tx1 < "$BATS_TEST_TMPDIR/out" | tr -d ' \n')" = '618062ff63' ]
}

@test "json_escape_no_trailing_newline" {
  "$DCB_SH" -c '. "$1"; dcb_json_escape "ab"' sh "$LIB" > "$BATS_TEST_TMPDIR/out"
  [ "$(od -An -c < "$BATS_TEST_TMPDIR/out" | tr -d ' ')" = 'ab' ]
}

@test "toml_and_starlark_escape_match_json" {
  in="$(printf 'a"b\\c\td\001e ção')"
  call dcb_json_escape "$in"
  want="$output"
  call dcb_toml_escape "$in"
  [ "$status" -eq 0 ]
  [ "$output" = "$want" ]
  call dcb_starlark_escape "$in"
  [ "$status" -eq 0 ]
  [ "$output" = "$want" ]
}

@test "md_escape_specials" {
  call dcb_md_escape 'a*b_[x]|`y`'
  [ "$status" -eq 0 ]
  [ "$output" = 'a\*b\_\[x\]\|\`y\`' ]
}

@test "md_escape_angle_brackets" {
  call dcb_md_escape '<b>'
  [ "$output" = '\<b\>' ]
}

@test "md_escape_backslash" {
  call dcb_md_escape 'a\*'
  [ "$status" -eq 0 ]
  [ "$output" = 'a\\\*' ]
}

@test "safe_path_rejects_dotdot" {
  make_repo empty
  call dcb_is_safe_path "$REPO" 'docs/../x'
  [ "$status" -eq 1 ]
  call dcb_is_safe_path "$REPO" '..'
  [ "$status" -eq 1 ]
  call dcb_is_safe_path "$REPO" '../x'
  [ "$status" -eq 1 ]
  call dcb_is_safe_path "$REPO" 'docs/..'
  [ "$status" -eq 1 ]
}

@test "safe_path_accepts_dots_inside_names" {
  make_repo empty
  call dcb_is_safe_path "$REPO" 'docs/a..b/.hidden'
  [ "$status" -eq 0 ]
}

@test "safe_path_rejects_absolute" {
  make_repo empty
  call dcb_is_safe_path "$REPO" '/etc/x'
  [ "$status" -eq 1 ]
  call dcb_is_safe_path "$REPO" 'C:/x'
  [ "$status" -eq 1 ]
}

@test "safe_path_rejects_empty_and_backslash" {
  make_repo empty
  call dcb_is_safe_path "$REPO" ''
  [ "$status" -eq 1 ]
  call dcb_is_safe_path "$REPO" 'docs\x'
  [ "$status" -eq 1 ]
}

@test "safe_path_rejects_symlink_component" {
  make_repo empty
  link_target
  ln -s "$TARGET" "$REPO/docs" || skip "ln -s not permitted on this system"
  [ -L "$REPO/docs" ] || skip "symlinks not supported"
  call dcb_is_safe_path "$REPO" 'docs/ai/x'
  [ "$status" -eq 1 ]
}

@test "safe_path_rejects_symlink_below_real_dir" {
  make_repo empty
  link_target
  mkdir "$REPO/docs"
  ln -s "$TARGET" "$REPO/docs/ai" || skip "ln -s not permitted on this system"
  [ -L "$REPO/docs/ai" ] || skip "symlinks not supported"
  call dcb_is_safe_path "$REPO" 'docs/ai/x'
  [ "$status" -eq 1 ]
  call dcb_is_safe_path "$REPO" 'docs/other/x'
  [ "$status" -eq 0 ]
}

@test "safe_path_rejects_symlink_final" {
  make_repo empty
  link_target
  ln -s "$TARGET" "$REPO/link" || skip "ln -s not permitted on this system"
  [ -L "$REPO/link" ] || skip "symlinks not supported"
  call dcb_is_safe_path "$REPO" 'link'
  [ "$status" -eq 1 ]
}

@test "safe_path_allows_symlinked_root" {
  make_repo empty
  ln -s "$REPO" "$BATS_TEST_TMPDIR/rootlink" || skip "ln -s not permitted on this system"
  [ -L "$BATS_TEST_TMPDIR/rootlink" ] || skip "symlinks not supported"
  call dcb_is_safe_path "$BATS_TEST_TMPDIR/rootlink" 'docs/ai/x'
  [ "$status" -eq 0 ]
}

@test "safe_path_rejects_empty_root" {
  make_repo empty
  call dcb_is_safe_path '' 'docs/x'
  [ "$status" -eq 1 ]
  call dcb_is_safe_path '' 'tmp'
  [ "$status" -eq 1 ]
}

@test "safe_path_rejects_dotgit" {
  make_repo empty
  for rel in '.git' '.git/hooks/x' '.git/config' 'sub/.GIT/config' 'GIT~1/x' 'git~1/x' \
    'new/dir/.Git/x' '.git./hooks/x' '.git /x' '.git::$INDEX_ALLOCATION/x' \
    '.git .:stream/x' 'GIT~1 .:s/x'; do
    call dcb_is_safe_path "$REPO" "$rel"
    [ "$status" -eq 1 ] || { printf 'accepted: %s\n' "$rel" >&2; false; }
  done
  for rel in '.github/workflows/ci.yml' '.gitignore' 'docs/.gitkeep' 'git/x' 'my.git/x'; do
    call dcb_is_safe_path "$REPO" "$rel"
    [ "$status" -eq 0 ] || { printf 'rejected: %s\n' "$rel" >&2; false; }
  done
}

@test "safe_path_rejects_dot_only" {
  make_repo empty
  for rel in '.' './' './/' './.' '...' 'docs/. /x' 'docs/.. /x' 'docs/:x' ':x'; do
    call dcb_is_safe_path "$REPO" "$rel"
    [ "$status" -eq 1 ] || { printf 'accepted: %s\n' "$rel" >&2; false; }
  done
}

@test "safe_path_accepts_dot_prefix_trailing_slash_and_double_slash" {
  make_repo empty
  for rel in './x' 'docs/' 'a//b' 'docs/./x'; do
    call dcb_is_safe_path "$REPO" "$rel"
    [ "$status" -eq 0 ] || { printf 'rejected: %s\n' "$rel" >&2; false; }
  done
}

@test "safe_path_accepts_nested_new_dirs" {
  make_repo empty
  call dcb_is_safe_path "$REPO" 'docs/ai/hooks/x.sh'
  [ "$status" -eq 0 ]
}

@test "slug_from_branch" {
  call dcb_slug 'fix/a b:c'
  [ "$status" -eq 0 ]
  [ "$output" = 'fix--a-b-c' ]
}

@test "slug_keeps_allowed_chars" {
  call dcb_slug 'rel/v1.2_x-y'
  [ "$output" = 'rel--v1.2_x-y' ]
}

@test "slug_non_ascii_is_bytewise" {
  # One "-" per non-ASCII byte: c and a with diacritics are two UTF-8 bytes each.
  call dcb_slug 'feat/ção'
  [ "$status" -eq 0 ]
  [ "$output" = 'feat------o' ]
}

@test "os_detects_windows_from_uname" {
  DCB_UNAME=MINGW64_NT-10.0 call dcb_os
  [ "$output" = 'windows' ]
  DCB_UNAME=Darwin call dcb_os
  [ "$output" = 'macos' ]
  DCB_UNAME=Linux call dcb_os
  [ "$output" = 'linux' ]
  DCB_UNAME=Plan9 call dcb_os
  [ "$output" = 'unknown' ]
}

@test "has_cmd_reports_status" {
  call dcb_has_cmd sh
  [ "$status" -eq 0 ]
  call dcb_has_cmd dcb-no-such-command-xyz
  [ "$status" -eq 1 ]
}

@test "log_writes_to_stderr" {
  run "$DCB_SH" -c '. "$1"; dcb_log warn "hello world" 2>&1 >/dev/null' sh "$LIB"
  [ "$status" -eq 0 ]
  [ "$output" = 'dcb: warn: hello world' ]
}

@test "die_exits_with_code" {
  call dcb_die 'boom' 7
  [ "$status" -eq 7 ]
  [ "$output" = 'dcb: error: boom' ]
  call dcb_die 'boom'
  [ "$status" -eq 1 ]
}

@test "repo_root_returns_toplevel_and_dies_outside" {
  make_repo empty
  call dcb_repo_root "$REPO"
  [ "$status" -eq 0 ]
  [ "$(cd "$output" && pwd -P)" = "$(cd "$REPO" && pwd -P)" ]
  outside="$(mktemp -d "$BATS_TEST_TMPDIR/outside.XXXXXX")"
  GIT_CEILING_DIRECTORIES="$BATS_TEST_TMPDIR" call dcb_repo_root "$outside"
  [ "$status" -ne 0 ]
  case "$output" in
    *'not a git repository'*) ;;
    *) false ;;
  esac
}

@test "repo_root_from_subdirectory_is_the_shells_physical_path" {
  make_repo empty
  mkdir -p "$REPO/sub/dir"
  call dcb_repo_root "$REPO/sub/dir"
  [ "$status" -eq 0 ]
  [ "$output" = "$(cd "$REPO" && pwd -P)" ]
}

@test "tmpdir_creates_dir" {
  call dcb_tmpdir
  [ "$status" -eq 0 ]
  [ -d "$output" ]
  rm -rf "$output"
}

@test "kv_replaces_newlines" {
  call dcb_kv KEY "$(printf 'a\rb')"
  [ "$output" = 'KEY=a?b' ]
  call dcb_kv KEY 'x
y'
  [ "$output" = 'KEY=x?y' ]
  call dcb_kv KEY 'plain value'
  [ "$output" = 'KEY=plain value' ]
}

@test "common_safe_path_drops_relative_entries" {
  local sh_abs
  sh_abs="$(command -v "$DCB_SH")"
  PATH=":.:rel/dir:/usr/bin::/bin:" run "$sh_abs" -c '. "$1"; printf "%s" "$PATH"' sh "$LIB"
  [ "$status" -eq 0 ]
  [ "$output" = "/usr/bin:/bin" ]
}

@test "common_safe_path_empty_falls_back" {
  local sh_abs
  sh_abs="$(command -v "$DCB_SH")"
  PATH="rel:." run "$sh_abs" -c '. "$1"; printf "%s" "$PATH"' sh "$LIB"
  [ "$status" -eq 0 ]
  [ "$output" = "/usr/bin:/bin" ]
}

@test "common_repo_root_refuses_bare_repository" {
  local bare victim
  bare="$(mktemp -d "$BATS_TEST_TMPDIR/bare.XXXXXX")"
  dcb_test_env
  git init -q --bare "$bare"
  call dcb_repo_root "$bare"
  [ "$status" -ne 0 ]
  case "$output" in
    *'not a git repository'*) ;;
    *) false ;;
  esac
  # a bare-looking directory inside a work tree whose config says core.bare=false, worktree=.
  make_repo empty
  victim="$(mktemp -d "$BATS_TEST_TMPDIR/victim.XXXXXX")"
  mkdir -p "$victim/emb"
  cp -R "$REPO/.git/HEAD" "$REPO/.git/objects" "$REPO/.git/refs" "$REPO/.git/index" "$victim/emb/"
  printf '[core]\n\trepositoryformatversion = 0\n\tbare = false\n\tworktree = .\n' > "$victim/emb/config"
  call dcb_repo_root "$victim/emb"
  [ "$status" -ne 0 ]
  case "$output" in
    *'not a git repository'*) ;;
    *) false ;;
  esac
}

@test "common_repo_root_accepts_worktree_and_symlinked_root" {
  local wt
  make_repo empty
  wt="$BATS_TEST_TMPDIR/linked wt"
  git -C "$REPO" worktree add -q "$wt" -b wt-branch
  call dcb_repo_root "$wt"
  [ "$status" -eq 0 ]
  [ "$output" = "$(cd "$wt" && pwd -P)" ]
  ln -s "$REPO" "$BATS_TEST_TMPDIR/rootlink" || skip "symlinks are not available on this system"
  call dcb_repo_root "$BATS_TEST_TMPDIR/rootlink"
  [ "$status" -eq 0 ]
  [ "$output" = "$(cd "$REPO" && pwd -P)" ]
}
