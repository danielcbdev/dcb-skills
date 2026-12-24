#!/usr/bin/env bats
# Unit tests for the marks of a change (scripts/lib/map.awk, shared with dcb-learn) and for the
# Mermaid text (scripts/lib/mermaid.awk).

load ../helpers/common
load ../helpers/architect

bats_require_minimum_version 1.5.0

@test "drawing_of_learn_is_unchanged" {
  arch_awk "$ARCH_FIXTURES/plain.txt" -f "$DCB_REPO_ROOT/skills/dcb-learn/scripts/lib/map.awk" \
    > "$BATS_TEST_TMPDIR/plain.html"
  cmp "$BATS_TEST_TMPDIR/plain.html" "$ARCH_FIXTURES/plain.html"
}
