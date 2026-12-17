# Planned skills

Skills considered for `dcb-skills` after `dcb-ai-setup`. Nothing here is specified or approved: each entry is a starting point for a design discussion with the maintainer. When a skill is designed, its spec goes in `docs/specs/` and its implementation plan in `docs/plans/`, and its entry here points to them.

## Protocol skills

`dcb-ai-setup` generates a written protocol in `docs/ai/README.md` (session start, session end, decisions and questions, done and approval). Spec 01 lists four skills that would automate it, as names only. The summaries below are a reading of the protocol section each name maps to, not a decided scope. All four read and write the same files under `docs/ai/`; what each does in a project without that layer is open.

| Skill | Moment | Would automate |
|---|---|---|
| `dcb-resume` | start of a session | Read `docs/ai/STATUS.md`, `git status` and `docs/ai/work/<slug>.md`, continue from "Next step (exact)"; reconcile the record with git (git wins, reported); handle a new request while another unit of work is unfinished (always ask). |
| `dcb-handoff` | end of a session | Commit everything on the unit's branch (`wip:` if unfinished), update "Done", "Next step (exact)" and the session log, sync the row in `docs/ai/STATUS.md`, so another session resumes without questions. |
| `dcb-decide` | during the work | Write `docs/ai/decisions/NNNN-<topic>.md` and `docs/ai/questions/NNNN-<topic>.md` with sequential numbers and the required fields, keep the indexes, mark superseded decisions, turn answered questions into decisions, record exceptions to invariants. |
| `dcb-ship` | end of a unit of work | Run the verify command, set `awaiting-approval` with a short report, stop for "approved", then `git merge --no-ff` into the integration branch and set `done`. |

`dcb-resume` is specified in [`docs/specs/dcb-resume.md`](../specs/dcb-resume.md) (approach A: reconcile the records with git, protocol unchanged).

Note on `dcb-resume`: DD-11 makes session resumption independent of any skill (a rule in `AGENTS.md` plus the native session-start hook, which already prints the state and the next step). The skill has to add something the hook does not, such as active reconciliation of the record with git.

## Project understanding skill (name not decided)

**Intent.** Help the person, not the agent, understand the project they work on, from the architecture down to the business rules, whatever the stack.

**Maintainer's starting idea.** The agent asks the user questions about the architecture and the user answers them.

**Concerns raised in the first discussion:**
- Questions alone turn into a test for someone who does not know the project yet, and frustrate.
- The agent must know the right answer before asking, so it has to study the project first anyway.

**Approach proposed in that discussion (not decided).** The agent studies the project first, then leads a guided tour in layers, with questions used as predictions before each reveal and as checks at the end of each layer:
1. What the system does and for whom: users, what goes in, what comes out.
2. The large parts and how they talk to each other, as a diagram of a few boxes.
3. One real case end to end (for example one order, from the click to the database), file by file.
4. The business rules.

A prediction question looks like "before I show you: where do you think the discount is computed?". A wrong prediction teaches more than a right one.

**Business rules.** Code shows *what* a rule is (validations, conditionals, tests), rarely *why*. The skill can list rules it finds and mark those whose reason is unknown, for the user to ask someone who knows; in a project set up by `dcb-ai-setup` these fit `docs/ai/questions/`.

**What sets it apart.** Existing codebase-onboarding, code-tour and knowledge-graph tools help the agent understand a project or generate documentation. This skill keeps the person's learning at the center.

**Open questions:**
1. Who uses it, and in what situation (the reason the maintainer wants it)?
2. Depth and tone: how far into the code each layer goes, and how much is conversation versus reading.
3. Does it save what was learned in the repository (a project map, the list of rules), and where? Does a later run build on it?
4. Does it depend on the `dcb-ai-setup` layer, or work in any repository?
5. How it handles large repositories and monorepos (which part to tour first).
6. Does it track the person's progress across sessions (layers done, questions missed)?
7. Its name.
