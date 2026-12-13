# P09 · Installer and Public Docs Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Let anyone install, update and uninstall the skills for Claude Code, Codex and Cursor safely on macOS, Linux and Windows, and document the project publicly.

**Architecture:** One POSIX `sh` installer that detects agents by their home folders, symlinks on Unix and copies with a marker on Windows, and refuses to touch anything it did not create. Public docs state guarantees and non-guarantees plainly.

**Tech Stack:** POSIX sh, bats.

**Spec:** `docs/specs/02-repository-and-install.md` § `install.sh`, `docs/specs/07-security.md` (T9, T10)

**Branch:** `feat/p09-installer` from `develop` (after P01; README's usage section is completed after P08).

## Global Constraints

See `docs/plans/00-roadmap.md`. Additionally:
- `install.sh` writes only to `<agent skills folder>/dcb-*`; reads only its own repository and checks existence of agent folders.
- The installer is the only script allowed to write under `$HOME`; it lives at the repository root, outside the lint's scanned dirs, and has its own tests for that boundary.

## Review Focus

1. Agent skills folder missing while the agent folder exists (`~/.claude` present, `~/.claude/skills` absent): create only `skills/`, nothing else → `install_creates_only_skills_dir`.
2. Existing **dangling** symlink `~/.claude/skills/dcb-ai-setup` pointing to an old clone path: treat as ours only if its target path ends in `/skills/dcb-ai-setup` of a `dcb-skills` checkout (has `install.sh`), otherwise refuse → `install_replaces_own_dangling_link`, `install_refuses_foreign_link`.
3. Repository path with spaces (Windows profile) → all tests run from such a path.
4. `CODEX_HOME` set to a custom dir → targets `$CODEX_HOME/skills` → `install_respects_codex_home`.
5. Windows copy update when the user modified files inside the copy: replaced (the copy is not user-owned), but the installer says so → `install_windows_update_warns_local_changes`.

---

### Task 1: `install.sh`

**Files:**
- Create: `install.sh`, `tests/unit/install.bats`

**Interfaces:**
- Produces: `sh install.sh [install|uninstall|status] [--agent claude|codex|cursor|all] [--dry-run]` per spec 02. Skills installed = every directory `skills/dcb-*` that contains `SKILL.md`. Marker file for copies: `.dcb-skills-install` with lines `source=<abs repo path>` and `version=<VERSION>`. Output table rows: `<agent> <skill> <state> <target>`; states `installed`, `updated`, `skipped` (agent not detected), `refused` (+ reason), `removed`, `absent`.
- OS from `dcb_os` logic inlined (the installer does not source skill libs, so it works even if the skill dir is broken).

- [ ] **Step 1: Write failing tests:** `install_links_on_unix`, `install_copies_on_windows` (`DCB_UNAME=MINGW64…`), `install_refuses_foreign_dir`, `install_only_detected_agents`, `install_dry_run_changes_nothing`, `uninstall_removes_only_ours` (a foreign `dcb-other` dir survives), `install_status_table`, `install_creates_only_skills_dir`, `install_replaces_own_dangling_link`, `install_refuses_foreign_link`, `install_respects_codex_home`, `install_windows_update_warns_local_changes`.
- [ ] **Step 2–4:** FAIL → implement → PASS (all with fake `HOME`). **Step 5:** Commit: `feat(install): install, update and remove skills for three agents`.

### Task 2: Public docs

**Files:**
- Create/Modify: `README.md`, `SECURITY.md`, `CHANGELOG.md`

- [ ] **Step 1:** `README.md` sections: What it is (one paragraph) · Supported agents and OSes · Install (clone + pinned tag + `sh install.sh`; why not `curl | sh`) · Use (`/dcb-ai-setup` in Claude Code; how to invoke in Codex and Cursor as confirmed in P02) · What it generates (table from spec 05) · Security model (summary of spec 07 invariants and "Out of reach") · Uninstall · Contributing (tests, lint, branch flow) · License.
- [ ] **Step 2:** `SECURITY.md`: supported versions, private reporting via GitHub Security Advisories, scope (scripts, generated configs), explicit non-guarantees.
- [ ] **Step 3:** Commit: `docs: add README, security policy and changelog entries`.

### Task 3: Close the plan

- [ ] `make test` green; CI green; maintainer reviews README wording.
- [ ] Security review (T9, T10) in the merge message; maintainer approval; `merge: P09 · installer`.
