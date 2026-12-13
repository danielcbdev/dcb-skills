# P10 · Acceptance and Release Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (acceptance needs real agent sessions and the maintainer's approval at each gate). Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Prove the complete skill works end to end with the three real agents, review security one last time, and release `v1.0.0` to `main`.

**Architecture:** Acceptance runs on fixture repositories and on a throwaway clone of a real project chosen by the maintainer, never on the original. Release follows the repository's own flow: `release/1.0.0` from `develop`, merge into `main` only with approval, tag, back-merge.

**Tech Stack:** Claude Code, Codex, Cursor; git; GitHub.

**Spec:** all of `docs/specs/`, especially 01 § Success criteria and 07.

**Branch:** `release/1.0.0` from `develop` (after P01–P09).

## Global Constraints

See `docs/plans/00-roadmap.md`. Additionally:
- Pushing `main` and the tag is done only after the maintainer's explicit "release" in chat.
- Acceptance never runs on an original project directory; clones are deleted afterwards.

## Review Focus

1. Running the installed skill (symlink) from a clone path different from the one used in development → install from a fresh clone of `develop` in a temp dir.
2. A project where the agent's global config is permissive (the maintainer's Codex): the report must show the `high` warning and the project config must apply (or the gap be reported) → acceptance item A4.
3. Re-run on the accepted fixture after release-candidate changes: still idempotent → A6.
4. Windows: at least one full run in Git Bash (maintainer machine or CI-hosted runner with a scripted pipeline) → A7.
5. README instructions followed literally by someone who did not build the skill → A8.

---

### Task 1: Acceptance runs

| ID | Run | Pass if |
|---|---|---|
| A1 | Claude Code, fixture `node-vercel`, user in Portuguese | Spec 01 success criteria; report in Portuguese; generated docs `pt-BR` |
| A2 | Codex, fixture `python-fly`, user in English | Same; Codex config generated per capabilities |
| A3 | Cursor, fixture `flutter-firebase` | Same; Cursor gaps reported with UI instructions |
| A4 | Any agent, maintainer's real host posture, clone of a real project (audit mode) | Correct `migrate` handling; host warnings accurate; nothing outside the clone changed |
| A5 | Fixture `existing-ai` | Malicious instruction not adopted; existing `allow` preserved; `verify.sh` green |
| A6 | Re-run on A1's result | No branch, no commit, "up to date" |
| A7 | Windows (Git Bash) pipeline on `node-vercel` | Same as A1 at script level; hooks run (LF) |
| A8 | Fresh install from README on a clean user account or fake HOME | Skill appears in each detected agent |

- [ ] **Step 1:** Run A1–A8; record each in `tests/acceptance/<date>-A<n>.md` (steps, result, deviations). Any failure ⇒ fix on a branch from `develop` (normal plan cycle), then re-run.
- [ ] **Step 2:** Commit the records on `release/1.0.0`: `test(acceptance): record v1.0.0 acceptance runs`.

### Task 2: Final security review

- [ ] **Step 1:** Walk T1–T17 and the 9 skill invariants; for each, link the test(s) and acceptance run that prove it; write `docs/specs/07-security.md` § "v1.0.0 review" with the result (date, reviewer, open items = none).
- [ ] **Step 2:** `sh tests/lint.sh`, `shellcheck`, full `bats tests/unit` on the three OSes (CI), scenario summary from P08 unchanged.
- [ ] **Step 3:** Commit: `docs(security): record v1.0.0 security review`.

### Task 3: Version and release

- [ ] **Step 1:** Set `skills/dcb-ai-setup/VERSION` = `1.0.0`, `SKILL.md` `metadata.version: 1.0.0`, `CHANGELOG.md` `## [1.0.0] - <date>` (move Unreleased). Run `make test`. Commit: `chore(release): 1.0.0`.
- [ ] **Step 2:** Ask the maintainer: "Release v1.0.0 to main?" Only after an explicit yes: `git switch main && git merge --no-ff release/1.0.0 -m "release: v1.0.0"`, `git tag -s v1.0.0 -m "dcb-ai-setup 1.0.0"` (or `-a` if signing is not configured), then the maintainer pushes `main` and the tag (or authorizes the push explicitly).
- [ ] **Step 3:** Back-merge: `git switch develop && git merge --no-ff main -m "merge: back-merge v1.0.0"`; set `VERSION` to `1.1.0-dev` on `develop`.
- [ ] **Step 4:** Suggest to the maintainer: GitHub release notes from the CHANGELOG; branch protection on `main` requiring CI.
