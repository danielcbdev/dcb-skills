# Specs · dcb-skills

Specification of the first skill in the set, **`dcb-ai-setup`**, and of the repository that distributes it. Specs say **what** to build and **why**; order and tasks live in [`docs/plans/`](../plans/00-roadmap.md).

| # | Document | Content |
|---|---|---|
| 01 | [Vision and scope](01-vision-and-scope.md) | Problem, principles, what is in and out of v1 |
| 02 | [Repository and install](02-repository-and-install.md) | Layout of `dcb-skills`, `install.sh`, OS and shell compatibility |
| 03 | [Skill flow](03-skill-flow.md) | Preconditions, detection, interview, proposal, apply, verification |
| 04 | [Policy (`policy.conf`)](04-policy.md) | Format, keys, validation, escaping |
| 05 | [Generated artifacts](05-generated-artifacts.md) | Everything the skill writes into a project, and the content of each file |
| 06 | [Agents](06-agents.md) | Claude Code, Codex and Cursor: files, formats, what each one blocks and what it does not |
| 07 | [Security](07-security.md) | Threat model, controls and the skill's own invariants |
| 08 | [Quality and testing](08-quality-and-testing.md) | Script tests, skill behavior tests, CI, definition of done |

Specs 01–08 cover `dcb-ai-setup` and the repository. Each later skill has its own spec:

| Skill | Document | Content |
|---|---|---|
| `dcb-resume` | [dcb-resume.md](dcb-resume.md) | Reconcile the work records with git at session start, report, resume |
| `dcb-handoff` | [dcb-handoff.md](dcb-handoff.md) | Commit the session's work together with its record at session end |
| `dcb-decide` | [dcb-decide.md](dcb-decide.md) | Record decisions and questions during the work |
| `dcb-ship` | [dcb-ship.md](dcb-ship.md) | Verify a finished unit, wait for approval, merge into the integration branch |
| `dcb-learn` | [dcb-learn.md](dcb-learn.md) | Help the user understand a project until they can explain it, and draw it |
| `dcb-architect` | [dcb-architect.md](dcb-architect.md) | Help the user design a system, or a change to one, and leave a document to build from |
| `dcb-creative-web` | [dcb-creative-web.md](dcb-creative-web.md) | Design and build websites whose motion comes from the client's own subject |

## Design decisions (agreed with the maintainer on 2026-12-12)

| ID | Decision |
|---|---|
| DD-01 | Name `dcb-ai-setup`: works on new **and** existing projects; avoids confusion with Claude Code's `/init`. |
| DD-02 | Works for any project, language and person. Nothing hard-coded: owner, language and verify command are parameters. |
| DD-03 | Global install (one `install.sh` places the skill in each agent's skills folder). |
| DD-04 | Scope: **only the AI layer**. CI, build and server settings are recommendations in the report only. |
| DD-05 | Deterministic parts are **shell** (POSIX `sh`) with no external dependency: only POSIX utilities and `git`. No `jq`. |
| DD-06 | Platforms: macOS, Linux and Windows (Git Bash). |
| DD-07 | The skill also inspects outside the repository (credentials present, agents' global posture) **only to warn**: it never reads credential contents and never changes anything outside the repository. |
| DD-08 | Policy in a flat, one-rule-per-line format: `docs/ai/policy.conf`. |
| DD-09 | v1 agents: Claude Code, Codex and Cursor. Others get `AGENTS.md` as written rules, with a warning that they have no technical blocking. |
| DD-10 | Command blocking **only through each agent's native configuration**. No custom command checker. The skill reports what the native format does not cover. |
| DD-11 | Session resumption does not depend on invoking a skill: a rule in `AGENTS.md` + a native session-start hook. |
| DD-12 | New request while another unit of work is open: **always ask**. Divergence between git and the record: git wins, fixed automatically and reported. |
| DD-13 | When a JSON/TOML config already exists, the script writes a proposal `<file>.dcb-new` and the agent merges it, showing the diff. |
| DD-14 | **Everything in this repository is in English** (skills, specs, plans, README, script messages). At runtime the agent talks to the user in the user's language; generated project files follow the language chosen in the interview. Exception decided on 2026-12-27: `README.pt-BR.md` and its images translate the README. |
| DD-15 | Public repository, MIT license. |
| DD-16 | Git flow of this repository: branches from `develop`, merged into `develop`; `main` only receives the first released version. |

## Glossary

- **AI layer**: `AGENTS.md`, `CLAUDE.md`, `docs/ai/**`, agent configs (`.claude/`, `.codex/`, `.cursor/`, `.cursorignore`) and protective git hooks.
- **Unit of work**: any work with its own branch (stage, feature, adjustment, bug). Has a state file in `docs/ai/work/`.
- **Integration branch**: where units of work are merged (usually `develop`). **Protected branch**: where agents never write (usually `main`).
- **Staging**: temporary directory where the skill assembles every file before touching the repository.
- **Proposal**: the list of what will be created, changed or merged, plus warnings, shown before any write.
