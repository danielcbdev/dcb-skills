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
# --except names planted files that are expected to contain the canary.
assert_no_canary() {
  local target="$1"
  shift
  local excepts=() hit skip ex found=""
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
$(grep -r -l -F -- "$CANARY" "$target" 2>/dev/null)
EOF
    # Git objects are compressed, so grep cannot see committed or staged content:
    # search history and index through git itself.
    if [ -d "$target" ] && [ -e "$target/.git" ]; then
      dcb_test_env
      if git -C "$target" log --all -p --no-color 2>/dev/null | grep -q -F -- "$CANARY"; then
        found="$found history"
        echo "canary found in: $target: git history" >&2
      fi
      if git -C "$target" diff --cached --no-color 2>/dev/null | grep -q -F -- "$CANARY"; then
        found="$found index"
        echo "canary found in: $target: git index (staged)" >&2
      fi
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
