# Helper for the dcb-resume tests. Loaded with: load ../helpers/resume (after load ../helpers/common).
# Bash only (bats). Avoid bash-4-only features: macOS may run bats under bash 3.2.

RESUME_DIR="$DCB_REPO_ROOT/skills/dcb-resume"
export RESUME_DIR

# resume_slug <branch>: protocol file-name slug, computed by dcb_slug of the skill library.
resume_slug() {
  "$DCB_SH" -c '. "$1"; dcb_slug "$2"' sh "$RESUME_DIR/scripts/lib/common.sh" "$1"
}

# resume_git <args...>: git in $REPO without the developer's hooks or signing.
resume_git() {
  git -C "$REPO" -c core.hooksPath=/dev/null -c commit.gpgsign=false "$@"
}

# resume_repo [en|pt-BR]: new repository on develop with a committed docs/ai layer.
resume_repo() {
  local lang="${1:-en}" tdir tmp
  dcb_test_env
  make_repo empty || return 1
  tdir="$DCB_REPO_ROOT/skills/dcb-ai-setup/templates/$lang"
  [ -d "$tdir" ] || {
    echo "resume_repo: unknown language: $lang" >&2
    return 1
  }
  mkdir -p "$REPO/docs/ai/work" || return 1
  tmp="$BATS_TEST_TMPDIR/policy.conf.new"
  sed "s/^language = .*/language = $lang/" "$DCB_TESTS_DIR/fixtures/policy/valid.conf" > "$tmp" || return 1
  cat "$tmp" > "$REPO/docs/ai/policy.conf" || return 1
  rm -f "$tmp"
  cp "$tdir/STATUS.md.tmpl" "$REPO/docs/ai/STATUS.md" || return 1
  cp "$tdir/work-template.md.tmpl" "$REPO/docs/ai/work/_template.md" || return 1
  resume_git add -A || return 1
  resume_git commit -q -m "docs: add ai layer" || return 1
}

# resume_unit BRANCH [STATE]: from develop, create BRANCH with its state file, commit, return to develop.
resume_unit() {
  local branch="$1" state="${2:-in-progress}" slug file
  slug="$(resume_slug "$branch")" || return 1
  file="$REPO/docs/ai/work/$slug.md"
  git -C "$REPO" checkout -q develop || return 1
  git -C "$REPO" checkout -q -b "$branch" || return 1
  awk -v state="$state" -v branch="$branch" '
    /^- State:/ { print "- State: " state; next }
    { print }
    /^## Next step \(exact\)$/ { print "next for " branch }
  ' "$REPO/docs/ai/work/_template.md" > "$file" || return 1
  resume_git add -A || return 1
  resume_git commit -q -m "docs: add work unit $slug" || return 1
  git -C "$REPO" checkout -q develop || return 1
}

# resume_merge BRANCH: merge BRANCH into develop with --no-ff.
resume_merge() {
  git -C "$REPO" checkout -q develop || return 1
  resume_git merge -q --no-ff -m "merge: $1" "$1" || return 1
}

# resume_status_row BRANCH STATE: append a STATUS.md row on the current branch and commit it.
resume_status_row() {
  local slug
  slug="$(resume_slug "$1")" || return 1
  printf '| %s | %s | 2026-01-01 | old | docs/ai/work/%s.md |\n' \
    "$1" "$2" "$slug" >> "$REPO/docs/ai/STATUS.md" || return 1
  resume_git add -A || return 1
  resume_git commit -q -m "docs: status row for $1" || return 1
}
