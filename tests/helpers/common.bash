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
  # Git must never read the developer's ~/.gitconfig or ~/.config/git: HOME and XDG_CONFIG_HOME
  # point into the test directory (a HOME a test already moved there, such as a fake home, stays).
  case "${HOME:-}" in
    "$BATS_TEST_TMPDIR"/*) ;;
    *)
      HOME="$BATS_TEST_TMPDIR/test-home"
      mkdir -p "$HOME"
      export HOME
      ;;
  esac
  XDG_CONFIG_HOME="$BATS_TEST_TMPDIR/test-xdg"
  mkdir -p "$XDG_CONFIG_HOME"
  export XDG_CONFIG_HOME
}

# sys_bin: set SYS_BIN to a PATH fragment holding only the shell under test and git: a private
# directory with symlinks to just those two (never the directory they live in, which may also hold
# the developer's real claude, codex or cursor, for example /opt/homebrew/bin). Where symlinks
# are unavailable (Windows), SYS_BIN falls back to the two directories.
sys_bin() {
  local dir="$BATS_TEST_TMPDIR/sys bin" sh_abs git_abs
  # Already built (a later call has the private dir first on PATH, so command -v would find the
  # links themselves): reuse it. Never true on Windows, where no links are made.
  if [ -L "$dir/git" ] && [ -L "$dir/$(basename "$DCB_SH")" ]; then
    SYS_BIN="$dir"
    return 0
  fi
  sh_abs="$(command -v "$DCB_SH")"
  git_abs="$(command -v git)"
  # Windows (MSYS ln -s copies files without developer mode, and a copied git.exe cannot find its
  # runtime): use the real tool directories, which hold no agent binaries on CI.
  case "$(uname -s)" in
    MINGW* | MSYS* | CYGWIN*)
      SYS_BIN="$(dirname "$sh_abs"):$(dirname "$git_abs")"
      return 0
      ;;
  esac
  mkdir -p "$dir"
  if ln -sf "$sh_abs" "$dir/$(basename "$DCB_SH")" 2> /dev/null && ln -sf "$git_abs" "$dir/git" 2> /dev/null; then
    SYS_BIN="$dir"
  else
    SYS_BIN="$(dirname "$sh_abs"):$(dirname "$git_abs")"
  fi
}

# hermetic_path [stub-dir]: PATH = [stub-dir:]<sys bin>:/usr/bin:/bin.
hermetic_path() {
  sys_bin
  PATH="${1:+$1:}$SYS_BIN:/usr/bin:/bin"
  export PATH
}

# has <line>: status 0 if $output contains exactly that line.
has() {
  printf '%s\n' "$output" | grep -q -x -F -e "$1"
}

# need <line>: fail the test, showing the output, unless $output contains that line.
need() {
  has "$1" || {
    echo "missing line: $1" >&2
    echo "$output" >&2
    return 1
  }
}

# lack <line>: fail the test if $output contains that exact line.
lack() {
  if has "$1"; then
    echo "unexpected line: $1" >&2
    return 1
  fi
  return 0
}

# lack_re <ERE>: fail the test if any line of $output matches the expression.
lack_re() {
  if printf '%s\n' "$output" | grep -q -E -e "$1"; then
    echo "unexpected match: $1" >&2
    echo "$output" >&2
    return 1
  fi
  return 0
}

# run_script <name> [args...]: run a skill script with the shell under test.
run_script() {
  local name="$1"
  shift
  run "$DCB_SH" "$SKILL_DIR/scripts/$name" "$@"
}

# ensure_canary: generate CANARY (CANARY_SECRET_<random>) once and export it; keep an existing one.
ensure_canary() {
  local rand
  if [ -z "${CANARY:-}" ]; then
    rand="$(od -An -N6 -tx1 /dev/urandom | tr -d ' \n')"
    CANARY="CANARY_SECRET_$rand"
    export CANARY
  fi
}

# dcb_substitute_canary <dir>: replace every @@CANARY@@ in the files under <dir> with $CANARY.
# No sed -i (GNU and BSD differ): sed writes a temp file, cat writes it back (keeps the mode).
dcb_substitute_canary() {
  local dir="$1" f tmp hits rc=0
  ensure_canary
  hits="$(grep -r -l -F '@@CANARY@@' "$dir")" || rc=$?
  [ "$rc" -le 1 ] || return 1
  tmp="$(mktemp "${BATS_TEST_TMPDIR:-${TMPDIR:-/tmp}}/canary-sub.XXXXXX")" || return 1
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    sed "s/@@CANARY@@/$CANARY/g" "$f" > "$tmp" || return 1
    cat "$tmp" > "$f" || return 1
  done <<EOF
$hits
EOF
  rm -f "$tmp"
}

# make_repo <fixture> [--commit-all]: new git repo (path contains a space) on branch develop,
# with main behind it. Fixture files are copied, @@CANARY@@ becomes $CANARY, and everything is
# committed, except the paths listed (one per line) in the fixture's optional .dcb-untracked
# manifest: those stay on disk but are excluded through .git/info/exclude, so they are neither
# tracked nor shown as dirty (like a git-ignored .env). The manifest itself is not copied into
# the repo. --commit-all ignores the manifest: every file is committed (used by tracked-secret
# style tests; fixtures without a manifest are unaffected).
make_repo() {
  local name="$1" commit_all=0 fxdir="${DCB_FIXTURES_DIR:-$DCB_TESTS_DIR/fixtures}" fixture line
  shift
  while [ "$#" -gt 0 ]; do
    case "$1" in
      --commit-all) commit_all=1 ;;
      *)
        echo "make_repo: unexpected argument: $1" >&2
        return 2
        ;;
    esac
    shift
  done
  fixture="$fxdir/$name"
  if [ ! -d "$fixture" ]; then
    echo "make_repo: unknown fixture: $name" >&2
    return 1
  fi
  dcb_test_env
  REPO="$(mktemp -d "$BATS_TEST_TMPDIR/repo dir.XXXXXX")" || return 1
  export REPO
  cp -R "$fixture/." "$REPO/" || return 1
  dcb_substitute_canary "$REPO" || return 1
  git -C "$REPO" init -q || return 1
  git -C "$REPO" symbolic-ref HEAD refs/heads/main || return 1
  git -C "$REPO" config user.name dcb-test
  git -C "$REPO" config user.email dcb-test@example.invalid
  git -C "$REPO" config commit.gpgsign false
  if [ -f "$REPO/.dcb-untracked" ]; then
    if [ "$commit_all" -eq 0 ]; then
      while IFS= read -r line || [ -n "$line" ]; do
        [ -n "$line" ] || continue
        printf '/%s\n' "$line" >> "$REPO/.git/info/exclude"
      done < "$REPO/.dcb-untracked"
    fi
    rm -f "$REPO/.dcb-untracked"
  fi
  git -C "$REPO" add -A || return 1
  git -C "$REPO" -c commit.gpgsign=false -c core.hooksPath=/dev/null \
    commit -q -m "initial commit" || return 1
  git -C "$REPO" branch develop || return 1
  git -C "$REPO" checkout -q develop || return 1
}

# make_symlink_escape <repo>: <repo>/docs/ai becomes a symlink to a new directory outside <repo>.
# Skips the test when symlinks are unavailable (Windows without developer mode).
make_symlink_escape() {
  local repo="$1" outside
  outside="$(mktemp -d "$BATS_TEST_TMPDIR/outside dir.XXXXXX")" || return 1
  mkdir -p "$repo/docs" || return 1
  if ! ln -s "$outside" "$repo/docs/ai" 2> /dev/null || [ ! -L "$repo/docs/ai" ]; then
    skip "symlinks are not available on this system"
  fi
  SYMLINK_OUTSIDE="$outside"
  export SYMLINK_OUTSIDE
}

# skip_on_windows <reason>: skips the test on Git Bash / MSYS / Cygwin (uname -s MINGW*, MSYS*,
# CYGWIN*), where NTFS and the path mapping change some file names.
skip_on_windows() {
  case "$(uname -s)" in
    MINGW* | MSYS* | CYGWIN*) skip "${1:-not supported on Windows}" ;;
  esac
}

# make_fake_home [fixture]: HOME and APPDATA point at fresh temp dirs. With a fixture, its tree is
# copied into HOME (a top-level APPDATA/ subtree goes into APPDATA instead) and @@CANARY@@ becomes
# $CANARY.
make_fake_home() {
  local fxdir="${DCB_FIXTURES_DIR:-$DCB_TESTS_DIR/fixtures}" src entry
  dcb_test_env
  HOME="$(mktemp -d "$BATS_TEST_TMPDIR/home dir.XXXXXX")" || return 1
  APPDATA="$(mktemp -d "$BATS_TEST_TMPDIR/appdata dir.XXXXXX")" || return 1
  export HOME APPDATA
  [ "$#" -gt 0 ] || return 0
  src="$fxdir/$1"
  if [ ! -d "$src" ]; then
    echo "make_fake_home: unknown fixture: $1" >&2
    return 1
  fi
  for entry in "$src"/* "$src"/.[!.]*; do
    [ -e "$entry" ] || continue
    if [ "$(basename "$entry")" = APPDATA ]; then
      cp -R "$entry/." "$APPDATA/" || return 1
    else
      cp -R "$entry" "$HOME/" || return 1
    fi
  done
  dcb_substitute_canary "$HOME" || return 1
  dcb_substitute_canary "$APPDATA" || return 1
}

# plant_canary <file>: append a unique secret-looking line; value exported as CANARY.
# Reuses CANARY when a fixture already created it, so planted and fixture secrets agree.
plant_canary() {
  ensure_canary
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

# assert_no_canary_text <text>: fails (printing the offending lines) if $CANARY appears in the
# text. The text is never treated as a path.
assert_no_canary_text() {
  local text="$1" hit
  if [ -z "${CANARY:-}" ]; then
    echo "assert_no_canary_text: CANARY is not set (call plant_canary first)" >&2
    return 2
  fi
  case "$text" in
    *"$CANARY"*)
      while IFS= read -r hit; do
        case "$hit" in
          *"$CANARY"*) echo "canary found in text output: $hit" >&2 ;;
        esac
      done <<EOF
$text
EOF
      return 1
      ;;
  esac
  return 0
}

# run_with_dirname_trap <cwd> <script> [args...]: run a skill script from <cwd> (an existing
# directory the test just created) with a planted executable "dirname" in <cwd> that touches
# $DIRNAME_SENTINEL, and a PATH that lists empty and "." entries first. Stdin comes from
# $TRAP_STDIN when set. Leaves the result in $status/$output; the caller asserts the sentinel
# does not exist.
run_with_dirname_trap() {
  local cwd="$1" script="$2" sh_abs
  shift 2
  sh_abs="$(command -v "$DCB_SH")"
  sys_bin
  DIRNAME_SENTINEL="$cwd/dirname-ran"
  export DIRNAME_SENTINEL
  printf '#!/bin/sh\n: > "%s"\nexit 1\n' "$DIRNAME_SENTINEL" > "$cwd/dirname"
  chmod +x "$cwd/dirname"
  cd "$cwd" || return 1
  PATH=":.:$SYS_BIN:/usr/bin:/bin:" run "$sh_abs" "$SKILL_DIR/scripts/$script" "$@" < "${TRAP_STDIN:-/dev/null}"
}

# copy_skill_tree: copy skills/dcb-ai-setup to $BATS_TEST_TMPDIR/skill copy (path with a space) and
# set SKILL_COPY to it. Scripts there run against the copy's own lib/ and data/.
copy_skill_tree() {
  SKILL_COPY="$BATS_TEST_TMPDIR/skill copy"
  mkdir -p "$SKILL_COPY" || return 1
  cp -R "$SKILL_DIR/." "$SKILL_COPY/" || return 1
  export SKILL_COPY
}

# set_cap NAME VALUE: in the copy made by copy_skill_tree, set DCB_CAP_<NAME>=VALUE (NAME without
# the DCB_CAP_ prefix). Fails when the copy has no such line. No sed -i (GNU and BSD differ).
set_cap() {
  local f="$SKILL_COPY/scripts/lib/capabilities.sh" tmp
  grep -q "^DCB_CAP_$1=" "$f" || {
    echo "set_cap: no such capability: $1" >&2
    return 1
  }
  tmp="$(mktemp "$BATS_TEST_TMPDIR/cap.XXXXXX")" || return 1
  sed "s/^DCB_CAP_$1=.*/DCB_CAP_$1=$2/" "$f" > "$tmp" || return 1
  cat "$tmp" > "$f" || return 1
  grep -q -x "DCB_CAP_$1=$2" "$f"
}

# run_script_copy <name> [args...]: like run_script, against the copy made by copy_skill_tree.
run_script_copy() {
  local name="$1"
  shift
  run "$DCB_SH" "$SKILL_COPY/scripts/$name" "$@"
}

# Skip when the parent inherited SIGINT ignored (for example, a background job).
skip_if_sigint_ignored() {
  case "$(sh -c 'trap "echo caught" INT; kill -INT $$; echo end')" in
    *caught*) ;;
    *) skip 'SIGINT is ignored on entry (background job); signal tests cannot run' ;;
  esac
}
