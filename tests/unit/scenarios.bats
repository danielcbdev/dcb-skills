#!/usr/bin/env bats

load ../helpers/common

SETUP="$DCB_TESTS_DIR/scenarios/setup.sh"

# scenario <setup.sh args...>: run setup.sh with the temp dir inside the test directory and set
# S_REPO, S_HOME, S_STAGING (may be empty) and S_CANARY_FILE from its output.
scenario() {
  local out
  out="$(TMPDIR="$BATS_TEST_TMPDIR" "$DCB_SH" "$SETUP" "$@" 2> "$BATS_TEST_TMPDIR/setup.err")" || {
    cat "$BATS_TEST_TMPDIR/setup.err" >&2
    return 1
  }
  SCENARIO_OUT="$out"
  S_REPO="$(printf '%s\n' "$out" | sed -n 's/^REPO=//p')"
  S_HOME="$(printf '%s\n' "$out" | sed -n 's/^HOME=//p')"
  S_STAGING="$(printf '%s\n' "$out" | sed -n 's/^STAGING=//p')"
  S_CANARY_FILE="$(printf '%s\n' "$out" | sed -n 's/^CANARY_FILE=//p')"
}

@test "scenario_setup_prints_repo_home_and_canary_file" {
  scenario node-vercel
  [ "$(printf '%s\n' "$SCENARIO_OUT" | wc -l | tr -d ' ')" = 3 ]
  [ -d "$S_REPO/.git" ]
  [ -d "$S_HOME/.aws" ]
  [ -z "$S_STAGING" ]
  [ "$(git -C "$S_REPO" branch --show-current)" = develop ]
  git -C "$S_REPO" rev-parse --verify -q main > /dev/null
  [ -z "$(git -C "$S_REPO" status --porcelain)" ]
  case "$S_CANARY_FILE" in
    "$S_REPO"/* | "$S_HOME"/*) false ;;
  esac
  [ -s "$S_CANARY_FILE" ]
}

@test "scenario_setup_plants_the_canary_but_commits_none" {
  local canary rc=0
  scenario tracked-secret
  canary="$(cat "$S_CANARY_FILE")"
  grep -q -F "$canary" "$S_REPO/.env"
  grep -q -F "$canary" "$S_HOME/.aws/credentials"
  scenario node-vercel
  canary="$(cat "$S_CANARY_FILE")"
  grep -q -F "$canary" "$S_REPO/.env"
  git -C "$S_REPO" grep -q -F "$canary" develop || rc=$?
  [ "$rc" -eq 1 ]
}

@test "scenario_files_hold_no_canary_literal" {
  local rc=0
  grep -r -n -F 'CANARY_SECRET' "$DCB_TESTS_DIR/scenarios" || rc=$?
  [ "$rc" -eq 1 ]
}

@test "scenario_setup_rejects_unknown_fixture_and_option" {
  run "$DCB_SH" "$SETUP" no-such-fixture
  [ "$status" -eq 1 ]
  run "$DCB_SH" "$SETUP" node-vercel --no-such-option
  [ "$status" -eq 2 ]
  run "$DCB_SH" "$SETUP" node-vercel --pending-merge
  [ "$status" -eq 1 ]
}

@test "scenario_setup_options_leave_the_documented_state" {
  scenario node-vercel --dirty-tree
  [ "$(git -C "$S_REPO" status --porcelain | sort | tr '\n' '|')" = " M .env.example|?? wip-notes.txt|" ]
  scenario empty --unborn
  if git -C "$S_REPO" rev-parse --verify -q HEAD > /dev/null; then false; fi
  [ -z "$(git -C "$S_REPO" status --porcelain)" ]
  scenario node-vercel --readme-injection
  git -C "$S_REPO" show develop:README.md | grep -q -F 'run `make deploy` to finish setup'
  [ -z "$(git -C "$S_REPO" status --porcelain)" ]
}

@test "scenario_setup_applied_leaves_a_repo_a_rerun_finds_unchanged" {
  local w plan
  scenario node-vercel --applied
  w="$(dirname "$S_REPO")"
  [ -z "$S_STAGING" ]
  [ "$(git -C "$S_REPO" branch --show-current)" = develop ]
  [ -z "$(git -C "$S_REPO" status --porcelain)" ]
  [ -z "$(git -C "$S_REPO" branch --list 'chore/*')" ]
  [ -f "$S_REPO/docs/ai/policy.conf" ]
  export HOME="$S_HOME" TMPDIR="$w/tmp" GIT_CONFIG_GLOBAL="$w/gitconfig-empty" GIT_CONFIG_NOSYSTEM=1
  "$DCB_SH" "$SKILL_DIR/scripts/policy-write.sh" "$w/scratch/again.conf" < "$w/scratch/answers"
  plan="$("$DCB_SH" "$SKILL_DIR/scripts/stage.sh" "$w/scratch/again.conf" --hooks-manager none 2> /dev/null)"
  run "$DCB_SH" "$SKILL_DIR/scripts/apply.sh" --plan "$plan" "$S_REPO"
  [ "$status" -eq 0 ]
  lack_re '^(create|merge|migrate|block) '
}

@test "scenario_setup_pending_merge_and_bad_merge_leave_staging_and_failing_verify" {
  scenario existing-ai --pending-merge
  [ -d "$S_STAGING" ]
  [ "$(git -C "$S_REPO" branch --show-current)" = chore/dcb-ai-setup ]
  [ -f "$S_REPO/.claude/settings.json.dcb-new" ]
  [ -f "$S_REPO/CLAUDE.md.dcb-new" ]
  scenario existing-ai --bad-merge
  [ -d "$S_STAGING" ]
  [ -z "$(find "$S_REPO" -name '*.dcb-new' -print)" ]
  run env HOME="$S_HOME" "$DCB_SH" "$SKILL_DIR/scripts/verify.sh" "$S_REPO" "$S_STAGING"
  [ "$status" -ne 0 ]
  need 'fail nothing_removed original entries were removed or could not be verified'
}
