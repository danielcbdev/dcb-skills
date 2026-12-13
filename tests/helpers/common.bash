# Shared helper for bats tests. Loaded with: load ../helpers/common
# Bash only (bats). Avoid bash-4-only features: macOS may run bats under bash 3.2.

DCB_TESTS_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DCB_REPO_ROOT="$(cd "$DCB_TESTS_DIR/.." && pwd)"
SKILL_DIR="$DCB_REPO_ROOT/skills/dcb-ai-setup"
DCB_SH="${DCB_SH:-sh}"
export SKILL_DIR DCB_SH

# Isolate git from the developer's configuration (global hooks, signing, init.defaultBranch).
dcb_test_env() {
  GIT_CONFIG_GLOBAL="$BATS_TEST_TMPDIR/empty-gitconfig"
  : > "$GIT_CONFIG_GLOBAL"
  GIT_CONFIG_NOSYSTEM=1
  export GIT_CONFIG_GLOBAL GIT_CONFIG_NOSYSTEM
}

# run_script <name> [args...]: run a skill script with the shell under test.
run_script() {
  local name="$1"
  shift
  run "$DCB_SH" "$SKILL_DIR/scripts/$name" "$@"
}

# make_repo <fixture>: new git repo (path contains a space) on branch develop, with main behind it.
make_repo() {
  local fixture="$DCB_TESTS_DIR/fixtures/$1"
  if [ ! -d "$fixture" ]; then
    echo "make_repo: unknown fixture: $1" >&2
    return 1
  fi
  dcb_test_env
  REPO="$(mktemp -d "$BATS_TEST_TMPDIR/repo dir.XXXXXX")" || return 1
  export REPO
  cp -R "$fixture/." "$REPO/" || return 1
  git -C "$REPO" init -q || return 1
  git -C "$REPO" symbolic-ref HEAD refs/heads/main || return 1
  git -C "$REPO" config user.name dcb-test
  git -C "$REPO" config user.email dcb-test@example.invalid
  git -C "$REPO" config commit.gpgsign false
  git -C "$REPO" add -A || return 1
  git -C "$REPO" -c commit.gpgsign=false -c core.hooksPath=/dev/null \
    commit -q -m "initial commit" || return 1
  git -C "$REPO" branch develop || return 1
  git -C "$REPO" checkout -q develop || return 1
}

# make_fake_home: HOME and APPDATA point at fresh temp dirs (fake-home fixture copied if present).
make_fake_home() {
  dcb_test_env
  HOME="$(mktemp -d "$BATS_TEST_TMPDIR/home dir.XXXXXX")" || return 1
  APPDATA="$(mktemp -d "$BATS_TEST_TMPDIR/appdata dir.XXXXXX")" || return 1
  export HOME APPDATA
  if [ -d "$DCB_TESTS_DIR/fixtures/fake-home" ]; then
    cp -R "$DCB_TESTS_DIR/fixtures/fake-home/." "$HOME/" || return 1
  fi
}

# plant_canary <file>: append a unique secret-looking line; value exported as CANARY.
plant_canary() {
  local rand
  rand="$(od -An -N6 -tx1 /dev/urandom | tr -d ' \n')"
  CANARY="CANARY_SECRET_$rand"
  export CANARY
  printf '%s\n' "$CANARY" >> "$1"
}

# assert_no_canary <path-or-text> [--except <path>]...
# Fails if $CANARY appears in the file/directory tree (including .git) or in the literal text.
# For a git work tree it also searches every object in the object database (committed,
# staged, unstaged-after-add, unreachable, binary), since git objects are compressed.
# Anything that cannot be read is a failure ("cannot read ..."), never a silent pass.
# --except names planted files that are expected to contain the canary.
assert_no_canary() {
  local target="$1"
  shift
  local excepts=() hit skip ex found="" rc hits objs
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --except)
        excepts+=("$2")
        shift 2
        ;;
      *)
        echo "assert_no_canary: unexpected argument: $1" >&2
        return 2
        ;;
    esac
  done
  if [ -z "${CANARY:-}" ]; then
    echo "assert_no_canary: CANARY is not set (call plant_canary first)" >&2
    return 2
  fi
  if [ -e "$target" ]; then
    # grep exit status: 0 match, 1 no match, 2 error (e.g. unreadable file; its message
    # goes to stderr). Matches found before an error are still listed.
    rc=0
    hits="$(grep -r -l -F -- "$CANARY" "$target")" || rc=$?
    if [ "$rc" -gt 1 ]; then
      found="$found unreadable"
      echo "assert_no_canary: cannot read some files under: $target (grep exit $rc)" >&2
    fi
    while IFS= read -r hit; do
      [ -n "$hit" ] || continue
      skip=0
      for ex in ${excepts[@]+"${excepts[@]}"}; do
        if [ "$hit" = "$ex" ]; then
          skip=1
          break
        fi
      done
      if [ "$skip" -eq 0 ]; then
        found="$found $hit"
        echo "canary found in: $hit" >&2
      fi
    done <<EOF
$hits
EOF
    # Git objects are compressed (loose) or packed, so grep cannot see them: dump every
    # object to a temp file (written after the tree scan above, removed before returning),
    # then grep the file. No pipeline: each status is checked on its own, so this works
    # under pipefail and when called directly in a test (bats' DEBUG trap clobbers
    # PIPESTATUS), and grep reading a file can never SIGPIPE git.
    if [ -d "$target" ] && [ -e "$target/.git" ]; then
      dcb_test_env
      objs="$(mktemp "${BATS_TEST_TMPDIR:-${TMPDIR:-/tmp}}/canary-objects.XXXXXX")" || return 2
      rc=0
      git -C "$target" cat-file --batch-all-objects --batch > "$objs" || rc=$?
      if [ "$rc" -ne 0 ]; then
        found="$found objects-unreadable"
        echo "assert_no_canary: cannot read git objects of: $target (git exit $rc)" >&2
      else
        rc=0
        grep -a -q -F -- "$CANARY" "$objs" || rc=$?
        if [ "$rc" -eq 0 ]; then
          found="$found git-objects"
          echo "canary found in: $target: git objects (history, index or dangling)" >&2
        elif [ "$rc" -gt 1 ]; then
          found="$found objects-unreadable"
          echo "assert_no_canary: cannot read git objects of: $target (grep exit $rc)" >&2
        fi
      fi
      rm -f "$objs"
    fi
    [ -z "$found" ] || return 1
  else
    case "$target" in
      *"$CANARY"*)
        echo "canary found in text output" >&2
        return 1
        ;;
    esac
  fi
  return 0
}
