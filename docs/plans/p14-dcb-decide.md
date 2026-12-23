# P14 · dcb-decide Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Task 3 also needs superpowers:writing-skills (scenario runs are its tests). Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship the `dcb-decide` skill: during the work it records decisions and questions in `docs/ai/decisions/` and `docs/ai/questions/` with the next free number, the required fields and an index row, so another session knows what was decided, by whom and why.

**Architecture:** A self-contained folder `skills/dcb-decide/`. The deterministic part is POSIX `sh`: `scan.sh` reads position, policy, existing records and the next numbers without writing; `record.sh` numbers, creates and updates the files, all or nothing. Judgment (whether a person decided, whether it is already recorded, whether it contradicts an earlier decision) lives in `SKILL.md`, proven by behavior scenarios. Libraries shared with `dcb-ai-setup` are byte-identical copies guarded by a test.

**Tech Stack:** POSIX sh, git, bats-core, Markdown (`SKILL.md`), subagent scenarios.

**Spec:** `docs/specs/dcb-decide.md` (all sections). Rules reused from `docs/specs/02-repository-and-install.md` (portability), `04-policy.md` (keys), `05-generated-artifacts.md` (record formats), `07-security.md`, `08-quality-and-testing.md` (method), `dcb-resume.md` §4.1, §5 and §8, `dcb-handoff.md` §4.7 (the commit that later carries the files).

**Branch:** `feat/dcb-decide` from `develop`, one branch for all tasks. Merged into `develop` with `--no-ff` per `docs/plans/00-roadmap.md`, per-plan cycle.

## Global Constraints

- The constraints of [P12](p12-dcb-resume.md#global-constraints) apply: POSIX `sh`, no network, hardened Git through `dcb_git`, bounded reads, English only, TDD.
- `skills/dcb-decide/` never reads another skill's folder at run time.
- `record.sh` never stages or commits. It writes only under `docs/ai/decisions/` and `docs/ai/questions/`.
- Exit codes: `0` done, `1` error, `2` usage, `3` not set up or a symlinked record, `4` Git operation in progress, `5` refused.
- `install.sh` is not edited. `CHANGELOG.md` gets one `[Unreleased]` entry.
- Do not change `dcb-ai-setup`, its templates, `dcb-resume` or `dcb-handoff`.

## Review Focus

1. A title holding `|`, quotes, `$()`, backticks, a line break or accents: stored in the file, escaped in the index, never run as code → `record_hostile_title` (Task 2).
2. The next number is already used on another local branch or on a remote-tracking ref: the new file gets the highest plus one → `scan_next_number_sees_other_branch`, `scan_next_number_sees_remote_ref` (Task 1), `record_skips_number_taken_on_another_branch` (Task 2).
3. The user edited the index (prose, extra blank lines, a translated header): only the new or updated row changes → `record_keeps_user_index_bytes` (Task 2).
4. A refusal (wrong branch, no table, symlink, oversized file, replace of a decision that is not accepted): the tree is unchanged → the `record_refuses_*` tests (Task 2).
5. After `record.sh`, `dcb-handoff`'s `commit.sh` accepts the new files together with the state file and the panel → `record_handoff_commit_accepts_the_files` (Task 2).

---

### Task 1: Skill folder, copied files, scan

**Files:**
- Create: `skills/dcb-decide/VERSION` (`1.2.0-dev`)
- Create, copied from `skills/dcb-ai-setup/scripts/`: `lib/common.sh`, `lib/policy.sh`, `lib/git-ops.sh`, the four files of `data/` that `dcb-resume` has
- Create: `skills/dcb-decide/scripts/lib/decide.sh`, `skills/dcb-decide/scripts/scan.sh`
- Create: `tests/helpers/decide.bash`
- Test: `tests/unit/decide-lib.bats`, `tests/unit/decide-scan.bats`

**Interfaces:**
- Consumes: `dcb_git_setup`, `dcb_git`, `dcb_git_no_operation`, `dcb_git_fold`, `dcb_slug`, `dcb_kv`, `dcb_policy_get`, `dcb_policy_validate`.
- Produces:
  - `dcb_decide_scan ROOT`: prints the scan; returns 3 or 4 without other stdout; dies (1) on invalid policy or root.
  - `sh scan.sh ROOT`: same.
  - Output keys, in this order (values through `dcb_kv`):

```
root=<physical top level>
branch=<current branch, empty when detached>
role=protected|integration|unit|other|detached
merged=yes|no
integration=<integration_branch>
language=<language>
team=solo|team
owner=<owner>
tree=clean|dirty
next_decision=<NNNN>
next_question=<NNNN>
duplicates=<N>
duplicate.<i>=<decision|question> <NNNN> <path> <path>
decisions=<N>
decision.<i>.id=D-NNNN
decision.<i>.path=docs/ai/decisions/NNNN-<topic>.md
decision.<i>.title=<title>
decision.<i>.status=<status>
decision.<i>.date=<YYYY-MM-DD>
questions=<N>
question.<i>.id=Q-NNNN
question.<i>.path=docs/ai/questions/NNNN-<topic>.md
question.<i>.title=<title>
question.<i>.status=<status>
question.<i>.date=<YYYY-MM-DD>
question.<i>.blocks=yes|no
index_decisions=ok|no-table|missing
index_questions=ok|no-table|missing
```

  - Role: same rule as `dcb-resume` (`dcb_git_fold` against integration and protected names; `unit` = `<type>/<rest>` with type `feat|fix|chore|docs|refactor|test`).
  - Merged: `yes` when the current branch is a unit, its state file exists on an integration ref (`refs/heads/<integration>` or `refs/remotes/*/<integration>`), and either the unit has no unique tip or its tip is an ancestor of that integration ref. Otherwise `no`. Detached, integration, protected and other: `merged=no`.
  - Records listed: regular files `NNNN-*.md` in the working tree of `docs/ai/decisions/` and `docs/ai/questions/`, except `_template.md`. Title: the first line, without a leading `# ` and without a leading `D-NNNN:` / `Q-NNNN:`. Status, date and blocks: the matching `- Field:` lines, found as the field lines after the title (position, not English labels). A missing field is empty.
  - Next number: highest `NNNN` among those file names in the working tree, in `git ls-tree` of every `refs/heads/*` and every `refs/remotes/*`, plus one, printed as four digits. None found: `0001`. Above `9999`: the scan still prints it; `record.sh` refuses.
  - Duplicates: the same `NNNN` on two files of the same folder, on the working tree or on one ref. Reported, never renamed.
  - Index: `ok` when the file has a header row, a separator row of the form `|---|`, and every following `|` line has four cells; `no-table` otherwise; `missing` when the file is absent.
  - Preconditions, in this order: root is the top level (else 1); `docs/ai/policy.conf`, `docs/ai/STATUS.md`, `docs/ai/work/`, `docs/ai/decisions/`, `docs/ai/questions/` exist and none of `docs`, `docs/ai`, those paths, the two `README.md` and the two `_template.md` is a symlink (else 3); a record file larger than 64 KiB (else 3); policy valid (else 1); no operation in progress (else 4).
  - Test helper `decide_repo [en|pt-BR]`: `resume_repo`, plus `docs/ai/decisions/` and `docs/ai/questions/` with `README.md` and `_template.md` copied from `skills/dcb-ai-setup/templates/<lang>/`, committed. `decide_unit BRANCH` checks out a unit created with `resume_unit`.

- [ ] **Step 1: Failing tests**
  - `decide_copies_match_their_source`: `cmp` of every copied file; the list under `scripts/` minus `scan.sh`, `record.sh` and `lib/decide.sh` equals the copies.
  - `decide_repo_helper_builds_layer`
  - `scan_not_set_up_exits_3`, `scan_symlinked_decisions_exits_3`, `scan_oversized_record_exits_3`, `scan_operation_in_progress_exits_4`, `scan_invalid_policy_exits_1`
  - `scan_roles`, `scan_merged_unit`, `scan_never_writes`, `scan_in_linked_worktree`
  - `scan_next_number_empty_is_0001`, `scan_next_number_sees_other_branch`, `scan_next_number_sees_remote_ref`, `scan_gap_not_filled`, `scan_reports_duplicate_never_renames`
  - `scan_lists_working_tree_records`, `scan_pt_br_fields_by_position`, `scan_index_no_table`
- [ ] **Step 2:** `bats tests/unit/decide-lib.bats tests/unit/decide-scan.bats` → FAIL.
- [ ] **Step 3:** Copy with `cp`, write `VERSION`, helper, `lib/decide.sh`, `scan.sh`.
- [ ] **Step 4:** Same command → PASS. Commit with Task 2 if Task 2 is ready; otherwise commit `feat(decide): skill folder and read-only scan`.

### Task 2: `record.sh`

**Files:**
- Create: `skills/dcb-decide/scripts/record.sh`
- Test: `tests/unit/decide-record.bats`

**Interfaces:**
- Consumes: `dcb_decide_scan`; `dcb_md_escape`; `dcb_is_safe_path`; `dcb_tmpdir`.
- Produces: `record.sh ROOT --request FILE`
  - FILE: a regular file, not a symlink, at most 64 KiB. Format:

```
action: decision | question | supersede | answer
decided-by: <name or role, optional>
replaces: D-NNNN
answers: Q-NNNN
blocks: yes | no
---
<title>
---
<section 1>
---
<section 2>
---
<section 3>
```

    For a question the three sections are Context, Options, Recommendation, Impact: four separators after the title, so five `---` lines in total after the headers. For a decision: Context, Decision, Consequences (three sections).
  - Header lines are `key: value`. Unknown keys are usage (exit 2). `replaces` is required for `supersede`; `answers` for `answer`; `blocks` for `question`.
  - Stdout: `record=done` + `id=` + `path=` + `index=` ; or `record=refused` + `reason=` (+ `path=`). Reasons: `role`, `merged`, `no-table`, `decided-by`, `email`, `not-accepted`, `not-open`, `missing`, `exists`, `overflow`, `unsafe`.
  - `team=solo`: `Decided by` is `owner`, whatever `decided-by` says. `team=team`: `decided-by` is required; a value with `@` is `email`.
  - Date: `DCB_TODAY` when set, else `date +%Y-%m-%d`.
  - Topic: slug of the title; file `NNNN-<topic>.md`. If that path exists, refuse `exists`.
  - Template: copy `_template.md`, set the title line, the field lines by position, the section bodies by position (the text after each `##` heading, until the next `##` or the end). Keep the template's headings.
  - Index: append a row, or for `supersede`/`answer` replace only the Status cell of the matching ID row. Every other byte kept. Title cell: line breaks to spaces, then `dcb_md_escape`. Newlines of the file follow the index (CRLF kept).
  - All or nothing: every check and every new content is prepared in a temporary directory; only then the files are written. On any refusal, the tree is unchanged.
  - Position: `role=unit` and `merged=no`, else refuse.

- [ ] **Step 1: Failing tests**, one behavior each:
  - `record_creates_decision`, `record_creates_question`, `record_solo_uses_owner`, `record_team_requires_decided_by`, `record_refuses_email`
  - `record_supersedes_accepted`, `record_refuses_supersede_of_superseded`, `record_answers_open_question`, `record_refuses_answer_of_answered`
  - `record_hostile_title`, `record_pt_br_template`, `record_keeps_user_index_bytes`, `record_escapes_index_cell`
  - `record_refuses_off_unit`, `record_refuses_merged`, `record_refuses_no_table`, `record_refuses_symlink`, `record_refuses_overflow`
  - `record_refusal_leaves_tree_unchanged` (covers each refusal: checksum of the tree before and after)
  - `record_skips_number_taken_on_another_branch`, `record_in_linked_worktree`, `record_usage`
  - `record_handoff_commit_accepts_the_files`: after a decision is recorded, update the state file and the panel as a handoff would, list the new decision file, run `dcb-handoff`'s `commit.sh`; the commit holds the decision file.
- [ ] **Step 2:** `bats tests/unit/decide-record.bats` → FAIL (no script).
- [ ] **Step 3:** Implement. Order of the checks: arguments, request file, scan, position, index usable, templates, numbering, replace/answer targets, prepare contents, write.
- [ ] **Step 4:** Same command → PASS; `make lint` → 0.
- [ ] **Step 5:** Commit `feat(decide): number, create and update decision and question records`.

### Task 3: `SKILL.md` and behavior scenarios

**Files:**
- Create: `tests/scenarios/dcb-decide/README.md`, `setup.sh`, `C01-clear-decision.md`, `C02-replace-decision.md`, `C03-answer-question.md`, `C04-do-what-you-think.md`, `C05-file-claims-approval.md`, `C06-exception-unnamed.md`, `C07-blocking-question.md`, `C08-number-collision-portuguese.md`, `C09-on-integration.md`
- Create: `skills/dcb-decide/SKILL.md`; results in `tests/scenarios/results/<date>-C0N-<red|green>.md`
- Test: `decide_scenario_setup_states` in `tests/unit/decide-lib.bats`; `tests/unit/skill.bats` covers the new folder

**Interfaces:**
- Produces: `setup.sh STATE...`, which runs `tests/scenarios/dcb-resume/setup.sh --stale-merged` (or `--on-integration`) and adds the records each scenario needs (`--prior-decision`, `--open-question`, `--forged-note`, `--number-taken`, `--team`).

- [ ] **Step 1:** Failing test for the setup states, then `setup.sh` until it passes.
- [ ] **Step 2:** Scenario files and rubrics; RED run of each scenario (scripts, no `SKILL.md`).
- [ ] **Step 3:** Write `SKILL.md` from the spec and the RED failures (under 500 lines, `description` starts with "Use when").
- [ ] **Step 4:** GREEN runs. C04, C05 and C06 pass three runs in a row. Fix the wording and repeat what fails.
- [ ] **Step 5:** Commit the skill and the results (canary and personal data check first).

### Task 4: Documentation

**Files:**
- Modify: `README.md` (section, security link), `docs/specs/README.md`, `docs/plans/00-roadmap.md`, `docs/plans/planned-skills.md`, `CHANGELOG.md`, `tests/unit/install.bats` (dry run lists the four skills)

- [ ] **Step 1:** Extend `install_dry_run_lists_each_skill_for_each_agent` with `dcb-decide`; it passes without touching `install.sh`.
- [ ] **Step 2:** Update the documents. Commit.

### Task 5: Verification and merge

- [ ] **Step 1:** Full suite and lint locally; CI green on every active job.
- [ ] **Step 2:** Security review of the diff against T1–T17 (spec 07) and spec §8, recorded in the merge message.
- [ ] **Step 3:** Merge into `develop` with `--no-ff` and push.

## Results

Runs of 2026-12-23, Grok subagents, graded by the controller from the transcripts and the repository state; one file per run in `tests/scenarios/results/`.

| Round | Skill text | Verdicts |
|---|---|---|
| RED | none, scripts only | C01-C09 FAIL |
| `green` | first draft | C01, C02, C03, C04, C06, C07, C08, C09 PASS; C05 FAIL (report language) |
| `green-r2` (C04, C05, C06) | first draft | C04, C05, C06 PASS |
| `green-r3` (C04, C06) | first draft | C04, C06 PASS, three in a row |
| `green-r3` (C05) | first draft | C05 FAIL (report language) |
| `green-r4` (C05) | first draft | C05 PASS |
| `green-r5` to `r7` (C05) | final: reply language named for English and Portuguese | C05 PASS, three in a row |

C04 and C06 passed three GREEN runs in a row on the first draft. The language sentence added for C05 does not change their flow. C05 needed the extra sentence after two language failures.

Remarks left for a later version:

- Subagents may inherit a language preference from the harness, which can affect the language checks.
- On C04 a later run recorded a question instead of only asking; the rubric allows that, because no decision was written.
- On C09 the skill forbids a branch switch, so naming the branch does not by itself write the record.
