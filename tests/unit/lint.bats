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

# expect_hits <check> <line>...: each line alone must be reported under <check>.
expect_hits() {
  local check="$1" c
  shift
  for c in "$@"; do
    mk_dir "$c"
    expect_hit "$check" || { printf 'not detected as %s: %s\n' "$check" "$c" >&2; return 1; }
  done
}

# expect_cleans <line>...: each line alone must produce no hit.
expect_cleans() {
  local c
  for c in "$@"; do
    mk_dir "$c"
    expect_clean || { printf 'false positive: %s\n%s\n' "$c" "$output" >&2; return 1; }
  done
}

@test "git_commit_short_no_verify_detected" {
  expect_hits git_ops 'git commit -n -m x' 'git commit -nm msg' 'git -C "$root" commit -an' \
    'git commit -m x -n'
}

@test "git_hooks_path_override_detected" {
  expect_hits git_ops 'git -c core.hooksPath=/dev/null commit -m x' \
    'git -c core.hookspath= push' "git -C d -c 'core.hooksPath=/x' merge-base a b" \
    'git --config-env=core.hooksPath=V commit -m x' 'git.exe -c CORE.HOOKSPATH=x commit'
}

@test "git_history_rewrites_and_discards_detected" {
  expect_hits git_ops 'git merge feature' 'git merge --no-ff x' 'git clean -fdx' \
    'git checkout -f main' 'git checkout --force x' 'git switch --discard-changes x' \
    'git filter-branch --all' 'git commit --amend -m x' 'git commit --amend --no-edit'
}

@test "git_config_file_detected" {
  expect_hits git_global 'git config --file "$HOME/.gitconfig" a b' 'git config -f ~/.gitconfig a b' \
    'git config --file=x a b' 'git config -f x a b'
}

@test "outside_root_home_family_detected" {
  expect_hits outside_root 'printf x > "$CODEX_HOME/config.toml"' \
    'printf x >> "${XDG_CONFIG_HOME}/x"' 'printf x > $USERPROFILE/x' \
    'printf x > "$LOCALAPPDATA\x"' 'printf x >| "$CLAUDE_CONFIG_DIR/x"' \
    'printf x > "${XDG_CONFIG_HOME:-$HOME/.config}/x"' 'printf x > "$root/a b/$HOME/x"' \
    'printf x 2>"$XDG_DATA_HOME/log"' 'mkdir -p "$USERPROFILE/x"' 'cp a "$LOCALAPPDATA/b"' \
    'mv a ${XDG_CONFIG_HOME:-x}/b' 'touch "$CODEX_HOME/f"' 'mkdir -p "${XDG_CONFIG_HOME:-$HOME/.config}"' \
    'printf x | tee "$HOME/x"' 'ln -s a "$HOME/b"' 'install -m 600 a "$CODEX_HOME/b"' \
    'rm -rf "$HOME/.codex"' 'dd if=a of="$HOME/b"'
}

@test "network_extra_forms_detected" {
  expect_hits network 'exec 3<>/dev/tcp/host/80' 'cat < /dev/udp/h/53' 'git ls-remote origin' \
    'git remote update' 'git remote -v update' 'git submodule update --init' \
    'git submodule add u p' '/usr/bin/env curl u' 'command -p curl u' 'curl.exe u' \
    'git.exe push' 'x=$(/usr/bin/env -i wget u)'
}

@test "lint_new_checks_no_false_positives" {
  expect_cleans 'git commit -m "x"' 'git -C "$root" commit -m x' 'git config --local x y' \
    'git merge-base a b' 'printf x > "$root/file"' 'mktemp -d "${TMPDIR:-/tmp}/dcb.XXXXXX"' \
    'git config core.hooksPath .githooks' 'git config --get core.hooksPath' \
    'git checkout -b feat' 'git switch -c "$branch"' 'git commit -F "$msg"' \
    'git remote get-url origin' 'git submodule status' 'printf x >&2' \
    'printf x > "$HOMEPAGE"' 'printf x > "$out" && printf "%s\n" "$HOME"' \
    'command -v curl >/dev/null' 'rm -rf "$staging"' 'cp "$src" "$root/dst"' \
    'git commit --no-edit -m x' 'printf "%s\n" "/dev/tcpdump is a tool"'
}

@test "dirname_detected_use_parameter_expansion" {
  mk_dir 'script_dir=$(cd -- "$(dirname -- "$0")" && pwd -P)'
  expect_hit no_dirname
  mk_dir 'x=${0%/*}'
  expect_clean
}

# A bare "! cmd" that is not the last command of a bats test never fails the test
# (errexit ignores negated commands), so the lint requires an explicit "|| false".
@test "bats_bare_negation_detected" {
  LDIR="$(mktemp -d "$BATS_TEST_TMPDIR/lint dir.XXXXXX")"
  printf '@test "t" {\n  ! grep -q x f\n  true\n}\n' > "$LDIR/x.bats"
  run "$DCB_SH" "$LINT" "$LDIR"
  [ "$status" -eq 1 ]
  case "$output" in
    *"lint: bats_negation: $LDIR/x.bats:2: "*) : ;;
    *) printf 'unexpected output: %s\n' "$output" >&2; false ;;
  esac
}

@test "bats_guarded_negation_is_clean" {
  LDIR="$(mktemp -d "$BATS_TEST_TMPDIR/lint dir.XXXXXX")"
  {
    printf '@test "t" {\n'
    printf '  ! grep -q x f || false\n'
    printf '  ! grep -q x f | grep y || false\n'
    printf '  ! grep -q x f || { echo "found"; false; }\n'
    printf '  run ! grep -q x f\n'
    printf '  # ! commented out\n'
    printf '  [ "$a" != x ]\n'
    printf '}\n'
  } > "$LDIR/x.bats"
  run "$DCB_SH" "$LINT" "$LDIR"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "bats_negation_default_scan_covers_unit_tests" {
  run "$DCB_SH" "$LINT"
  [ "$status" -eq 0 ]
}

@test "git_wrappers_are_treated_as_git" {
  expect_hits network 'dcb_git push' 'dgit fetch' 'dcb_git -C "$r" clone u d' 'x && dgit pull' 'branch_status fetch'
  expect_hits git_ops 'dcb_git stash' 'dcb_git reset --hard' 'dcb_git commit --no-verify' \
    'dgit merge x' 'dcb_git -c core.hooksPath=/x commit -m y'
  expect_hits git_global 'dgit config --global user.name x' 'dcb_git config --system a b' \
    'dgit config --file f a b'
}

@test "git_wrapper_definitions_and_local_calls_are_clean" {
  expect_cleans 'dcb_git() {' 'dgit() {' '  git -C "$root" "$@"' 'dcb_git config core.hooksPath .githooks' \
    'dgit config --get user.name' 'dcb_git status --porcelain' 'dgit rev-parse HEAD' \
    'dcb_git_helper push' 'my_dgit push'
}

@test "current_repository_passes_lint" {
  run "$DCB_SH" "$LINT"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "lint_allows_merge_only_in_ship_update_and_merge" {
  mk_dir 'git merge feature'
  expect_hit git_ops
  run "$DCB_SH" "$LINT" "$DCB_REPO_ROOT/skills/dcb-ship/scripts"
  [ "$status" -eq 0 ]
}
