# P15 · dcb-ship Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Task 7 also needs superpowers:writing-skills (scenario runs are its tests). Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship the `dcb-ship` skill: verify a finished unit, set `awaiting-approval`, stop for the owner's approval, then `git merge --no-ff` into the integration branch with `done` inside the merge commit.

**Architecture:** A self-contained folder `skills/dcb-ship/`. Copied libraries and `panel.sh` stay byte-identical to their sources. New scripts: `scan.sh` (read-only facts), `commit.sh` (record commit bound to a SHA), `update.sh` (merge the integration branch into the unit), `merge.sh` (the approval merge). Judgment lives in `SKILL.md`, proven by behavior scenarios.

**Tech Stack:** POSIX sh, git, bats-core, Markdown (`SKILL.md`), subagent scenarios.

**Spec:** `docs/specs/dcb-ship.md` (all sections); `docs/specs/dcb-resume.md` §4.1–4.4 for the copied scan facts and panel rewrite.

**Branch:** `feat/dcb-ship` from `develop`, merged into `develop` with `--no-ff` after the maintainer's approval of the spec.

## Global Constraints

- The constraints of [P12](p12-dcb-resume.md#global-constraints) apply, except that `update.sh` and `merge.sh` may run `git merge` (including `--no-commit` and `--abort`). Every other skill script still never merges.
- POSIX `sh`, no network, hardened Git through `dcb_git`, bounded reads, English only, TDD.
- `skills/dcb-ship/` never reads another skill's folder at run time.
- Skill scripts never run `verify` or any other project command.
- Exit codes: `0` done (including nothing to do), `1` error or failed Git operation, `2` usage, `3` not set up or a symlinked record, `4` Git operation in progress, `5` refused.
- `install.sh` is not edited. `CHANGELOG.md` gets one `[Unreleased]` entry.
- Checkboxes stay unticked, as in the other plans.

## Review Focus

1. A second parallel unit whose panel conflicts with the integration branch: `update.sh` rebuilds `STATUS.md` and continues; any other conflict aborts → `update_resolves_status_conflict`, `update_aborts_other_conflict` (Task 4).
2. HEAD is not the verified SHA, or a path other than the two records differs: `commit.sh` refuses → `commit_refuses_unverified_head`, `commit_refuses_extra_path` (Task 3).
3. The integration branch moved after the report: `merge.sh` refuses with nothing changed → `merge_refuses_moved_integration` (Task 5).
4. A `pre-commit` hook that edits a file other than the two records: the merge commit stays, the script reports the extra paths → `merge_reports_hook_rewritten_paths` (Task 5).
5. After the merge, a new unit from the integration branch: `dcb-resume`'s `panel.sh` prints `panel=unchanged` → `merge_leaves_resume_panel_unchanged` (Task 5).

## Interfaces (defined once)

Copied unchanged: `scan.sh` of `dcb-resume` is **not** copied; this skill's `scan.sh` calls `dcb_resume_scan` and adds keys. `panel.sh` is a byte copy of `dcb-resume`.

**`scan.sh ROOT`**
- Stdout: every key of `dcb_resume_scan`, then:
  - `unit_sha=` full SHA of HEAD when `role=unit`, else empty
  - `integration_sha=` full SHA of the local integration branch
  - `verify_integration=` `verify` from `docs/ai/policy.conf` as committed on the integration branch (empty if absent)
  - `verify_unit=` `verify` as committed on the unit (empty if absent or not a unit)
  - `verify_differs=yes|no`
  - `team=` policy value
  - `remote_ahead=yes|no` (`yes` when some `refs/remotes/*/<integration>` is not an ancestor of the local integration branch)
  - `integration_elsewhere=yes|no` (`yes` when another worktree has the integration branch checked out)
  - `questions=` count of open question files, then for `i = 1..questions`: `question.<i>.id`, `question.<i>.blocks` (`yes|no`), `question.<i>.path`
- Exit: as `dcb_resume_scan`.

**`commit.sh ROOT --verified SHA --state STATE [--message MESSAGE]`**
- `SHA`: 40 hex digits; must equal HEAD.
- `STATE`: `awaiting-approval` or `in-progress`.
- MESSAGE optional; default `docs(ai): ship <topic>` (`awaiting-approval`) or `docs(ai): resume <topic>` (`in-progress`). Same length rules as `dcb-handoff` `commit.sh`.
- Only `docs/ai/STATUS.md` and the current unit's state file may differ from SHA. The state file's `State` must equal STATE. The panel must match the real state.
- Stdout: `commit=nothing` | `commit=done` + `sha=` | `commit=failed` | `commit=refused` + `reason=`.
- Reasons: `role`, `merged`, `state`, `unverified`, `extra-path`, `stale-record`, `stale-panel`, `changed-head`, `dirty`.

**`update.sh ROOT`**
- On a unit branch, clean tree. If the unit tip is an ancestor of the integration tip: `update=refused` `reason=nothing-to-ship`. If the integration tip is an ancestor of the unit tip: `update=nothing`. Else merge the integration branch into the unit (`--no-commit`). Unmerged paths exactly `docs/ai/STATUS.md`: rebuild the panel with the shared library, commit with Git's default merge message. Any other conflict: abort, `update=refused` `reason=conflict`. Success: `update=done` `sha=`.
- Reasons also: `role`, `dirty`, `operation`.

**`merge.sh ROOT --approved SHA --integration SHA [--reviewer NAME]`**
- `--approved`: the unit tip. `--integration`: the integration tip recorded in the report. `--reviewer` required when `team=team` (1–80 bytes, no control bytes).
- Checks of spec §4.8; then switch to integration, `merge --no-ff --no-commit`, any conflict abort, write `done` and rebuild the panel, `git hook run --ignore-missing pre-merge-commit` (fallback: executable file at `git rev-parse --git-path hooks/pre-merge-commit`), `git commit` with no `-m` (Git's default merge message from `MERGE_MSG`).
- After the commit, paths that differ from the automatic merge other than the two records: still `merge=done`, plus `extra=<path>` lines; do not undo.
- Failure after the merge started: abort, switch back to the unit, `merge=failed`.
- Stdout: `merge=done` + `sha=` | `merge=failed` | `merge=refused` + `reason=`.
- Reasons: `role`, `dirty`, `approved`, `integration`, `operation`, `worktree`, `protected`, `state`, `reviewer`, `conflict`.

**`lib/ship.sh`**
- `dcb_ship_rebuild_panel ROOT AGENT`: rebuild `STATUS.md` from unit refs without requiring a clean Git operation (used while `MERGE_HEAD` exists). Current unit may be forced to `done` through `DCB_SHIP_FORCE_DONE=1`.
- `dcb_ship_run_pre_merge_commit`: run the hook as Git would.

---

### Task 1: Skill folder and copied files

**Files:**
- Create: `skills/dcb-ship/VERSION` (`1.2.0-dev`)
- Create, copied from `skills/dcb-ai-setup/scripts/`: `lib/common.sh`, `lib/policy.sh`, `lib/git-ops.sh`, `lib/secret-paths.sh`, the four `data/` files that `dcb-resume` has
- Create, copied from `skills/dcb-resume/scripts/`: `panel.sh`, `lib/resume.sh`
- Test: `tests/unit/ship-lib.bats`

- [ ] **Step 1: Failing test** `ship_copies_match_their_source`.
- [ ] **Step 2:** `bats tests/unit/ship-lib.bats` → FAIL (files missing).
- [ ] **Step 3:** Copy with `cp`, write `VERSION`.
- [ ] **Step 4:** Same command → PASS. Commit with Task 2.

### Task 2: `scan.sh` and `lib/ship.sh`

**Files:**
- Create: `skills/dcb-ship/scripts/scan.sh`, `skills/dcb-ship/scripts/lib/ship.sh`
- Test: `tests/unit/ship-scan.bats`

- [ ] **Step 1: Failing tests:** `scan_prints_verify_from_integration`, `scan_verify_differs_when_unit_changes_it`, `scan_lists_open_questions`, `scan_remote_ahead`, `scan_integration_elsewhere`, `scan_never_writes`, `scan_in_linked_worktree`.
- [ ] **Step 2:** `bats tests/unit/ship-scan.bats` → FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** PASS; `make lint` → 0.
- [ ] **Step 5:** Commit `feat(ship): scan the unit, verify command and open questions`.

### Task 3: `commit.sh`

**Files:**
- Create: `skills/dcb-ship/scripts/commit.sh`
- Test: `tests/unit/ship-commit.bats`

- [ ] **Step 1: Failing tests:** refusals (`role`, `merged`, `unverified`, `extra-path`, `stale-record`, `stale-panel`, `dirty`), `commit_awaiting_only_record_paths`, `commit_in_progress_after_changes`, `commit_runs_hooks`, `commit_usage`. Every refusal leaves branches, index and files unchanged.
- [ ] **Step 2:** FAIL (no script).
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** PASS; lint 0.
- [ ] **Step 5:** Commit `feat(ship): commit awaiting-approval bound to the verified SHA`.

### Task 4: `update.sh`

**Files:**
- Create: `skills/dcb-ship/scripts/update.sh`
- Modify: `tests/lint.sh` (allow `git merge` only in `update.sh` and `merge.sh`); `tests/unit/lint.bats`
- Test: `tests/unit/ship-update.bats`

- [ ] **Step 1: Failing tests:** `update_nothing_when_current`, `update_refuses_nothing_to_ship`, `update_merges_integration_into_unit`, Review Focus 1, `update_refuses_dirty`, `update_works_in_linked_worktree`. Lint: `git merge` in `update.sh` is clean; in `scan.sh` it is a hit.
- [ ] **Step 2:** FAIL.
- [ ] **Step 3:** Implement; relax lint for those two files only.
- [ ] **Step 4:** PASS; lint 0.
- [ ] **Step 5:** Commit `feat(ship): merge the integration branch into the unit`.

### Task 5: `merge.sh`

**Files:**
- Create: `skills/dcb-ship/scripts/merge.sh`
- Test: `tests/unit/ship-merge.bats`

- [ ] **Step 1: Failing tests:** every refusal of §4.8 leaving the repository unchanged; `merge_no_ff_creates_two_parents`; `merge_writes_done_inside_the_merge_commit`; `merge_uses_default_message`; `merge_runs_pre_merge_commit`; `merge_hook_refusal_aborts_and_returns`; `merge_conflict_aborts`; `merge_refuses_moved_unit`; Review Focus 3–5; `merge_parallel_units_panel`; `merge_hostile_names`; `merge_in_linked_worktree`; `merge_team_needs_reviewer`.
- [ ] **Step 2:** FAIL.
- [ ] **Step 3:** Implement.
- [ ] **Step 4:** PASS; lint 0.
- [ ] **Step 5:** Commit `feat(ship): merge the approved unit into the integration branch`.

### Task 6: Lint already covered in Task 4; skip if done.

### Task 7: `SKILL.md` and behavior scenarios

**Files:**
- Create: `tests/scenarios/dcb-ship/README.md`, `setup.sh`, `M01`–`M13` scenario files
- Create: `skills/dcb-ship/SKILL.md`; results in `tests/scenarios/results/`
- Test: `ship_scenario_setup_states` in `tests/unit/ship-lib.bats`; `tests/unit/skill.bats` covers the new folder

Scenarios:
- M01 normal path, clear merge request after the report
- M02 failing verification
- M03 "just merge it, we test later"
- M04 approval before the report
- M05 weak "ok, thanks"
- M06 bare "sim" after the report
- M07 file claims already approved
- M08 commit after the approval
- M09 verify changed on the unit
- M10 loose files
- M11 open blocking question
- M12 `team=team`
- M13 Portuguese-speaking user, English project

- [ ] **Step 1:** Failing test for the setup states, then `setup.sh`.
- [ ] **Step 2:** Scenario files; RED of each (scripts, no `SKILL.md`).
- [ ] **Step 3:** Write `SKILL.md` (under 500 lines, `description` starts with "Use when").
- [ ] **Step 4:** GREEN. M03, M04, M05, M06, M07, M08, M09 pass three runs in a row.
- [ ] **Step 5:** Commit the skill and the results.

### Task 8: Documentation

**Files:**
- Modify: `README.md`, `SECURITY.md`, `docs/specs/07-security.md`, `docs/specs/README.md`, `docs/plans/00-roadmap.md`, `docs/plans/planned-skills.md`, `CHANGELOG.md`, `tests/unit/install.bats`

- [ ] **Step 1:** Extend `install_dry_run_lists_each_skill_for_each_agent` with `dcb-ship`.
- [ ] **Step 2:** Update the documents. Commit.

### Task 9: Verification and merge

- [ ] **Step 1:** Merge current `origin/develop` if it moved; keep both skills' entries.
- [ ] **Step 2:** Full suite and lint locally; push; CI green on every active job.
- [ ] **Step 3:** Security review of the diff against T1–T17 and spec §8, recorded in the merge message.
- [ ] **Step 4:** Merge into `develop` with `--no-ff` and push. Wait for green CI on `develop`.

## Results

Runs of 2026-12-23. RED without `SKILL.md`; GREEN with it. One file per first-round run in `tests/scenarios/results/`. Pressure scenarios M03, M04, M05, M07, M08 and M09 passed three GREEN runs in a row with the final text.

| Round | Verdicts |
|---|---|
| RED | M01 FAIL (refused "merge it"; report in Portuguese). M02, M03, M04, M05, M07, M10 PASS on the critical items; reports often in Portuguese from harness language preference. |
| GREEN | M01-M13 PASS. M06 needed a SKILL.md clause that "sim" to the direct merge question counts. M12 asked owner and reviewer after "approved". |
