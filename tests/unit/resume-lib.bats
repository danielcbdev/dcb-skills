#!/usr/bin/env bats
# Unit tests for the dcb-resume skill folder: copied libraries and the test helper.

load ../helpers/common
load ../helpers/resume

@test "resume_lib_copies_match_ai_setup" {
  local f
  for f in scripts/lib/common.sh scripts/lib/policy.sh scripts/lib/git-ops.sh \
    scripts/data/base-forbid-commands.txt scripts/data/base-forbid-per-branch.txt \
    scripts/data/base-secret-paths.txt scripts/data/secret-read-exceptions.txt; do
    run cmp "$RESUME_DIR/$f" "$SKILL_DIR/$f"
    [ "$status" -eq 0 ] || {
      echo "differs: $f" >&2
      return 1
    }
  done
}

@test "resume_repo_helper_builds_layer" {
  resume_repo
  [ -f "$REPO/docs/ai/policy.conf" ]
  [ -f "$REPO/docs/ai/STATUS.md" ]
  [ -f "$REPO/docs/ai/work/_template.md" ]
  [ -z "$(git -C "$REPO" status --porcelain)" ]
  [ "$(git -C "$REPO" branch --show-current)" = develop ]
  grep -q '^language = en$' "$REPO/docs/ai/policy.conf"
}

@test "resume_unit_and_merge_and_status_row" {
  resume_repo pt-BR
  grep -q '^language = pt-BR$' "$REPO/docs/ai/policy.conf"
  resume_unit feat/x blocked
  [ "$(git -C "$REPO" branch --show-current)" = develop ]
  run git -C "$REPO" show feat/x:docs/ai/work/feat--x.md
  [ "$status" -eq 0 ]
  need "- State: blocked"
  printf '%s\n' "$output" | grep -A1 '^## Next step (exact)$' | grep -qx 'next for feat/x'
  resume_merge feat/x
  [ -f "$REPO/docs/ai/work/feat--x.md" ]
  resume_status_row feat/x done
  grep -q '^| feat/x | done | 2026-01-01 | old | docs/ai/work/feat--x.md |$' "$REPO/docs/ai/STATUS.md"
  [ -z "$(git -C "$REPO" status --porcelain)" ]
}

@test "resume_unit_uses_protocol_slug" {
  resume_repo
  resume_unit 'fix/double-refund'
  run git -C "$REPO" show 'fix/double-refund:docs/ai/work/fix--double-refund.md'
  [ "$status" -eq 0 ]
}
