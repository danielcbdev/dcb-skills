#!/usr/bin/env bats
# Unit tests for skills/dcb-ai-setup/scripts/lib/common.sh (escaping, path safety, helpers).
# Functions run in the shell under test ($DCB_SH: sh, dash, bash...).

load ../helpers/common

LIB="$SKILL_DIR/scripts/lib/common.sh"

# call <function> [args...]: source the library in the shell under test and run one function.
call() {
  run "$DCB_SH" -c '. "$1"; shift; "$@"' sh "$LIB" "$@"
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
  ln -s /tmp "$REPO/docs" || skip "ln -s not permitted on this system"
  call dcb_is_safe_path "$REPO" 'docs/ai/x'
  [ "$status" -eq 1 ]
}

@test "safe_path_rejects_symlink_final" {
  make_repo empty
  ln -s /tmp "$REPO/link" || skip "ln -s not permitted on this system"
  call dcb_is_safe_path "$REPO" 'link'
  [ "$status" -eq 1 ]
}

@test "safe_path_allows_symlinked_root" {
  make_repo empty
  ln -s "$REPO" "$BATS_TEST_TMPDIR/rootlink" || skip "ln -s not permitted on this system"
  call dcb_is_safe_path "$BATS_TEST_TMPDIR/rootlink" 'docs/ai/x'
  [ "$status" -eq 0 ]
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
