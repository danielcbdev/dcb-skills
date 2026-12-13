#!/usr/bin/env bats
# Tests for tests/lint.sh: the security gate for skill scripts.
# Avoid non-final [[ ... ]] here: bash 3.2 ignores errexit for it.

load ../helpers/common

LINT="$BATS_TEST_DIRNAME/../lint.sh"

# mk_dir <content>: temp dir (path has a space) with one x.sh holding <content>.
mk_dir() {
  LDIR="$(mktemp -d "$BATS_TEST_TMPDIR/lint dir.XXXXXX")" || return 1
  printf '%s\n' "$1" > "$LDIR/x.sh"
}

# expect_hit <check>: lint of $LDIR must exit 1 and name the check and file:line.
expect_hit() {
  run "$DCB_SH" "$LINT" "$LDIR"
  [ "$status" -eq 1 ]
  case "$output" in
    *"lint: $1: $LDIR/x.sh:1: "*) : ;;
    *) printf 'unexpected output: %s\n' "$output" >&2; false ;;
  esac
}

expect_clean() {
  run "$DCB_SH" "$LINT" "$LDIR"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "scripts_have_no_network_tools" {
  mk_dir 'curl https://x'
  expect_hit network
}

@test "network_tools_detected_after_separators" {
  mk_dir 'a=1; wget http://x'
  expect_hit network
  mk_dir 'true && ssh host'
  expect_hit network
  mk_dir 'x | nc host 80'
  expect_hit network
  mk_dir 'y=$(curl -s u)'
  expect_hit network
  mk_dir 'if t; then scp a b; fi'
  expect_hit network
}

@test "network_git_subcommands_detected" {
  mk_dir 'git clone u d'
  expect_hit network
  mk_dir 'git push origin x'
  expect_hit network
}

@test "scripts_have_no_eval" {
  mk_dir 'eval "$x"'
  expect_hit eval
}

@test "scripts_have_no_forbidden_git_ops" {
  mk_dir 'git stash'
  expect_hit git_ops
  mk_dir 'git commit --no-verify -m x'
  expect_hit git_ops
  mk_dir 'git reset --hard'
  expect_hit git_ops
  mk_dir 'git rebase main'
  expect_hit git_ops
}

@test "no_git_config_global" {
  mk_dir 'git config --global a b'
  expect_hit git_global
  mk_dir 'git config --system a b'
  expect_hit git_global
}

@test "no_nonportable_utils" {
  mk_dir 'sed -i s/a/b/ f'
  expect_hit nonportable
}

@test "nonportable_constructs_detected" {
  for c in 'readlink -f x' 'realpath x' 'grep -P x' 'stat f' 'echo -e x' \
    'echo -n x' '[[ -n x ]]' 'source f' 'cat <<< x' "x=\$'a'" \
    'find . -print0'; do
    mk_dir "$c"
    expect_hit nonportable
  done
}

@test "no_script_writes_outside_root" {
  mk_dir 'printf x > "$HOME/f"'
  expect_hit outside_root
}

@test "outside_root_variants_detected" {
  for c in 'printf x >> ${HOME}/f' 'mkdir -p ~/d' 'cp a "$HOME/b"' \
    'mv a $APPDATA/b' 'touch ~/f'; do
    mk_dir "$c"
    expect_hit outside_root
  done
}

@test "lint_clean_dir_passes" {
  mk_dir 'printf "%s\n" ok
d="$(mktemp -d "${TMPDIR:-/tmp}/x.XXXXXX")"
git status --porcelain'
  expect_clean
}

@test "lint_ignores_comments_and_substrings" {
  mk_dir '# curl https://x
    # eval "$x"
evaluate_x() {
  printf "%s\n" resetting ssh://host
}'
  expect_clean
}

@test "lint_keeps_real_line_numbers_after_comments" {
  mk_dir '# comment
# comment
eval "$x"'
  run "$DCB_SH" "$LINT" "$LDIR"
  [ "$status" -eq 1 ]
  case "$output" in
    *"lint: eval: $LDIR/x.sh:3: eval \"\$x\""*) : ;;
    *) printf 'unexpected output: %s\n' "$output" >&2; false ;;
  esac
}

@test "lint_reports_all_checks_not_just_first" {
  mk_dir 'curl u
eval x
git stash'
  run "$DCB_SH" "$LINT" "$LDIR"
  [ "$status" -eq 1 ]
  case "$output" in *"lint: network:"*) : ;; *) false ;; esac
  case "$output" in *"lint: eval:"*) : ;; *) false ;; esac
  case "$output" in *"lint: git_ops:"*) : ;; *) false ;; esac
}

@test "lint_scans_extensionless_files_under_githooks" {
  LDIR="$(mktemp -d "$BATS_TEST_TMPDIR/lint dir.XXXXXX")"
  mkdir -p "$LDIR/githooks"
  printf '%s\n' 'curl u' > "$LDIR/githooks/pre-commit"
  run "$DCB_SH" "$LINT" "$LDIR"
  [ "$status" -eq 1 ]
  case "$output" in *"githooks/pre-commit:1:"*) : ;; *) false ;; esac
}

@test "lint_never_scans_data_files" {
  LDIR="$(mktemp -d "$BATS_TEST_TMPDIR/lint dir.XXXXXX")"
  printf '%s\n' 'git push --force' > "$LDIR/cmds.txt"
  expect_clean
}

@test "lint_missing_explicit_dir_is_usage_error" {
  run "$DCB_SH" "$LINT" "$BATS_TEST_TMPDIR/does-not-exist"
  [ "$status" -eq 2 ]
  case "$output" in
    *"lint: no such directory: $BATS_TEST_TMPDIR/does-not-exist"*) : ;;
    *) false ;;
  esac
}

@test "network_detected_in_wider_command_positions" {
  for c in 'if curl -fsS u; then :; fi' 'while ! wget u; do :; done' \
    'case $x in a) curl u ;; esac' 'time curl u' '/usr/bin/curl u' \
    'FOO=1 curl u' 'A=1 B=2 curl u' 'nohup ssh h' 'timeout 5 nc h 80' \
    'env X=1 scp a b' 'exec rsync a b' './curl u' 'x || curl u' \
    'elif wget u; then :' 'command curl u' 'nice -n 5 curl u' \
    'env -i curl u' 'timeout -s KILL 5 curl u'; do
    mk_dir "$c"
    expect_hit network
  done
}

@test "git_network_and_ops_detected_with_paths_and_options" {
  mk_dir '/usr/bin/git push --force'
  expect_hit network
  mk_dir './git fetch'
  expect_hit network
  mk_dir 'git -C d push'
  expect_hit network
  mk_dir 'git -c k=v push'
  expect_hit network
  mk_dir 'git --no-pager stash'
  expect_hit git_ops
  mk_dir 'true && git commit --no-verify'
  expect_hit git_ops
  mk_dir '/usr/bin/git config --global a b'
  expect_hit git_global
}

@test "stat_and_source_detected_in_conditions" {
  mk_dir 'if stat f; then :; fi'
  expect_hit nonportable
  mk_dir 'if source f; then :; fi'
  expect_hit nonportable
}

@test "sed_in_place_detected_with_any_option_order" {
  mk_dir 'sed -e s/a/b/ -i f'
  expect_hit nonportable
  mk_dir "sed 's/a/b/' -i f"
  expect_hit nonportable
  mk_dir 'sed -n -i.bak p f'
  expect_hit nonportable
  mk_dir 'sed s/a/b/ --in-place f'
  expect_hit nonportable
}

@test "redirect_without_space_to_home_detected" {
  mk_dir 'printf x >>"$HOME/x"'
  expect_hit outside_root
  mk_dir 'printf x >"${HOME}/x"'
  expect_hit outside_root
}

@test "lint_no_false_positives_on_lookalikes" {
  mk_dir 'git config --local x y
statement=1
printf "%s\n" statement sourced
sed -n p f | grep -i x
case "$url" in ssh://*) host=${url#ssh://} ;; esac
printf "%s\n" "see ssh://host and curl docs"
command -v curl >/dev/null
command -V ssh
if command -v wget >/dev/null 2>&1; then :; fi
wget_helper() { :; }
x=$(printf nc_x)'
  expect_clean
}

@test "lint_default_dirs_resolve_relative_to_script_not_cwd" {
  LAY="$(mktemp -d "$BATS_TEST_TMPDIR/layout dir.XXXXXX")"
  mkdir -p "$LAY/tests" "$LAY/skills/s/scripts" "$LAY/skills/s/templates/common"
  cp "$LINT" "$LAY/tests/lint.sh"
  printf '%s\n' 'eval "$x"' > "$LAY/skills/s/scripts/a.sh"
  cd /
  run "$DCB_SH" "$LAY/tests/lint.sh"
  [ "$status" -eq 1 ]
  case "$output" in *"lint: eval: "*"/skills/s/scripts/a.sh:1: "*) : ;; *) false ;; esac
  printf '%s\n' 'git push' > "$LAY/skills/s/templates/common/b.sh"
  run "$DCB_SH" "$LAY/tests/lint.sh"
  case "$output" in *"lint: network: "*"/templates/common/b.sh:1: "*) : ;; *) false ;; esac
  cd "$LAY/tests"
  run "$DCB_SH" lint.sh
  [ "$status" -eq 1 ]
}

@test "lint_default_dirs_missing_is_ok" {
  LAY="$(mktemp -d "$BATS_TEST_TMPDIR/layout dir.XXXXXX")"
  mkdir -p "$LAY/tests"
  cp "$LINT" "$LAY/tests/lint.sh"
  run "$DCB_SH" "$LAY/tests/lint.sh"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}
