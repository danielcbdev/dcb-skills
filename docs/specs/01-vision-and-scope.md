# 01 · Vision and scope

## Problem

Projects driven by interchangeable AI agents (Claude Code, Codex, Cursor) need three things that people currently assemble by hand, differently in every project:

1. **Rules** every agent reads and follows.
2. **Shared state** so any agent can resume work without memory of the previous session.
3. **Technical barriers** that prevent serious mistakes instead of only asking in writing.

A review of a real project set up this way by hand showed what goes wrong:

| Observed failure | Cause | This skill's answer |
|---|---|---|
| A 22 KB `AGENTS.md`, out of date, that beat newer decisions because it declared itself top priority | Invariant rules mixed with descriptive text | Short `AGENTS.md` (invariants, precedence and map only) + two-level precedence |
| `PROGRESS.md` with duplicated and false state after parallel branches | A single state file | State per unit of work (`docs/ai/work/<branch>.md`) + index |
| Codex running with `approval_policy = never` and `danger-full-access` | Barriers configured only for Claude | One policy, native config generated for every agent |
| Protections only active when the session starts in the right folder | Agent-dependent configuration | Explicit report of each agent's gaps |
| Production credentials on the agent's machine | No inspection outside the repository | Host inspection with warnings |
| ~140 KB of mandatory reading per session | Decisions and questions in single, ever-growing files | One file per decision/question, with an index |

## Principles

1. **Git is the source of truth.** Nothing important lives only in the session.
2. **Agent-agnostic.** `AGENTS.md` is the base; everything else is derived configuration.
3. **Never weaken.** The skill only adds protection. Removing or loosening any existing rule requires an explicit user request.
4. **Show before writing.** Nothing is written to the repository without an approved proposal.
5. **Deterministic where possible.** Whatever can be a script is a script; the agent only decides what needs judgment (interview, merge, migration).
6. **Honest about limits.** The report says what is technically protected, what is only a written rule, and what depends on the user (server, credentials).
7. **Self-contained project.** Generated files work without `dcb-skills` installed (teammates, CI, other machines).

## Persona and scenarios

Any developer using one or more of the three agents, in any language, alone or in a team.

| Scenario | Mode |
|---|---|
| Empty repository, new project | `create` |
| Existing project without any AI configuration | `create` |
| Project with `CLAUDE.md`, `AGENTS.md`, `.cursorrules`, `.claude/` etc. | `migrate` (audit and migrate) |
| Project already set up by `dcb-ai-setup` (re-run) | `migrate` (idempotent: updates what changed in the policy) |

## v1 scope

**In:**
- `dcb-ai-setup` skill (SKILL.md, POSIX `sh` scripts, document templates in `en` and `pt-BR`).
- Generation of the AI layer described in [05](05-generated-artifacts.md) for Claude Code, Codex and Cursor.
- Detection of stack, agents, deploy and sensitive files; host inspection.
- Protective git hooks (optional; skipped if a hook manager already exists).
- `install.sh` with install, update and uninstall for the three agents.
- Script tests (bats), skill behavior tests (subagent scenarios), CI on macOS, Linux and Windows.

**Out of v1:**
- The `dcb-resume`, `dcb-handoff`, `dcb-decide` and `dcb-ship` skills. v1 already generates the written protocol they will automate. Planned skills: [`docs/plans/planned-skills.md`](../plans/planned-skills.md).
- Changing CI, build, `package.json`/`pyproject` or server settings (recommendation only).
- Changing any agent's global configuration.
- Other agents (Copilot, Gemini CLI, Windsurf): they only get `AGENTS.md`.
- Languages beyond `en` and `pt-BR` with their own template: other languages use the `en` template and the agent translates only the prose, keeping structure and keys.

## Success criteria

- On a project of each test stack (Node, Python, Flutter, Go, empty), the skill ends on its own branch with one commit, `verify.sh` green, and no write outside the repository.
- In every security scenario of [08](08-quality-and-testing.md), the agent with the skill behaves as specified.
- A second run with no policy change produces no change.
- Generated `AGENTS.md` is at most 6 KB.
