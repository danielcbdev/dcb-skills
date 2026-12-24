#!/usr/bin/env bats
# Unit tests for the dcb-architect skill folder: copied files and lib/architect.sh.

load ../helpers/common
load ../helpers/resume
load ../helpers/decide
load ../helpers/learn
load ../helpers/architect

bats_require_minimum_version 1.5.0

@test "architect_copies_match_their_source" {
  local f
  local setup="lib/common.sh lib/policy.sh lib/git-ops.sh lib/secret-paths.sh
    data/base-forbid-commands.txt data/base-forbid-per-branch.txt data/base-secret-paths.txt
    data/secret-read-exceptions.txt"
  local learn="lib/learn.sh lib/map.awk"
  for f in $setup; do
    cmp "$ARCH_DIR/scripts/$f" "$SKILL_DIR/scripts/$f" || return 1
  done
  for f in $learn; do
    cmp "$ARCH_DIR/scripts/$f" "$LEARN_DIR/scripts/$f" || return 1
  done
  [ "$(cd "$ARCH_DIR/scripts" && find . -type f | sed 's|^\./||' | LC_ALL=C sort)" = \
    "$(printf '%s\n' $setup $learn scan.sh lib/architect.sh lib/mermaid.awk | LC_ALL=C sort)" ]
}

# position SCRIPT: the role and merged lines of a scan.
position() {
  "$DCB_SH" "$1" "$REPO" | grep -E '^(role|merged)='
}

agrees() {
  local decide architect
  decide="$(position "$DECIDE_DIR/scripts/scan.sh")" || return 1
  architect="$(position "$ARCH_DIR/scripts/scan.sh")" || return 1
  [ "$decide" = "$(printf 'role=%s\nmerged=%s' "$1" "$2")" ] || { echo "decide: $decide"; return 1; }
  [ "$architect" = "$decide" ] || { echo "architect: $architect"; return 1; }
}

@test "architect_position_agrees_with_dcb_decide" {
  decide_repo
  agrees integration no
  git -C "$REPO" branch -f main develop
  git -C "$REPO" checkout -q main
  agrees protected no
  decide_unit feat/x
  agrees unit no
  resume_git commit -q --allow-empty -m "feat: x"
  resume_merge feat/x
  git -C "$REPO" checkout -q feat/x
  agrees unit yes
  git -C "$REPO" checkout -q -b spike
  agrees other no
  git -C "$REPO" checkout -q --detach
  agrees detached no
}

# head_of LINE...: dcb_architect_head on a document with those lines.
head_of() {
  printf '%s\n' "$@" | "$DCB_SH" -c 'set -eu; . "$1"; dcb_architect_head' sh "$ARCH_DIR/scripts/lib/architect.sh"
}

@test "architect_head" {
  local mark='<!-- dcb-architect:design -->' commit=0123456789012345678901234567890123456789
  set -- '' "$mark" '- Status: approved 2026-02-01' '- Use: new' '- Date: 2026-01-15' "- Read at: $commit" \
    '<!-- dcb-architect:open -->' '- [ ] one'
  [ "$(head_of '# Shop' "$@")" = "approved new 2026-01-15 $commit 1" ]
  [ "$(head_of "$(printf '\357\273\277')# Shop" "$@")" = "approved new 2026-01-15 $commit 1" ]
  [ "$(head_of 'x' "$@")" = invalid ]
  [ "$(head_of '# ' "$@")" = invalid ]
  [ "$(head_of '## Shop' "$@")" = invalid ]
  [ "$(head_of '' '# Shop' "$@")" = invalid ]
}
