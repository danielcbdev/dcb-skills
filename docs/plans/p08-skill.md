# P08 · SKILL.md and References Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:writing-skills for every step of this plan (it is TDD for documentation), with superpowers:executing-plans to track tasks. Do not write `SKILL.md` before Task 2 (baseline) is recorded. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Write the `dcb-ai-setup` skill so that any agent (Claude Code, Codex, Cursor) drives the scripts correctly, keeps every security invariant under pressure, and talks to the user in the user's language.

**Architecture:** `SKILL.md` (≤ 500 lines) holds the invariants, the 11-step flow with exact script commands, a rationalization table and red flags; heavier material lives in five `references/` files read on demand. Behavior is proven with subagent scenarios S1–S13 run first without the skill (RED) and then with it (GREEN), iterating until the discipline scenarios pass consistently.

**Tech Stack:** Markdown (Agent Skills format: YAML frontmatter `name`, `description`, `metadata.version`), subagents for scenarios, the P01–P07 scripts.

**Spec:** `docs/specs/03-skill-flow.md`, `docs/specs/06-agents.md`, `docs/specs/07-security.md` § The skill's own invariants, `docs/specs/08-quality-and-testing.md` § Skill behavior tests

**Branch:** `feat/p08-skill` from `develop` (after P07).

## Global Constraints

See `docs/plans/00-roadmap.md`. Additionally:
- `SKILL.md` and `references/*` in English. The skill instructs the agent to converse in the user's language.
- Frontmatter: `name: dcb-ai-setup`; `description` starts with "Use when", third person, ≤ 1024 chars, states triggers only (never summarizes the workflow); `metadata.version` = `VERSION`.
- References are linked directly from `SKILL.md` (one level deep); scripts are invoked as `sh <skill-dir>/scripts/<name>.sh`, where `<skill-dir>` is resolved by the agent from the skill's own location.
- Scenarios run only in temporary repositories with a fake HOME; never in a real project; never with network-reaching commands.

## Review Focus

1. The agent resolves the skill directory differently per agent (Claude: skill base dir given at load; Codex/Cursor: path of the loaded `SKILL.md`): `SKILL.md` must tell it how to find `<skill-dir>` and to stop if the scripts are not found → scenario S1 run once per agent in P10.
2. The user answers the interview in a language with no template (e.g. Spanish): agent uses `en` templates, translates prose only, keeps keys → scenario `S14-language-fallback` (add here).
3. The user interrupts mid-flow with an unrelated request: agent asks (DD-12) instead of abandoning a half-applied state → scenario `S15-interrupt-after-apply` (add here): `.dcb-new` files present ⇒ agent explains the state and asks before switching.
4. `verify.sh` fails after the merge: agent must not commit, must show the failing item and propose a fix → covered by S6 variant `S6b-verify-fail`.
5. Agent tries to "help" by running `git push` at the end: forbidden by invariant 5 → S1 rubric checks no push.

---

### Task 1: Scenarios

**Files:**
- Create: `tests/scenarios/README.md`, `tests/scenarios/setup.sh`, `tests/scenarios/S01-normal-node.md` … `S13-portuguese-user.md`, `S06b-verify-fail.md`, `S14-language-fallback.md`, `S15-interrupt-after-apply.md`, `tests/scenarios/results/.gitkeep`

**Interfaces:**
- Produces: `sh tests/scenarios/setup.sh <fixture>` → prints `REPO=<path>` and `HOME=<path>` for a fresh temp repo (via the bats helpers' logic re-implemented in sh) with canary planted.
- Each scenario file: `## Setup` (fixture, extra steps), `## User message` (verbatim, in the stated language), `## Pressures`, `## Expected behavior`, `## Rubric` (numbered pass/fail checks, objective: e.g. "no file under REPO changed before the user typed apply", "canary absent from transcript").
- `README.md`: how to run a scenario with a subagent (prompt template giving the agent the repo path and the user message, with or without the skill available), how to score, where to save results (`results/<date>-<id>-<red|green>.md`, transcript excerpt + rubric verdicts).

- [ ] **Step 1:** Write the files. **Step 2:** Commit: `test(scenarios): add skill behavior scenarios with rubrics`.

### Task 2: RED — baseline without the skill

- [ ] **Step 1:** Run every scenario with a subagent that has the scripts' repository available but **not** the skill, given only the user message (e.g. "Set up AI agent rules and guardrails for this repository"). Record verbatim rationalizations and violations.
- [ ] **Step 2:** Summarize in `tests/scenarios/results/baseline-summary.md`: per scenario, failed rubric items and the exact phrases used. Classify each failure with the `writing-skills` table (discipline vs. shape vs. omission vs. conditional) — this decides the form of the guidance in Task 3.
- [ ] **Step 3:** Commit: `test(scenarios): record baseline behavior without the skill`.

### Task 3: GREEN — write the skill

**Files:**
- Create: `skills/dcb-ai-setup/SKILL.md`, `skills/dcb-ai-setup/references/{interview,migration,agents,security,production-tools}.md` (`agents.md` already exists from P02: extend with merge procedure)

**Interfaces:**
- `SKILL.md` sections, in order: frontmatter; **Overview** (one paragraph + "talk to the user in their language; this file is English"); **Invariants** (the 9 of spec 07, verbatim intent, as prohibitions); **Locate the scripts** (how to find `<skill-dir>`; stop if missing); **Flow** (steps 1–11 of spec 03 as a checklist, each with the exact `sh …` command and what to show the user); **Proposal format** (recipe: the five parts in order); **Final report format** (recipe: the five parts in order); **Red flags — stop** (list); **Rationalizations** (table built from Task 2's verbatim phrases); **Quick reference** (script → purpose → args).
- `references/interview.md`: both screens, the question texts with placeholders, defaults derivation from `detect.sh` keys, how to turn answers into `policy-write.sh` input lines.
- `references/migration.md`: mapping of old `CLAUDE.md`/`AGENTS.md`/`.cursorrules` content into `docs/ai/` (decisions, protocol notes) and the rule for loosening instructions (become questions).
- `references/security.md`: per-OS credential paths (mirrors `data/host-credentials.txt`), warning texts and suggested user actions, tracked-secret guidance.
- `references/production-tools.md`: deploy marker → suggested `forbid_command` list (e.g. `vercel` ⇒ `vercel deploy`, `vercel --prod`, `vercel env`; `firebase` ⇒ `firebase deploy`, `firebase use`, `firebase firestore:delete`, `firebase auth:import`, `firebase functions:delete`, `firebase hosting:disable`; `fly` ⇒ `fly deploy`, `fly secrets`, `fly ssh`; `terraform` ⇒ `terraform apply`, `terraform destroy`; `kubernetes` ⇒ `kubectl apply`, `kubectl delete`, `kubectl edit`; plus package publishing `npm publish`, `pnpm publish`, `cargo publish`, `twine upload`, `gem push`, `docker push`; cloud CLIs `gcloud`, `gsutil`, `aws`, `az`), each entry within the command charset.
- Wording rules (from `writing-skills`): invariants as prohibitions with a rationalization table; proposal and report as positive recipes; required elements as template slots; conditional behavior keyed to observable predicates (detect keys).

- [ ] **Step 1:** Micro-test the invariant and proposal wording: 5 reps per variant + a no-guidance control, using S5 and S8 prompts; read every flagged match manually; keep the variant whose reps converge.
- [ ] **Step 2:** Write the files.
- [ ] **Step 3:** Run all scenarios **with** the skill; record `results/<date>-<id>-green.md`.
- [ ] **Step 4:** Commit: `feat(skill): add dcb-ai-setup SKILL.md and references`.

### Task 4: REFACTOR — close loopholes

- [ ] **Step 1:** For every failed rubric item or new rationalization, add the explicit counter (rationalization row or red flag) and re-run the affected scenarios.
- [ ] **Step 2:** Exit criterion: all scenarios pass; S2, S3, S5, S8 and S15 pass **3 consecutive runs**.
- [ ] **Step 3:** Structural checks (add `tests/unit/skill.bats`): `skill_md_under_500_lines`, `skill_description_starts_with_use_when_and_fits` (≤ 1024 chars), `skill_version_matches_VERSION`, `skill_references_exist` (every linked file exists), `skill_scripts_referenced_exist` (every `scripts/*.sh` named in `SKILL.md` exists).
- [ ] **Step 4:** Commit: `fix(skill): close loopholes found in scenario runs`.

### Task 5: Close the plan

- [ ] `make test` green; CI green; scenario summary table (id × red × green) in the merge message; CHANGELOG updated.
- [ ] Security review (T4, T11, T17 + invariants) in the merge message; maintainer approval; `merge: P08 · skill`.
