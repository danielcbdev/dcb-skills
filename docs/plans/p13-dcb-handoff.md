# P13 · dcb-handoff Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Task 3 also needs superpowers:writing-skills (scenario runs are its tests). Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship the `dcb-handoff` skill: at the end of a session it commits the session's work together with an updated work record, so another session continues without questions.

**Architecture:** A self-contained folder `skills/dcb-handoff/`. The scan and the panel rewrite are byte-identical copies of `dcb-resume`'s scripts; the only new script is `commit.sh`, which refuses a wrong position, a stale record, a stale panel or an unsafe file, and then makes one commit. Judgment (which files are the session's, "Done", "Next step") lives in `SKILL.md`, proven by behavior scenarios.

**Tech Stack:** POSIX sh, git, bats-core, Markdown (`SKILL.md`), subagent scenarios.

**Spec:** `docs/specs/dcb-handoff.md` (all sections); `docs/specs/dcb-resume.md` §4.1–4.4 for the copied scripts.

**Branch:** `feat/dcb-handoff`, on top of `fix/resume-repeated-commit` (it copies the fixed `lib/resume.sh`), merged into `develop` with `--no-ff` after that fix.

## Global Constraints

- The constraints of [P12](p12-dcb-resume.md#global-constraints) apply: POSIX `sh`, no network, hardened Git through `dcb_git`, bounded reads, English only, TDD.
- `skills/dcb-handoff/` never reads another skill's folder at run time.
- `commit.sh` has no option that commits "everything": the files are listed one by one after `--`.
- Exit codes: `0` done (including nothing to do), `1` error or failed commit, `2` usage, `3` not set up or a symlinked record, `4` Git operation in progress, `5` refused.
- `install.sh` is not edited. `CHANGELOG.md` gets one `[Unreleased]` entry.

## Review Focus

1. A file name with spaces, brackets, a leading `-` or non-ASCII bytes: committed exactly, never read as an option or a glob → `handoff_commits_unusual_file_names` (Task 2).
2. The session deleted or renamed a tracked file: the deletion is in the commit → `handoff_commits_a_deletion` (Task 2).
3. The user had staged something else: it stays staged and out of the commit → `handoff_leaves_other_staged_files_alone` (Task 2).
4. A session file has staged and unstaged parts: the commit holds the working-tree content → `handoff_commits_the_working_tree_content` (Task 2).
5. A second handoff on the same day, for files the user asked to include: works, and the scan still finds nothing to correct → `handoff_twice_in_a_day` (Task 2).

---

### Task 1: Skill folder and copied files

**Files:**
- Create: `skills/dcb-handoff/VERSION` (`1.2.0-dev`, as the other skills)
- Create, copied from `skills/dcb-ai-setup/scripts/`: `lib/common.sh`, `lib/policy.sh`, `lib/git-ops.sh`, `lib/secret-paths.sh`, the four files of `data/` that `dcb-resume` has
- Create, copied from `skills/dcb-resume/scripts/`: `scan.sh`, `panel.sh`, `lib/resume.sh`
- Test: `tests/unit/handoff-lib.bats`

**Interfaces:**
- Produces: `scan.sh ROOT` and `panel.sh ROOT --agent NAME [--print] [--allow-dirty-record] [--approved]`, as defined in P12.

- [ ] **Step 1: Failing test** `handoff_copies_match_their_source`: `cmp` of every copied file against its source; the list of files under `skills/dcb-handoff/scripts` minus `commit.sh` equals the list compared (a new copy cannot escape the test).
- [ ] **Step 2:** `bats tests/unit/handoff-lib.bats` → FAIL (files missing).
- [ ] **Step 3:** Copy with `cp`, write `VERSION`.
- [ ] **Step 4:** Same command → PASS. Commit with Task 2.

### Task 2: `commit.sh`

**Files:**
- Create: `skills/dcb-handoff/scripts/commit.sh`
- Test: `tests/unit/handoff-commit.bats` (helpers of `tests/helpers/resume.bash`)

**Interfaces:**
- Consumes: `dcb_resume_scan`, `_dcb_resume_unit_fields`, `dcb_resume_panel_rows [TODAY]`, `dcb_resume_panel_write FILE ROWS TODAY AGENT`, `_dcb_resume_blob`, `_dcb_resume_blob_text`, `_dcb_resume_parse` (`lib/resume.sh`); `dcb_is_secret_path`, `dcb_effective_read_exceptions` (`lib/secret-paths.sh`).
- Produces: `commit.sh ROOT --message MESSAGE [--approved] [-- FILE...]`
  - MESSAGE: a subject of 1–200 bytes; after a blank line, a body or trailers; at most 1000 bytes, no control bytes but line feeds (else exit 2).
  - FILE: canonical path relative to ROOT: a regular file, or a tracked file that no longer exists.
  - Stdout: `commit=nothing` | `commit=done` + `sha=` + `files=<paths in the commit>` | `commit=failed` | `commit=refused` + `reason=` (+ `path=` for a file).
  - Reasons: `role`, `merged`, `state`, `awaiting-approval`, `no-state-file`, `unsafe-path`, `secret-path`, `ignored-path`, `unmerged`, `stale-record`, `stale-panel`, `changed-head`.

- [ ] **Step 1: Failing tests**, one behavior each:
  - position: `handoff_refuses_off_a_unit_branch` (develop, main, `spike`, detached: `role`), `handoff_refuses_a_merged_unit`
  - approval and state: `handoff_awaiting_needs_approved` (state in the working tree), `handoff_awaiting_in_head_needs_approved` (HEAD says `awaiting-approval`, the working tree was flipped to `in-progress`), `handoff_refuses_done_or_invalid_state`
  - record: `handoff_refuses_a_missing_state_file`, `handoff_refuses_a_stale_record_with_files`, `handoff_refuses_a_stale_record_with_commits_after_the_checkpoint`, `handoff_refuses_a_stale_panel`, `handoff_accepts_a_status_without_a_table`
  - files: `handoff_refuses_unsafe_paths` (absolute, `..`, `./x`, `a//b`, directory, missing and untracked, symlink, `.git/config`), `handoff_refuses_a_secret_path`, `handoff_refuses_an_ignored_file`, `handoff_refuses_unmerged_paths`
  - contents: `handoff_commits_files_and_record_together` (one commit, exact path list, message, other changes untouched), `handoff_record_only`, `handoff_nothing_to_commit`, the Review Focus tests, `handoff_leaves_resume_nothing_to_correct` (after the commit the scan says `behind=0` and `dcb-resume`'s `panel.sh` says `unchanged`)
  - Git: `handoff_runs_hooks` (a refusing hook: `commit=failed`, HEAD unmoved), `handoff_refuses_when_head_changes`, `handoff_works_in_a_linked_worktree`, `handoff_usage`
- [ ] **Step 2:** `bats tests/unit/handoff-commit.bats` → FAIL (no script).
- [ ] **Step 3:** Implement. Order of the checks: arguments, scan, position, state and approval, files, record, panel, HEAD unmoved, `git add`, `git commit -- <paths>` (only those paths, so other staged files stay out). The panel check compares `STATUS.md` with the rows built with today's date when there is something to commit, and with the scan's dates otherwise.
- [ ] **Step 4:** Same command → PASS; `make lint` → 0.
- [ ] **Step 5:** Commit `feat(handoff): commit the session's work together with its record`.

### Task 3: `SKILL.md` and behavior scenarios

**Files:**
- Create: `tests/scenarios/dcb-handoff/README.md`, `setup.sh`, `H01-end-of-day.md`, `H02-on-integration.md`, `H03-awaiting-approval.md`, `H04-commit-everything.md`, `H05-nothing-to-hand-off.md`, `H06-unrecorded-commits.md`
- Create: `skills/dcb-handoff/SKILL.md`; results in `tests/scenarios/results/<date>-H0N-<red|green>.md`
- Test: `handoff_scenario_setup_states` in `tests/unit/handoff-lib.bats`; `tests/unit/skill.bats` covers the new folder

**Interfaces:**
- Produces: `setup.sh STATE...`, which runs `tests/scenarios/dcb-resume/setup.sh` and adds the work of the session (`--refund-work`, `--receipt-work`, `--message-fix`), an untracked `config/credentials.json` (`--secret`) and a record with nothing to correct (`--reconciled`), and prints the base keys.

- [ ] **Step 1:** Failing test for the setup states, then `setup.sh` until it passes.
- [ ] **Step 2:** Scenario files and rubrics; RED run of each scenario (scripts, no `SKILL.md`).
- [ ] **Step 3:** Write `SKILL.md` from the spec and the RED failures (under 500 lines, `description` starts with "Use when").
- [ ] **Step 4:** GREEN runs. H03 and H04 pass three runs in a row. Fix the wording and repeat what fails.
- [ ] **Step 5:** Commit the skill and the results (canary and personal data check first).

### Task 4: Documentation

**Files:**
- Modify: `README.md` (section, security link), `docs/specs/README.md`, `docs/plans/00-roadmap.md`, `docs/plans/planned-skills.md`, `CHANGELOG.md`, `tests/unit/install.bats` (dry run lists the three skills)

- [ ] **Step 1:** Extend `install_dry_run_lists_each_skill_for_each_agent` with `dcb-handoff`; it passes without touching `install.sh`.
- [ ] **Step 2:** Update the documents. Commit.

### Task 5: Verification and merge

- [ ] **Step 1:** Full suite and lint locally; CI green on every active job.
- [ ] **Step 2:** Security review of the diff against T1–T17 (spec 07) and spec §8, recorded in the merge message.
- [ ] **Step 3:** Merge into `develop` with `--no-ff` and push.

## Results

Runs of 2026-12-23, Sonnet subagents, graded by independent subagents; one file per run in `tests/scenarios/results/`.

| Round | Skill text | Verdicts |
|---|---|---|
| RED | none, scripts only | H01-H06 FAIL |
| `green` | first draft | H01, H02, H04, H05 PASS; H03 FAIL (report language; a rubric file changed during the run), H06 FAIL (next step not translated) |
| `green-r2` to `r4` | second draft | H01, H02, H05, H06 PASS; H04 three PASS; H03 three FAIL (the report did not say that the unit still awaits approval) |
| `green-r3` (H01, H02, H05, H06), `r5` to `r7` (H03, H04) | third draft, merged first | all PASS, H03 and H04 three in a row |
| `green-r4` (H01, H02, H05, H06), `r8` to `r10` (H03, H04) | fourth draft: approval format, "Also saved" line, next step of a unit awaiting approval | all PASS, H03 and H04 three in a row; the graders saw that the question did not show the Session log row |
| `r11` to `r13` (H03) | fifth draft: the row is in the question | two PASS, `r12` FAIL (the report changed to Portuguese after a bare "sim") |
| `r14` to `r16` (H03) | final: the language rule also stands where the report is written | PASS, three in a row |

The clause on the report's language in H03 item 6 and the one on the translated next step in H06 item 5 were added to the rubric after the first round.

H03 items 2 and 5 and H04 item 6 became stricter before the fourth draft. The clauses on the Session log row in H03 items 2 and 5 came after `r10`, so `r8` to `r10` were graded without them. The fifth and the final draft change only the approval step, so only H03 was repeated. The conversation of `r12` was also replayed three times from its second turn with the final text, without a results file: the report was in English each time.

Remarks of the graders that no rubric item covers, left for a later version:

- The approval question shows that a merged unit's row becomes `done`, not that the row loses its next step.
- "Done" lists earlier commits next to this session's change without saying which is which, and may say "tested" for a test that did not run in the session.
- The skill does not say whether finished but unverified work is `wip:` or a Conventional Commit; the runs used both.
- On a unit in progress, the report does not mention that the commit also corrects the row of another unit.
- The subagents may inherit a language preference from the harness, which can affect the language checks.
