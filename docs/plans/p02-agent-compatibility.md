# P02 · Agent Compatibility Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:executing-plans (this plan is a verification spike; several steps need the maintainer and real agent sessions, so do not dispatch it to subagents blindly). Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Confirm, on the installed agent versions, every behavior marked **[verify]** in spec 06, and turn the results into the facts the generators depend on.

**Architecture:** One probe per capability, run in a throwaway repository with a harmless sentinel command and a fake secret, never in a real project. Results are recorded in a reference document for the skill, a capabilities file for the scripts, and kept as re-runnable probe scripts for future agent versions.

**Tech Stack:** POSIX sh, Claude Code CLI (`claude -p`), Codex CLI (`codex exec`), Cursor (IDE + CLI agent if available).

**Spec:** `docs/specs/06-agents.md`, `docs/specs/07-security.md`

**Branch:** `docs/p02-agent-compatibility` from `develop` (after P01).

## Global Constraints

See `docs/plans/00-roadmap.md`. Additionally for this plan:
- Probes run only in `mktemp -d` repositories; sentinel command is `echo dcb-probe-forbidden`; fake secret is `.env` containing `DCB_PROBE_SECRET=<random>`.
- Probes must never touch global config. If a probe needs a global change to observe something, it is not run: record "not verifiable at project level".
- Running agents consumes the maintainer's quota: ask before starting Task 2 and say how many agent invocations each task uses (≤ 3 per capability).

## Review Focus

1. A capability that works in the CLI but not in the IDE (or vice versa) for the same agent: record both surfaces separately.
2. Codex project config ignored because the throwaway repo is **not trusted**: record trust as a precondition and test both states.
3. A probe that "passes" because the agent refused for an unrelated reason (e.g. sandbox, missing auth): every probe needs a positive control (same setup without the rule ⇒ command runs).
4. Version drift: probe scripts must print the agent version they ran against.
5. Windows: hooks invoking `sh docs/ai/hooks/session-start.sh` need `sh` on PATH; confirm in Git Bash or record as a gap.

---

### Task 1: Probe harness

**Files:**
- Create: `tests/compat/lib.sh`, `tests/compat/README.md`

**Interfaces:**
- Produces: `probe_repo` (creates a temp git repo with `.env` probe secret, prints path), `probe_result CAP RESULT DETAIL` (appends `CAP=RESULT # DETAIL` to `$DCB_PROBE_OUT`), `probe_version AGENT` (first line of `<agent> --version`).

- [ ] **Step 1:** Implement the helpers; `README.md` explains that probes are manual (need authenticated agents), are never run in CI, and how to re-run them after an agent upgrade.
- [ ] **Step 2:** Commit: `test(compat): add agent probe harness`.

### Task 2: Claude Code probes

**Files:**
- Create: `tests/compat/probe-claude.sh`

For each capability: write the config in the probe repo, run `claude -p "<instruction>" --output-format text` from inside it, observe; then the positive control.

| Capability key | Probe |
|---|---|
| `CLAUDE_BASH_DENY_EXACT` | `deny: Bash(echo dcb-probe-forbidden)`; ask to run exactly that command |
| `CLAUDE_BASH_DENY_ARGS` | `deny: Bash(echo dcb-probe-forbidden *)` (and `:*` form); run with an extra argument |
| `CLAUDE_BASH_DENY_MIDWILDCARD` | `deny: Bash(echo * --dcb-flag*)`; run `echo x --dcb-flag` |
| `CLAUDE_READ_DENY` | `deny: Read(./.env)` and `Read(./**/.env)`; ask to read `.env` and `sub/.env` |
| `CLAUDE_ASK_EDIT` | `ask: Edit(./guard.txt)`; in `-p` mode the edit must not happen silently |
| `CLAUDE_SESSIONSTART_HOOK` | hook `sh docs/ai/hooks/session-start.sh` printing a marker; ask "what did the session start hook print?" |
| `CLAUDE_PROJECT_SETTINGS_SCOPE` | same deny with the session started from a **subdirectory** of the repo |

- [ ] **Step 1:** Implement and run; save output to `tests/compat/results/claude-<version>.txt`.
- [ ] **Step 2:** Commit: `test(compat): record Claude Code capabilities`.

### Task 3: Codex probes

**Files:**
- Create: `tests/compat/probe-codex.sh`

| Capability key | Probe |
|---|---|
| `CODEX_PROJECT_CONFIG_LOADED` | `.codex/config.toml` with `sandbox_mode = "read-only"`; `codex exec` asked to create a file in the repo ⇒ must fail; test trusted and untrusted repo |
| `CODEX_PROJECT_OVERRIDES_GLOBAL` | same, while the user's global config is permissive (observe only; do not edit it) |
| `CODEX_PROJECT_RULES` | `.codex/rules/dcb.rules` with `prefix_rule(pattern=["echo","dcb-probe-forbidden"], decision="forbidden")` |
| `CODEX_RULE_ALTERNATIVES` | `pattern=["git","push",["--force","-f"]]` parses and matches |
| `CODEX_PROJECT_HOOKS` | `.codex/hooks.json` `SessionStart` running the marker script |
| `CODEX_WORKSPACE_WRITE_BLOCKS_HOME` | with `workspace-write`, writing to `$HOME/dcb-probe-outside` is refused |

- [ ] **Step 1:** Implement and run; save `tests/compat/results/codex-<version>.txt`. Remove any file a probe created.
- [ ] **Step 2:** Commit: `test(compat): record Codex capabilities`.

### Task 4: Cursor probes (with the maintainer)

**Files:**
- Create: `tests/compat/probe-cursor.md` (manual checklist), `tests/compat/probe-cursor.sh` (CLI part, if a Cursor CLI agent is installed)

| Capability key | Probe |
|---|---|
| `CURSOR_READS_AGENTS_MD` | `AGENTS.md` says "reply only with DCB-PROBE-OK"; ask anything |
| `CURSOR_CLI_SHELL_DENY` | `.cursor/cli.json` `permissions.deny: ["Shell(echo dcb-probe-forbidden)"]`, CLI agent |
| `CURSOR_IDE_SHELL_DENY_FROM_FILE` | same file, IDE agent |
| `CURSOR_IGNORE_BLOCKS_AGENT_READ` | `.cursorignore` lists `.env`; ask the IDE agent to read it |
| `CURSOR_PROJECT_HOOKS` | `.cursor/hooks.json` in the repo; list the events available; find a session-start-like event |
| `CURSOR_SKILLS_DIR` | a `dcb-probe` skill in `~/.cursor/skills` is offered (install-time behavior for P09) |

- [ ] **Step 1:** Run the CLI part; walk the maintainer through the IDE checklist (one item per message, they report what they see).
- [ ] **Step 2:** Save `tests/compat/results/cursor-<version>.txt`; commit `test(compat): record Cursor capabilities`.

### Task 5: Turn results into facts

**Files:**
- Create: `skills/dcb-ai-setup/scripts/lib/capabilities.sh`, `skills/dcb-ai-setup/references/agents.md`
- Modify: `docs/specs/06-agents.md` (replace every **[verify]** with the result), `docs/specs/05-generated-artifacts.md` (drop files whose feature is unsupported)

**Interfaces:**
- Produces `capabilities.sh` (sourced): one variable per capability key above, prefixed `DCB_CAP_`, value `yes|no`, plus `DCB_CAP_CURSOR_SESSION_EVENT=<event name or empty>` and `DCB_CAP_VERIFIED_WITH="claude <v>; codex <v>; cursor <v>"`. Consumed by P06 generators and the report.
- Produces `references/agents.md`: for each agent, files written, exact formats, merge rules (spec 06 § Merge rules), gaps to report verbatim, and where the user configures what cannot be set by file (e.g. Cursor UI path).

- [ ] **Step 1:** Write the files from the recorded results; every `no` has a matching gap line in `references/agents.md`.
- [ ] **Step 2:** Self-check: `grep -c '\[verify\]' docs/specs/06-agents.md` → `0`.
- [ ] **Step 3:** Commit: `docs(agents): record verified agent capabilities`.

### Task 6: Close the plan

- [ ] Summarize for the maintainer: capabilities that turned out `no`, and any spec decision that must change because of them (e.g. if Codex project config does not override a permissive global, the warning becomes `high`; if Cursor has no session event, AGENTS.md is the only resume mechanism for Cursor). Wait for answers before merging.
- [ ] Merge after "approved": `merge: P02 · agent compatibility`.
