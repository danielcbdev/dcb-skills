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
  if [ "${1:-}" != nohooks ]; then
    git -C "$REPO" config core.hooksPath .githooks
  fi
}

# activate_hooks: switch the hooks on in a repository made with "new_repo nohooks".
activate_hooks() {
  git -C "$REPO" config core.hooksPath .githooks
}

# commit_file <path> <content>: write the file in $REPO, stage it and try to commit.
commit_file() {
  case $1 in
    */*) mkdir -p "$REPO/${1%/*}" ;;
  esac
  printf '%s\n' "$2" > "$REPO/$1"
  git --literal-pathspecs -C "$REPO" add -- "$1"
  run git -C "$REPO" commit -q -m "test commit"
}

@test "githooks_have_no_policy_values" {
  gen
  [ "$status" -eq 0 ]
  cmp "$TPL_HOOKS/pre-commit" "$OUT/.githooks/pre-commit"
  cmp "$TPL_HOOKS/pre-push" "$OUT/.githooks/pre-push"
  cmp "$TPL_HOOKS/pre-merge-commit" "$OUT/.githooks/pre-merge-commit"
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
  cmp "$TPL_HOOKS/pre-merge-commit" "$OUT/.githooks/pre-merge-commit"
  run grep -c -F -e "release/9.9" -e "zz-token" "$OUT/.githooks/pre-commit" "$OUT/.githooks/pre-push"
  lack_re 'pre-(commit|push):[1-9]'
  grep -q -x -F "release/9.9" "$OUT/.githooks/dcb-protected-branches"
  grep -q -x -F "vault/zz-token.txt" "$OUT/.githooks/dcb-secret-paths"
}

@test "githooks_are_posix_and_static" {
  for h in pre-commit pre-push pre-merge-commit; do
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
  sh -n "$TPL_HOOKS/pre-merge-commit"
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
  [ "$status" -eq 0 ]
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
  skip_on_windows "NTFS cannot hold a colon, an asterisk or a parenthesis-led pathspec name"
  new_repo
  local tok n
  tok="$(printf '%s%s' 'AKIA' 'IOSFODNN7EXAMPLE')"
  # ":(glob)zz" as a pathspec would select a file named "zz", ":(exclude)*" would drop everything
  for n in ":(glob)zz" ":(exclude)*"; do
    commit_file "$n" "$tok"
    [ "$status" -eq 1 ]
    need "dcb pre-commit: blocked: secret content: $n"
    git -C "$REPO" reset -q
  done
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

@test "githooks_run_git_with_fsmonitor_off" {
  # the flag is part of the only git wrapper of each hook (git config is never trusted)
  grep -q -F -e '-c core.fsmonitor=false' "$TPL_HOOKS/pre-commit"
  grep -q -F -e '-c core.fsmonitor=false' "$TPL_HOOKS/pre-push"
  grep -q -F -e '--literal-pathspecs' "$TPL_HOOKS/pre-commit"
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
  need "wrote .githooks/pre-merge-commit"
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
  [ "$(ls -A "$OUT/.githooks" | wc -l | tr -d ' ')" -eq 6 ]
  [ "$(ls -l "$OUT/.githooks/pre-merge-commit" | cut -c1-10)" = "-rwxr-xr-x" ]
}

@test "gen_githooks_output_is_deterministic" {
  gen
  [ "$status" -eq 0 ]
  cp -R "$OUT/.githooks" "$BATS_TEST_TMPDIR/first"
  gen
  [ "$status" -eq 0 ]
  local f
  for f in pre-commit pre-push pre-merge-commit dcb-protected-branches dcb-secret-paths dcb-secret-exceptions; do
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

# ---- fix round 1 ----

# tok: a fake AWS-style key built from pieces.
tok() {
  printf '%s%s' 'AKIA' 'IOSFODNN7EXAMPLE'
}

# setup_commit <message>: commit while the hooks are not active yet ("new_repo nohooks"), then
# switch them on.
setup_commit() {
  git -C "$REPO" commit -q -m "$1"
  activate_hooks
}

@test "githooks_block_type_change_content" {
  skip_on_windows "symlinks"
  new_repo nohooks
  ln -s target "$REPO/lnk.txt" 2> /dev/null || skip "symlinks are not available"
  git -C "$REPO" add lnk.txt
  setup_commit link
  printf 'k = %s\n' "$(tok)" > "$BATS_TEST_TMPDIR/regular"
  mv -f "$BATS_TEST_TMPDIR/regular" "$REPO/lnk.txt"
  git -C "$REPO" add lnk.txt
  run git -C "$REPO" commit -q -m typechange
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret content: lnk.txt"
}

@test "githooks_block_type_change_secret_name" {
  skip_on_windows "symlinks"
  new_repo nohooks
  ln -s target "$REPO/srv.pem" 2> /dev/null || skip "symlinks are not available"
  git -C "$REPO" add srv.pem
  setup_commit link
  printf 'plain\n' > "$BATS_TEST_TMPDIR/regular"
  mv -f "$BATS_TEST_TMPDIR/regular" "$REPO/srv.pem"
  git -C "$REPO" add srv.pem
  run git -C "$REPO" commit -q -m typechange
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret file: srv.pem"
}

@test "githooks_block_content_in_files_marked_no_diff" {
  new_repo
  printf '*.txt -diff\n' > "$REPO/.gitattributes"
  printf 'k = %s\n' "$(tok)" > "$REPO/n.txt"
  git -C "$REPO" add .gitattributes n.txt
  run git -C "$REPO" commit -q -m x
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret content: n.txt"
}

@test "githooks_block_content_in_files_marked_binary" {
  new_repo
  printf 'notes.txt binary\n' > "$REPO/.gitattributes"
  printf 'k = %s\n' "$(tok)" > "$REPO/notes.txt"
  git -C "$REPO" add .gitattributes notes.txt
  run git -C "$REPO" commit -q -m x
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret content: notes.txt"
}

@test "githooks_block_content_in_file_with_nul_byte" {
  new_repo
  printf 'k = %s\n\000tail\n' "$(tok)" > "$REPO/blob.dat"
  git -C "$REPO" add blob.dat
  run git -C "$REPO" commit -q -m x
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret content: blob.dat"
}

@test "githooks_block_content_with_external_diff_configured" {
  new_repo
  git -C "$REPO" config diff.external /usr/bin/true
  printf 'k = %s\n' "$(tok)" > "$REPO/n.txt"
  git -C "$REPO" add n.txt
  run git -C "$REPO" commit -q -m x
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret content: n.txt"
}

@test "githooks_block_when_a_tag_has_a_protected_name" {
  new_repo
  commit_file a.txt one
  [ "$status" -eq 0 ]
  git -C "$REPO" checkout -q -b main
  git -C "$REPO" tag main
  commit_file b.txt two
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: protected branch: main"
}

# fake_git_dir <failing-subcommand>: a directory with an absolute-path git that exits 128 for that
# subcommand and runs the real git otherwise. Sets FAKE_DIR.
fake_git_dir() {
  FAKE_DIR="$(mktemp -d "$BATS_TEST_TMPDIR/fake git.XXXXXX")"
  printf '#!/bin/sh\nfor a in "$@"; do\n  if [ "$a" = "%s" ]; then exit 128; fi\ndone\nexec "%s" "$@"\n' "$1" "$(command -v git)" > "$FAKE_DIR/git"
  chmod +x "$FAKE_DIR/git"
}

@test "githooks_block_when_symbolic_ref_fails" {
  local sh_abs
  new_repo
  fake_git_dir symbolic-ref
  sh_abs="$(command -v "$DCB_SH")"
  printf 'hello\n' > "$REPO/ok.txt"
  git -C "$REPO" add ok.txt
  cd "$REPO"
  PATH="$FAKE_DIR:/usr/bin:/bin" run "$sh_abs" "$REPO/.githooks/pre-commit"
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: cannot read the current branch"
}

@test "githooks_allow_detached_head" {
  new_repo
  commit_file a.txt one
  [ "$status" -eq 0 ]
  git -C "$REPO" checkout -q --detach
  commit_file b.txt two
  [ "$status" -eq 0 ]
}

@test "githooks_block_when_protected_list_has_crlf" {
  new_repo
  printf 'develop\r\n' > "$REPO/.githooks/dcb-protected-branches"
  commit_file a.txt one
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: protected branch: develop"
  printf 'main\r\n' > "$REPO/.githooks/dcb-protected-branches"
  cd "$REPO"
  run sh -c 'printf "refs/heads/x 1111 refs/heads/main 0000\n" | "$0" "$1" origin' "$DCB_SH" "$REPO/.githooks/pre-push"
  [ "$status" -eq 1 ]
  need "dcb pre-push: blocked: protected branch: main"
}

@test "githooks_block_when_secret_list_has_crlf" {
  new_repo
  printf '*.pem\r\n.env\r\n' > "$REPO/.githooks/dcb-secret-paths"
  printf '.env.example\r\n' > "$REPO/.githooks/dcb-secret-exceptions"
  commit_file "x.pem" "k"
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret file: x.pem"
  git -C "$REPO" reset -q
  commit_file ".env.example" "k"
  [ "$status" -eq 0 ]
}

@test "githooks_double_star_pattern_matches_root_and_nested" {
  conf_add "secret_path = **/vault.txt"
  new_repo
  commit_file "vault.txt" "k"
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret file: vault.txt"
  git -C "$REPO" reset -q
  commit_file "a/b/vault.txt" "k"
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret file: a/b/vault.txt"
}

@test "githooks_empty_data_files" {
  new_repo
  local f
  for f in dcb-protected-branches dcb-secret-paths; do
    cp "$REPO/.githooks/$f" "$BATS_TEST_TMPDIR/keep"
    : > "$REPO/.githooks/$f"
    commit_file "readme.txt" "hello $f"
    [ "$status" -eq 1 ]
    need "dcb pre-commit: blocked: missing data file: $f"
    cp "$BATS_TEST_TMPDIR/keep" "$REPO/.githooks/$f"
  done
  : > "$REPO/.githooks/dcb-protected-branches"
  cd "$REPO"
  run sh -c 'printf "refs/heads/x 1 refs/heads/feat 0\n" | "$0" "$1" origin' "$DCB_SH" "$REPO/.githooks/pre-push"
  [ "$status" -eq 1 ]
  need "dcb pre-push: blocked: missing data file: dcb-protected-branches"
  # an empty exceptions file is fine
  printf 'main\n' > "$REPO/.githooks/dcb-protected-branches"
  : > "$REPO/.githooks/dcb-secret-exceptions"
  commit_file "readme.txt" "hello"
  [ "$status" -eq 0 ]
}

@test "githooks_whitespace_only_data_files_count_as_empty" {
  new_repo
  local f
  for f in dcb-protected-branches dcb-secret-paths; do
    cp "$REPO/.githooks/$f" "$BATS_TEST_TMPDIR/keep"
    printf '   \n\t\n \t \r\n' > "$REPO/.githooks/$f"
    commit_file "readme.txt" "hello $f"
    [ "$status" -eq 1 ]
    need "dcb pre-commit: blocked: missing data file: $f"
    cp "$BATS_TEST_TMPDIR/keep" "$REPO/.githooks/$f"
  done
  printf '  \n\t\n' > "$REPO/.githooks/dcb-protected-branches"
  cd "$REPO"
  run sh -c 'printf "refs/heads/x 1 refs/heads/feat 0\n" | "$0" "$1" origin' "$DCB_SH" "$REPO/.githooks/pre-push"
  [ "$status" -eq 1 ]
  need "dcb pre-push: blocked: missing data file: dcb-protected-branches"
}

@test "githooks_block_content_with_textconv_configured" {
  new_repo
  printf '*.txt diff=hide\n' > "$REPO/.gitattributes"
  git -C "$REPO" config diff.hide.textconv true
  printf 'k = %s\n' "$(tok)" > "$REPO/notes.txt"
  git -C "$REPO" add .gitattributes notes.txt
  run git -C "$REPO" commit -q -m x
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret content: notes.txt"
}

@test "githooks_block_merge_commit_on_protected" {
  local before
  new_repo
  commit_file a.txt one
  [ "$status" -eq 0 ]
  git -C "$REPO" branch main
  git -C "$REPO" checkout -q -b feat/m
  commit_file b.txt two
  [ "$status" -eq 0 ]
  git -C "$REPO" checkout -q main
  before="$(git -C "$REPO" rev-parse main)"
  run git -C "$REPO" merge --no-ff -m merge feat/m
  [ "$status" -ne 0 ]
  need "dcb pre-commit: blocked: protected branch: main"
  # no merge commit was made
  [ "$(git -C "$REPO" rev-parse main)" = "$before" ]
  # the same merge on an unprotected branch works
  git -C "$REPO" merge --abort
  git -C "$REPO" checkout -q develop
  run git -C "$REPO" merge --no-ff -m merge feat/m
  [ "$status" -eq 0 ]
}

@test "githooks_merge_commit_hook_fails_closed_without_pre_commit" {
  new_repo
  commit_file a.txt one
  mv "$REPO/.githooks/pre-commit" "$BATS_TEST_TMPDIR/moved-pre-commit"
  cd "$REPO"
  run "$DCB_SH" "$REPO/.githooks/pre-merge-commit"
  [ "$status" -eq 1 ]
  need "dcb pre-merge-commit: blocked: missing hook: pre-commit"
}

@test "githooks_allow_removing_secrets" {
  new_repo nohooks
  printf 'k = %s\nother\n' "$(tok)" > "$REPO/n.txt"
  printf 'k = %s\n' "$(tok)" > "$REPO/gone.txt"
  printf 'A=1\n' > "$REPO/.env"
  git -C "$REPO" add -f n.txt gone.txt .env
  setup_commit leak
  printf 'other\n' > "$REPO/n.txt"
  git -C "$REPO" add n.txt
  git -C "$REPO" rm -q gone.txt .env
  run git -C "$REPO" commit -q -m cleanup
  [ "$status" -eq 0 ]
}

@test "githooks_block_when_grep_fails" {
  local sh_abs
  new_repo
  FAKE_DIR="$(mktemp -d "$BATS_TEST_TMPDIR/fake grep.XXXXXX")"
  printf '#!/bin/sh\nexit 2\n' > "$FAKE_DIR/grep"
  chmod +x "$FAKE_DIR/grep"
  sh_abs="$(command -v "$DCB_SH")"
  printf 'hello\n' > "$REPO/ok.txt"
  git -C "$REPO" add ok.txt
  cd "$REPO"
  PATH="$FAKE_DIR:$(dirname "$(command -v git)"):/usr/bin:/bin" run "$sh_abs" "$REPO/.githooks/pre-commit"
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: cannot scan the staged changes"
}

@test "githooks_name_the_file_among_many" {
  new_repo
  local i=0
  mkdir "$REPO/src"
  while [ "$i" -lt 300 ]; do
    printf 'line %s\n' "$i" > "$REPO/src/f$i.txt"
    i=$((i + 1))
  done
  printf 'k = %s\n' "$(tok)" > "$REPO/src/f150.txt"
  git -C "$REPO" add src
  run git -C "$REPO" commit -q -m many
  [ "$status" -eq 1 ]
  need "dcb pre-commit: blocked: secret content: src/f150.txt"
  [ "$(printf '%s\n' "$output" | grep -c 'secret content')" -eq 1 ]
}
