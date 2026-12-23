# Planned skills

Skills considered for `dcb-skills` after `dcb-ai-setup`. Unspecified entries are starting points for a design discussion with the maintainer. When a skill is designed, its spec goes in `docs/specs/` and its implementation plan in `docs/plans/`, and its entry here points to them.

## How the skills work together

Agreed with the maintainer on 2026-12-23. The skills never call each other: they share the records in `docs/ai/`, where one writes what another reads. Each skill's spec settles the details.

| Skill | Who starts it |
|---|---|
| `dcb-handoff`, `dcb-decide` | The user by name, or the agent on its own when the moment fits: they only record. |
| `dcb-ship` | The user by name. The agent may suggest it, and the merge always waits for the owner's "approved" in chat. |
| Project understanding, system design | The user only: they are long conversations. |

## Windows CI

The maintainer paused the Windows CI job on 2026-12-23 because each run takes about 47 minutes. Implementing the last planned skill includes restoring the `windows-latest` entry in `.github/workflows/ci.yml`, fixing whatever fails there, and undoing the "paused" notes in the README, spec 08 and the roadmap.

## Protocol skills

`dcb-ai-setup` generates a written protocol in `docs/ai/README.md` (session start, session end, decisions and questions, done and approval). Spec 01 lists four skills for that protocol. The two proposals below describe their prospective scope in projects with a `docs/ai/` layer; the other two skills are implemented.

| Skill | Moment | Would automate |
|---|---|---|
| `dcb-decide` | during the work | Implemented. Write `docs/ai/decisions/NNNN-<topic>.md` and `docs/ai/questions/NNNN-<topic>.md` with sequential numbers and the required fields, keep the indexes, mark superseded decisions, turn answered questions into decisions, record exceptions to invariants. See the [specification](../specs/dcb-decide.md) and [implementation plan](p14-dcb-decide.md). |
| `dcb-ship` | end of a unit of work | Run the verify command, set `awaiting-approval` with a short report, stop for "approved", then `git merge --no-ff` into the integration branch and set `done`. |

`dcb-resume` is implemented and ships in 1.1.0. It reconciles the panel and current unit record with local Git history while keeping the session protocol in place. See the [specification](../specs/dcb-resume.md) and [implementation plan](p12-dcb-resume.md). The protocol's existing rule and native hook also support resumption when the skill is absent (DD-11).

`dcb-handoff` is implemented and ships in 1.2.0. At the end of a session it commits the session's work together with its record on the unit's branch. See the [specification](../specs/dcb-handoff.md) and [implementation plan](p13-dcb-handoff.md).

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

## System design skill (name not decided)

**Intent.** Help the user design a system's architecture according to what they actually need.

**Status.** Idea recorded on 2026-12-23. The maintainer will discuss the details later; nothing below is decided.

**Open questions:**
1. Who uses it, and when: a new project, a new part of an existing one, or a review of a current architecture?
2. Which needs does it ask about (for example users, load, data, budget, team, deadlines), and how does it keep the design from exceeding them?
3. What does it deliver: a conversation, a comparison of options with trade-offs, a diagram, a document? Where is it saved?
4. How does it relate to `dcb-decide` (recording the architecture decisions) and to the project understanding skill (which explains an existing architecture)?
5. Does it depend on the `dcb-ai-setup` layer, or work in any repository, including an empty one?
6. Its name.
