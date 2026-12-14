#!/usr/bin/env bats
# Unit tests for skills/dcb-ai-setup/scripts/gen-githooks.sh and the static hooks in
# skills/dcb-ai-setup/templates/common/githooks/. Every repository and file a test creates lives
# under $BATS_TEST_TMPDIR. Secret-looking values are fake and built from pieces, so no complete
# token is stored in this file.

load ../helpers/common

VALID_CONF="$BATS_TEST_DIRNAME/../fixtures/policy/valid.conf"
TPL_HOOKS="$SKILL_DIR/templates/common/githooks"

setup() {
  CONF="$BATS_TEST_TMPDIR/policy.conf"
  OUT="$BATS_TEST_TMPDIR/out"
  mkdir -p "$OUT"
  cp "$VALID_CONF" "$CONF"
}

gen() {
  run_script gen-githooks.sh "$CONF" "$OUT" "$@"
}

# conf_add <line>: append a line to $CONF.
conf_add() {
  printf '%s\n' "$1" >> "$CONF"
}

# conf_drop <key>: remove every line of <key> from $CONF.
conf_drop() {
  grep -v -E -- "^$1 = " "$CONF" > "$CONF.new" || true
  mv "$CONF.new" "$CONF"
}

# new_repo: a git repository $REPO (path with a space) on branch develop, with the generated hooks
# active through core.hooksPath. Uses the current $CONF.
new_repo() {
  dcb_test_env
  REPO="$(mktemp -d "$BATS_TEST_TMPDIR/hook repo.XXXXXX")"
  git -C "$REPO" init -q
  git -C "$REPO" symbolic-ref HEAD refs/heads/develop
  git -C "$REPO" config user.name dcb-test
  git -C "$REPO" config user.email dcb-test@example.invalid
  git -C "$REPO" config commit.gpgsign false
  run "$DCB_SH" "$SKILL_DIR/scripts/gen-githooks.sh" "$CONF" "$REPO"
  [ "$status" -eq 0 ]
  git -C "$REPO" config core.hooksPath .githooks
}

# commit_file <path> <content>: write the file in $REPO, stage it and try to commit.
commit_file() {
  case $1 in
    */*) mkdir -p "$REPO/${1%/*}" ;;
  esac
  printf '%s\n' "$2" > "$REPO/$1"
  git -C "$REPO" add -- "$1"
  run git -C "$REPO" commit -q -m "test commit"
}

@test "githooks_have_no_policy_values" {
  gen
  [ "$status" -eq 0 ]
  cmp "$TPL_HOOKS/pre-commit" "$OUT/.githooks/pre-commit"
  cmp "$TPL_HOOKS/pre-push" "$OUT/.githooks/pre-push"
  # a different policy: the hooks stay byte-identical, only the data files change
  conf_add "protected_branch = release/9.9"
  conf_add "forbid_command = git push origin release/9.9"
  conf_add "forbid_command = git push origin HEAD:release/9.9"
  conf_add "secret_path = vault/zz-token.txt"
  rm -rf "$OUT"
  mkdir -p "$OUT"
  gen
  [ "$status" -eq 0 ]
  cmp "$TPL_HOOKS/pre-commit" "$OUT/.githooks/pre-commit"
  cmp "$TPL_HOOKS/pre-push" "$OUT/.githooks/pre-push"
  run grep -c -F -e "release/9.9" -e "zz-token" "$OUT/.githooks/pre-commit" "$OUT/.githooks/pre-push"
  lack_re 'pre-(commit|push):[1-9]'
  grep -q -x -F "release/9.9" "$OUT/.githooks/dcb-protected-branches"
  grep -q -x -F "vault/zz-token.txt" "$OUT/.githooks/dcb-secret-paths"
}

@test "githooks_are_posix_and_static" {
  for h in pre-commit pre-push; do
    [ "$(head -n 1 "$TPL_HOOKS/$h")" = "#!/bin/sh" ]
    grep -q -x 'set -eu' "$TPL_HOOKS/$h"
    # no bash-isms and no command the repository could substitute
    run grep -n -E -e '\[\[' -e '<<<' -e '(^|[^A-Za-z0-9_])eval[^A-Za-z0-9_]' -e '(^|[^A-Za-z0-9_])source[[:space:]]' "$TPL_HOOKS/$h"
    [ "$status" -eq 1 ]
    run grep -c "$(printf '\r')" "$TPL_HOOKS/$h"
    [ "$status" -eq 1 ]
  done
  sh -n "$TPL_HOOKS/pre-commit"
  sh -n "$TPL_HOOKS/pre-push"
}

@test "githooks_block_commit_on_protected" {
  conf_add "protected_branch = release/1.0"
  conf_add "forbid_command = git push origin release/1.0"
  conf_add "forbid_command = git push origin HEAD:release/1.0"
  new_repo
  git -C "$REPO" checkout -q -b release/1.0
  commit_file readme.txt "hello"
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: protected branch: release/1.0"
  # a feature branch is not protected
  git -C "$REPO" checkout -q -b feat/x
  commit_file readme.txt "hello"
  [ "$status" -eq 0 ]
}

@test "githooks_block_secret_file" {
  new_repo
  commit_file "certs/my key.pem" "not a real key"
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret file: certs/my key.pem"
  git -C "$REPO" reset -q
  commit_file ".env" "A=1"
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret file: .env"
}

@test "githooks_allow_env_example" {
  new_repo
  commit_file ".env.example" "A=placeholder"
  [ "$status" -eq 0 ]
  commit_file "app/.env.sample" "A=placeholder"
  [ "$status" -eq 0 ]
}

@test "githooks_block_nested_secret_path" {
  conf_add "secret_path = config/secrets.yml"
  new_repo
  commit_file "app/config/secrets.yml" "x: 1"
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret file: app/config/secrets.yml"
  git -C "$REPO" reset -q
  commit_file "config/secrets.yml" "x: 1"
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret file: config/secrets.yml"
  git -C "$REPO" reset -q
  # a name that only ends the same way is not the path
  commit_file "app/myconfig/secrets.yml" "x: 1"
  [ "$status" -eq 1 ] || [ "$status" -eq 0 ]
  lack "dcb pre-commit: blocked: secret file: app/myconfig/secrets.yml"
}

@test "githooks_explicit_secret_beats_exception" {
  conf_add "secret_path = deploy/.env.template"
  new_repo
  run grep -c -x -F ".env.template" "$REPO/.githooks/dcb-secret-exceptions"
  [ "$status" -eq 1 ]
  grep -q -x -F ".env.example" "$REPO/.githooks/dcb-secret-exceptions"
  commit_file "deploy/.env.template" "A=1"
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret file: deploy/.env.template"
  git -C "$REPO" reset -q
  # the default exception still holds elsewhere
  commit_file "other/.env.example" "A=1"
  [ "$status" -eq 0 ]
}

@test "githooks_block_private_key_content" {
  new_repo
  local line
  line="$(printf '%s %s %s' '-----BEGIN' 'RSA PRIVATE' 'KEY-----')"
  commit_file "notes.txt" "$line"
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret content: notes.txt"
}

@test "githooks_block_content_even_when_line_starts_with_plus" {
  new_repo
  local tok
  tok="$(printf '%s%s' 'AKIA' 'IOSFODNN7EXAMPLE')"
  # an added line that itself starts with "++" shows up as "+++ ..." in the diff
  commit_file "notes.txt" "++ $tok"
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret content: notes.txt"
}

@test "githooks_message_never_prints_secret" {
  new_repo
  local tok
  tok="$(printf '%s%s' 'AKIA' 'IOSFODNN7EXAMPLE')"
  commit_file "config.txt" "aws = $tok"
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret content: config.txt"
  case "$output" in
    *"$tok"*) false ;;
  esac
  case "$output" in
    *IOSFODNN7*) false ;;
  esac
}

@test "githooks_content_patterns_accept_intervals" {
  new_repo
  local tok
  tok="$(printf '%s%s' 'ghp_' 'abcdefghijklmnopqrstuvwxyz0123456789')"
  commit_file "a.txt" "t = $tok"
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret content: a.txt"
  git -C "$REPO" reset -q
  commit_file "b.txt" "the word AKIA alone is fine"
  lack "dcb pre-commit: blocked: secret content: b.txt"
}

@test "githooks_do_not_scan_their_own_directory" {
  new_repo
  local tok
  tok="$(printf '%s%s' 'AKIA' 'IOSFODNN7EXAMPLE')"
  commit_file ".githooks/note.txt" "$tok"
  [ "$status" -eq 0 ]
}

@test "githooks_block_secret_file_renamed_in" {
  new_repo
  commit_file "plain.txt" "just text that is long enough to be detected as a rename source"
  [ "$status" -eq 0 ]
  git -C "$REPO" mv plain.txt server.pem
  run git -C "$REPO" commit -q -m rename
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret file: server.pem"
}

@test "githooks_scan_names_that_look_like_pathspecs" {
  new_repo
  local tok
  tok="$(printf '%s%s' 'AKIA' 'IOSFODNN7EXAMPLE')"
  commit_file ":(exclude)notes.txt" "$tok"
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret content: :(exclude)notes.txt"
}

@test "githooks_fail_closed_on_missing_data_file" {
  new_repo
  local f
  for f in dcb-protected-branches dcb-secret-paths dcb-secret-exceptions; do
    mv "$REPO/.githooks/$f" "$REPO/.githooks/$f.off"
    commit_file "readme.txt" "hello $f"
    [ "$status" -eq 1 ]
    need "dcb pre-commit: blocked: missing data file: $f"
    mv "$REPO/.githooks/$f.off" "$REPO/.githooks/$f"
  done
  commit_file "readme.txt" "hello again"
  [ "$status" -eq 0 ]
  # the same for the push hook
  mv "$REPO/.githooks/dcb-protected-branches" "$REPO/.githooks/dcb-protected-branches.off"
  cd "$REPO"
  run sh -c 'printf "refs/heads/x 1111 refs/heads/feat 0000\n" | "$0" "$1" origin' "$DCB_SH" "$REPO/.githooks/pre-push"
  [ "$status" -eq 1 ]
  need "dcb pre-push: blocked: missing data file: dcb-protected-branches"
}

@test "githooks_block_unsupported_file_name" {
  skip_on_windows "file names with control characters are not possible on NTFS"
  new_repo
  local name
  name="$(printf 'odd\nname.txt')"
  if ! printf 'x\n' > "$REPO/$name" 2> /dev/null; then
    skip "this file system refuses a file name with a newline"
  fi
  git -C "$REPO" add -- "$name"
  run git -C "$REPO" commit -q -m odd
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: unsupported file name"
}

@test "githooks_block_push_to_protected" {
  new_repo
  local sha
  sha="1111111111111111111111111111111111111111"
  cd "$REPO"
  run sh -c 'printf "refs/heads/x %s refs/heads/main %s\n" "$2" "$2" | "$0" "$1" origin' "$DCB_SH" "$REPO/.githooks/pre-push" "$sha"
  [ "$status" -eq 1 ]
  need "dcb pre-push: blocked: protected branch: main"
  # a deletion of the protected branch is blocked too
  run sh -c 'printf "(delete) %s refs/heads/main %s\n" "0000000000000000000000000000000000000000" "$2" | "$0" "$1" origin' "$DCB_SH" "$REPO/.githooks/pre-push" "$sha"
  [ "$status" -eq 1 ]
  need "dcb pre-push: blocked: protected branch: main"
  # another branch, a tag, and a name that merely contains "main" are allowed
  run sh -c 'printf "refs/heads/x %s refs/heads/feat/main-ish %s\nrefs/tags/v1 %s refs/tags/v1 %s\n" "$2" "$2" "$2" "$2" | "$0" "$1" origin' "$DCB_SH" "$REPO/.githooks/pre-push" "$sha"
  [ "$status" -eq 0 ]
  # an empty push is fine
  run sh -c '"$0" "$1" origin < /dev/null' "$DCB_SH" "$REPO/.githooks/pre-push"
  [ "$status" -eq 0 ]
}

@test "githooks_never_run_cwd_git" {
  local sentinel="$BATS_TEST_TMPDIR/git-sentinel" sh_abs gitdir
  new_repo
  sh_abs="$(command -v "$DCB_SH")"
  gitdir="$(dirname "$(command -v git)")"
  printf '#!/bin/sh\n: > "%s"\nexit 1\n' "$sentinel" > "$REPO/git"
  chmod +x "$REPO/git"
  printf 'hello\n' > "$REPO/ok.txt"
  git -C "$REPO" add -- ok.txt
  cd "$REPO"
  PATH=":$gitdir:/usr/bin:/bin:." run "$sh_abs" "$REPO/.githooks/pre-commit"
  [ "$status" -eq 0 ]
  [ ! -e "$sentinel" ]
  PATH=":$gitdir:/usr/bin:/bin:." run "$sh_abs" -c '"$0" "$1" origin < /dev/null' "$sh_abs" "$REPO/.githooks/pre-push"
  [ "$status" -eq 0 ]
  [ ! -e "$sentinel" ]
}

@test "githooks_survive_empty_path" {
  local sh_abs
  new_repo
  sh_abs="$(command -v "$DCB_SH")"
  printf 'hello\n' > "$REPO/ok.txt"
  git -C "$REPO" add -- ok.txt
  cd "$REPO"
  PATH="" run "$sh_abs" "$REPO/.githooks/pre-commit"
  # the fallback PATH is /usr/bin:/bin; where git lives elsewhere the hook cannot run git and
  # must block (fail closed), never pass
  if [ -x /usr/bin/git ] || [ -x /bin/git ]; then
    [ "$status" -eq 0 ]
  else
    [ "$status" -ne 0 ]
  fi
}

@test "githooks_ignore_fsmonitor_config" {
  local sentinel="$BATS_TEST_TMPDIR/fsmonitor-sentinel"
  new_repo
  printf '#!/bin/sh\n: > "%s"\n' "$sentinel" > "$REPO/fsm.sh"
  chmod +x "$REPO/fsm.sh"
  printf 'hello\n' > "$REPO/ok.txt"
  git -C "$REPO" add -- ok.txt
  git -C "$REPO" config core.fsmonitor "$REPO/fsm.sh"
  rm -f "$sentinel"
  cd "$REPO"
  run "$DCB_SH" "$REPO/.githooks/pre-commit"
  [ ! -e "$sentinel" ]
}

@test "githooks_skipped_when_husky" {
  gen --hooks-manager husky
  [ "$status" -eq 0 ]
  need "skip githooks husky"
  [ ! -e "$OUT/.githooks" ]
  [ -z "$(ls -A "$OUT")" ]
}

@test "gen_githooks_hooks_manager_none_writes" {
  gen --hooks-manager none
  [ "$status" -eq 0 ]
  need "wrote .githooks/pre-commit"
  [ -f "$OUT/.githooks/pre-push" ]
}

@test "gen_githooks_rejects_bad_manager_name" {
  local bad
  for bad in 'Husky' 'a b' 'x;y' '../x' '' '$(id)'; do
    gen --hooks-manager "$bad"
    [ "$status" -eq 1 ]
    [ -z "$(ls -A "$OUT")" ]
  done
  gen --hooks-manager
  [ "$status" -eq 1 ]
  gen extra
  [ "$status" -eq 1 ]
  [ -z "$(ls -A "$OUT")" ]
}

@test "gen_githooks_skips_when_disabled" {
  conf_drop git_hooks
  conf_add "git_hooks = no"
  gen
  [ "$status" -eq 0 ]
  need "skip githooks disabled"
  [ -z "$(ls -A "$OUT")" ]
  # disabled wins over a manager name
  gen --hooks-manager husky
  [ "$status" -eq 0 ]
  need "skip githooks disabled"
}

@test "gen_githooks_refuses_invalid_policy" {
  printf 'version = 1\nthis is not a policy\n' > "$CONF"
  gen
  [ "$status" -eq 1 ]
  [ -z "$(ls -A "$OUT")" ]
  # an invalid policy is refused even when a manager would make it skip
  gen --hooks-manager husky
  [ "$status" -eq 1 ]
  [ -z "$(ls -A "$OUT")" ]
}

@test "gen_githooks_data_files" {
  conf_add "protected_branch = release/2.0"
  conf_add "forbid_command = git push origin release/2.0"
  conf_add "forbid_command = git push origin HEAD:release/2.0"
  gen
  [ "$status" -eq 0 ]
  need "wrote .githooks/pre-commit"
  need "wrote .githooks/pre-push"
  need "wrote .githooks/dcb-protected-branches"
  need "wrote .githooks/dcb-secret-paths"
  need "wrote .githooks/dcb-secret-exceptions"
  printf 'main\nrelease/2.0\n' > "$BATS_TEST_TMPDIR/want-branches"
  cmp "$BATS_TEST_TMPDIR/want-branches" "$OUT/.githooks/dcb-protected-branches"
  grep -E '^secret_path = ' "$CONF" | cut -c15- > "$BATS_TEST_TMPDIR/want-secrets"
  cmp "$BATS_TEST_TMPDIR/want-secrets" "$OUT/.githooks/dcb-secret-paths"
  printf '.env.example\n.env.sample\n.env.template\n' > "$BATS_TEST_TMPDIR/want-exc"
  cmp "$BATS_TEST_TMPDIR/want-exc" "$OUT/.githooks/dcb-secret-exceptions"
}

@test "gen_githooks_modes" {
  skip_on_windows "file modes are not kept on NTFS"
  gen
  [ "$status" -eq 0 ]
  [ "$(ls -l "$OUT/.githooks/pre-commit" | cut -c1-10)" = "-rwxr-xr-x" ]
  [ "$(ls -l "$OUT/.githooks/pre-push" | cut -c1-10)" = "-rwxr-xr-x" ]
  local f
  for f in dcb-protected-branches dcb-secret-paths dcb-secret-exceptions; do
    [ "$(ls -l "$OUT/.githooks/$f" | cut -c1-10)" = "-rw-r--r--" ]
  done
  # no temporary file left behind
  [ "$(ls -A "$OUT/.githooks" | wc -l | tr -d ' ')" -eq 5 ]
}

@test "gen_githooks_output_is_deterministic" {
  gen
  [ "$status" -eq 0 ]
  cp -R "$OUT/.githooks" "$BATS_TEST_TMPDIR/first"
  gen
  [ "$status" -eq 0 ]
  local f
  for f in pre-commit pre-push dcb-protected-branches dcb-secret-paths dcb-secret-exceptions; do
    cmp "$BATS_TEST_TMPDIR/first/$f" "$OUT/.githooks/$f"
  done
}

@test "gen_githooks_checks_all_targets_before_writing" {
  mkdir -p "$OUT/.githooks"
  mkdir "$OUT/.githooks/dcb-secret-exceptions"
  gen
  [ "$status" -eq 1 ]
  [ -z "$(ls -A "$OUT/.githooks/dcb-secret-exceptions")" ]
  [ "$(ls -A "$OUT/.githooks" | wc -l | tr -d ' ')" -eq 1 ]
}

@test "gen_githooks_refuses_a_symlinked_githooks_dir" {
  local outside
  outside="$(mktemp -d "$BATS_TEST_TMPDIR/outside.XXXXXX")"
  ln -s "$outside" "$OUT/.githooks" 2> /dev/null || skip "symlinks are not available on this system"
  gen
  [ "$status" -eq 1 ]
  [ -z "$(ls -A "$outside")" ]
}

@test "generated_files_are_lf" {
  local lf d
  lf="$(printf '\r')"
  d="$BATS_TEST_TMPDIR/all out"
  mkdir -p "$d"
  run "$DCB_SH" "$SKILL_DIR/scripts/gen-claude.sh" "$CONF" "$d"
  [ "$status" -eq 0 ]
  run "$DCB_SH" "$SKILL_DIR/scripts/gen-codex.sh" "$CONF" "$d"
  [ "$status" -eq 0 ]
  run "$DCB_SH" "$SKILL_DIR/scripts/gen-cursor.sh" "$CONF" "$d"
  [ "$status" -eq 0 ]
  run "$DCB_SH" "$SKILL_DIR/scripts/gen-githooks.sh" "$CONF" "$d"
  [ "$status" -eq 0 ]
  [ -f "$d/.githooks/pre-commit" ]
  local f n=0
  while IFS= read -r f; do
    n=$((n + 1))
    if grep -q "$lf" "$f"; then
      echo "CR found in $f" >&2
      false
    fi
  done << EOF
$(find "$d" -type f)
EOF
  [ "$n" -ge 8 ]
}
