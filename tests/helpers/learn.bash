# Helper for the dcb-learn tests. Loaded with: load ../helpers/learn (after load ../helpers/common).
# Bash only (bats). Avoid bash-4-only features: macOS may run bats under bash 3.2.

LEARN_DIR="$DCB_REPO_ROOT/skills/dcb-learn"
export LEARN_DIR

# learn_git ARG...: git in $REPO without the developer's hooks or signing.
learn_git() {
  git -C "$REPO" -c core.hooksPath=/dev/null -c commit.gpgsign=false "$@"
}

# learn_repo: a plain project without docs/ai, on develop, with 6 ordinary tracked files
# (the empty fixture may add its own).
learn_repo() {
  make_repo empty || return 1
  mkdir -p "$REPO/src/api" "$REPO/test" || return 1
  printf 'shop\n' > "$REPO/README.md"
  printf 'app\n' > "$REPO/src/app.js"
  printf 'refund\n' > "$REPO/src/api/refund.js"
  printf 'order\n' > "$REPO/src/api/order.js"
  printf 'test\n' > "$REPO/test/refund.test.js"
  printf 'PORT=\n' > "$REPO/.env.example"
  learn_git add -A || return 1
  learn_git commit -q -m "feat: shop" || return 1
}

# learn_script NAME ARG...: run a dcb-learn script with the shell under test.
learn_script() {
  local name="$1"
  shift
  run --separate-stderr "$DCB_SH" "$LEARN_DIR/scripts/$name" "$@"
}

# learn_study: create the study folder by hand, as study.sh does.
learn_study() {
  mkdir "$REPO/.dcb-learn" || return 1
  printf '*\n' > "$REPO/.dcb-learn/.gitignore"
}

# learn_tree: every file below $REPO outside .git with its checksum, links with their target,
# then the Git status and refs. Equal output before and after means that nothing changed.
learn_tree() {
  (
    cd "$REPO" || exit 1
    find . -path ./.git -prune -o -print | LC_ALL=C sort | while IFS= read -r f; do
      if [ -L "$f" ]; then
        printf 'link %s -> %s\n' "$f" "$(readlink "$f")"
      elif [ -f "$f" ]; then
        printf 'file %s %s\n' "$f" "$(cksum < "$f")"
      else
        printf 'dir %s\n' "$f"
      fi
    done
    GIT_OPTIONAL_LOCKS=0 git status --porcelain
    git for-each-ref
  )
}

# learn_tool_path: set LEARN_TOOLS to a private directory that links only the shell under test and
# the utilities of spec 02, so that no real browser of the machine is on PATH. On Windows a program
# looks for its DLLs in the folder it is started from, so a small script calls it where it is.
learn_tool_path() {
  local t p
  LEARN_TOOLS="$BATS_TEST_TMPDIR/tools"
  mkdir -p "$LEARN_TOOLS" || return 1
  for t in sh "$DCB_SH" bash cat awk sed grep find sort uniq tr cut head tail wc ls mkdir \
    rmdir cp mv rm chmod mktemp date uname git cmp diff od sleep; do
    p="$(command -v "$t")" || continue
    case "$p" in
      /*)
        case "$(uname -s)" in
          MINGW* | MSYS* | CYGWIN*)
            printf '#!/bin/sh\nexec "%s" "$@"\n' "$p" > "$LEARN_TOOLS/${t##*/}" || return 1
            chmod +x "$LEARN_TOOLS/${t##*/}" || return 1
            ;;
          *) ln -sf "$p" "$LEARN_TOOLS/${t##*/}" || return 1 ;;
        esac
        ;;
    esac
  done
  export LEARN_TOOLS
}
