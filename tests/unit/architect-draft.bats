#!/usr/bin/env bats
# Unit tests for dcb-architect's draft (scripts/draft.sh): the design document with its fixed
# lines, or a refusal with nothing changed.

load ../helpers/common
load ../helpers/resume
load ../helpers/decide
load ../helpers/learn
load ../helpers/architect

bats_require_minimum_version 1.5.0

HANDOFF_DIR="$DCB_REPO_ROOT/skills/dcb-handoff"

setup() {
  DCB_TODAY=2026-01-15
  export DCB_TODAY
}

draft() {
  arch_script draft.sh "$REPO" "$@"
}

# expected FILE USE COMMIT [DATE]: the whole document that draft.sh writes.
expected() {
  cat > "$1" << EOF_DOCUMENT
# Design

<!-- dcb-architect:design -->
- Status: draft
- Use: $2
- Date: ${4:-2026-01-15}
- Read at: $3

<!-- dcb-architect:map
-->
<!-- dcb-architect:diagram:start -->
<!-- dcb-architect:diagram:end -->

<!-- dcb-architect:open -->
EOF_DOCUMENT
}

# assert_created PATH
assert_created() {
  [ "$status" -eq 0 ] || {
    printf 'status %s\n%s\n%s\n' "$status" "$output" "$stderr" >&2
    return 1
  }
  [ "$output" = "$(printf 'draft=created\npath=%s' "$1")" ]
}

# refused REASON PATH: draft.sh refuses PATH with REASON and changes nothing.
refused() {
  local before
  before="$(learn_tree)"
  draft "$2" --use new
  [ "$status" -eq 5 ] && [ "$output" = "$(printf 'draft=refused\nreason=%s' "$1")" ] || {
    printf '%s: status %s\n%s\n%s\n' "$2" "$status" "$output" "$stderr" >&2
    return 1
  }
  [ "$(learn_tree)" = "$before" ]
}

@test "draft_usage" {
  local before
  learn_repo
  before="$(learn_tree)"
  usage() {
    arch_script draft.sh "$@"
    [ "$status" -eq 2 ] && [ -z "$output" ]
  }
  usage
  usage "$REPO"
  usage "$REPO" x.md
  usage "$REPO" x.md --use
  usage "$REPO" x.md --use old
  usage "$REPO" x.md --use ''
  usage "$REPO" x.md --kind new
  usage "$REPO" x.md --use new more
  [ "$(learn_tree)" = "$before" ]
}

@test "draft_creates_the_fixed_lines" {
  local use
  learn_repo
  for use in new change capacity; do
    draft "$use.md" --use "$use"
    assert_created "$use.md"
    expected "$BATS_TEST_TMPDIR/expected" "$use" "$(git -C "$REPO" rev-parse HEAD)"
    cmp "$REPO/$use.md" "$BATS_TEST_TMPDIR/expected"
  done

  # A detached HEAD has a commit too.
  learn_git checkout -q --detach
  draft detached.md --use new
  assert_created detached.md
  grep -qx -- "- Read at: $(git -C "$REPO" rev-parse HEAD)" "$REPO/detached.md"

  # No commit yet.
  REPO="$BATS_TEST_TMPDIR/new"
  git init -q "$REPO"
  draft shop.md --use new
  assert_created shop.md
  expected "$BATS_TEST_TMPDIR/expected" new none
  cmp "$REPO/shop.md" "$BATS_TEST_TMPDIR/expected"
}

@test "draft_date" {
  learn_repo
  DCB_TODAY=tomorrow draft shop.md --use new
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  [ ! -e "$REPO/shop.md" ]
  unset DCB_TODAY
  draft shop.md --use new
  assert_created shop.md
  grep -qx -- '- Date: [0-9]\{4\}-[0-9]\{2\}-[0-9]\{2\}' "$REPO/shop.md"
}

@test "draft_creates_missing_folders" {
  learn_repo
  draft docs/specs/area/shop.md --use new
  assert_created docs/specs/area/shop.md
  [ -f "$REPO/docs/specs/area/shop.md" ]
  # The printed path is the one that the scan gives.
  draft './other//./my shop.md' --use new
  assert_created 'other/my shop.md'
  [ -f "$REPO/other/my shop.md" ]
  draft '-dash/-x.md' --use new
  assert_created '-dash/-x.md'
  [ -f "$REPO/-dash/-x.md" ]
}

@test "draft_is_found_by_the_scan" {
  learn_repo
  draft docs/specs/shop.md --use capacity
  assert_created docs/specs/shop.md
  arch_script scan.sh "$REPO"
  [ "$status" -eq 0 ]
  need "designs=1"
  need "design.1=docs/specs/shop.md"
  need "design.1.status=draft"
  need "design.1.use=capacity"
  need "design.1.open=0"
  need "design.1.check=same"
}

@test "draft_refusals_change_nothing" {
  learn_repo
  mkdir -p "$REPO/docs/specs" "$REPO/out" "$BATS_TEST_TMPDIR/outside"
  printf 'mine\n' > "$REPO/docs/specs/taken.md"
  mkdir "$REPO/docs/specs/folder.md"
  printf 'ignored/\n*.tmp.md\n' > "$REPO/.gitignore"
  ln -s "$BATS_TEST_TMPDIR/outside" "$REPO/away"
  ln -s ../docs "$REPO/out/docs"
  ln -s "$BATS_TEST_TMPDIR/outside/new.md" "$REPO/dangling.md"
  ln -s taken.md "$REPO/docs/specs/link.md"

  refused unsafe ''
  refused unsafe "$REPO/x.md"
  refused unsafe ../x.md
  refused unsafe docs/../x.md
  refused unsafe 'C:/x.md'
  refused unsafe '..\x.md'
  refused unsafe 'docs./ai/x.md'
  refused unsafe "$(printf 'a\tb.md')"
  refused unsafe 'a
b.md'
  refused unsafe 'x.md
'
  refused unsafe away/x.md
  refused unsafe out/docs/x.md
  refused unsafe dangling.md
  refused unsafe docs/specs/link.md
  refused unsafe README.md/x.md
  refused unsafe .git/x.md
  refused unsafe .GIT/x.md
  refused unsafe sub/.git/x.md
  refused unsafe docs/ai/x.md
  refused unsafe './Docs//AI/x.md'
  refused unsafe docs/./ai/work/x.md
  refused unsafe .dcb-architect/x.md
  refused unsafe ./.DCB-Architect//x.md

  refused not-markdown x.txt
  refused not-markdown x.MD
  refused not-markdown docs/x.md/
  refused not-markdown .

  refused secret .env.md
  refused secret docs/.env.example.md

  refused ignored ignored/x.md
  refused ignored x.tmp.md
  refused ignored ./x.tmp.md

  refused exists docs/specs/taken.md
  refused exists ./docs/specs/taken.md
  refused exists docs/specs/folder.md
  refused exists README.md
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/outside")" ]
}

@test "draft_refuses_off_a_unit_branch" {
  decide_repo
  refused position shop.md
  # The position is checked before the path.
  refused position ../shop.md
  decide_unit feat/x
  draft docs/specs/shop.md --use change
  assert_created docs/specs/shop.md
  resume_git add -A
  resume_git commit -q -m "docs: design"
  resume_merge feat/x
  git -C "$REPO" checkout -q feat/x
  refused position other.md
}

@test "draft_stops_without_writing" {
  local before
  decide_repo
  decide_unit feat/x
  git -C "$REPO" rev-parse HEAD > "$REPO/.git/MERGE_HEAD"
  before="$(learn_tree)"
  draft shop.md --use new
  [ "$status" -eq 4 ]
  [ -z "$output" ]
  [ "$(learn_tree)" = "$before" ]
  rm "$REPO/.git/MERGE_HEAD"
  printf 'nonsense\n' > "$REPO/docs/ai/policy.conf"
  draft shop.md --use new
  [ "$status" -eq 1 ]
  [ -z "$output" ]
  [ ! -e "$REPO/shop.md" ]
  arch_script draft.sh "$BATS_TEST_TMPDIR" shop.md --use new
  [ "$status" -eq 1 ]
  [ ! -e "$BATS_TEST_TMPDIR/shop.md" ]
}

@test "draft_never_replaces_a_file_that_appears" {
  local shim="$BATS_TEST_TMPDIR/shim" real
  learn_repo
  real="$(command -v mkdir)"
  mkdir "$shim"
  # The file appears after every check, while the folder is being made.
  printf '#!/bin/sh\n"%s" "$@" || exit 1\nprintf "theirs\\n" > "%s/new/shop.md"\n' "$real" "$REPO" \
    > "$shim/mkdir"
  chmod +x "$shim/mkdir"
  PATH="$shim:$PATH" draft new/shop.md --use new
  [ "$status" -eq 5 ]
  [ "$output" = "$(printf 'draft=refused\nreason=exists')" ]
  [ "$(cat "$REPO/new/shop.md")" = theirs ]
}

@test "draft_never_stages" {
  local head
  learn_repo
  head="$(git -C "$REPO" rev-parse HEAD)"
  draft docs/specs/shop.md --use new
  assert_created docs/specs/shop.md
  [ -z "$(git -C "$REPO" diff --cached --name-only)" ]
  [ "$(git -C "$REPO" rev-parse HEAD)" = "$head" ]
  [ "$(git -C "$REPO" status --porcelain -uall)" = '?? docs/specs/shop.md' ]
}

@test "draft_is_accepted_by_dcb_handoff" {
  local state
  resume_repo
  resume_unit feat/x
  git -C "$REPO" checkout -q feat/x
  panel() {
    "$DCB_SH" "$HANDOFF_DIR/scripts/panel.sh" "$REPO" --agent tester --allow-dirty-record "$@" > /dev/null
  }
  panel --approved
  resume_git add -A
  resume_git commit -q -m "docs(ai): reconcile record"
  draft docs/specs/shop.md --use new
  assert_created docs/specs/shop.md
  state="$REPO/docs/ai/work/$(resume_slug feat/x).md"
  printf '| %s | tester | design started, verify: not run | the choices |\n' "$DCB_TODAY" >> "$state"
  panel
  run --separate-stderr "$DCB_SH" "$HANDOFF_DIR/scripts/commit.sh" "$REPO" --message "wip: design" \
    -- docs/specs/shop.md
  [ "$status" -eq 0 ]
  need "commit=done"
  [ -z "$(git -C "$REPO" status --porcelain)" ]
  git -C "$REPO" cat-file -e HEAD:docs/specs/shop.md
}
