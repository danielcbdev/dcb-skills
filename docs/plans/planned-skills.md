# Planned skills

Skills considered for `dcb-skills` after `dcb-ai-setup`. Unspecified entries are starting points for a design discussion with the maintainer. When a skill is designed, its spec goes in `docs/specs/` and its implementation plan in `docs/plans/`, and its entry here points to them.

## How the skills work together

Agreed with the maintainer on 2026-12-23. The skills never call each other: they share the records in `docs/ai/`, where one writes what another reads (`dcb-learn` and `dcb-creative-web` are the exceptions: one keeps its own local folder, the other a file in the client's project). Each skill's spec settles the details.

| Skill | Who starts it |
|---|---|
| `dcb-handoff`, `dcb-decide` | The user by name, or the agent on its own when the moment fits: they only record. |
| `dcb-creative-web` | The user by name, or the agent on its own when the request is clearly creative work on a website. |
| `dcb-ship` | The user by name. The agent may suggest it, and the merge always waits for the owner's "approved" in chat. |
| `dcb-learn`, `dcb-architect` | The user only: they are long conversations. |

## Windows CI

The maintainer paused the Windows CI job on 2026-12-23 because each run takes about 47 minutes. It stays paused until the maintainer asks for it. Restoring it means restoring the `windows-latest` entry in `.github/workflows/ci.yml`, adding a step that runs `tests/pdf-smoke.sh` for `dcb-learn` and `dcb-architect`, fixing whatever fails there, and undoing the "paused" notes in the README, spec 08 and the roadmap.

## Protocol skills

`dcb-ai-setup` generates a written protocol in `docs/ai/README.md` (session start, session end, decisions and questions, done and approval). Spec 01 lists four skills for that protocol. All four are implemented.

| Skill | Moment | Would automate |
|---|---|---|
| `dcb-decide` | during the work | Implemented. Write `docs/ai/decisions/NNNN-<topic>.md` and `docs/ai/questions/NNNN-<topic>.md` with sequential numbers and the required fields, keep the indexes, mark superseded decisions, turn answered questions into decisions, record exceptions to invariants. See the [specification](../specs/dcb-decide.md) and [implementation plan](p14-dcb-decide.md). |
| `dcb-ship` | end of a unit of work | Implemented. Run the verify command, set `awaiting-approval` with a short report, stop for "approved", then `git merge --no-ff` into the integration branch and set `done`. See the [specification](../specs/dcb-ship.md) and [implementation plan](p15-dcb-ship.md). |

`dcb-resume` is implemented and ships in 1.1.0. It reconciles the panel and current unit record with local Git history while keeping the session protocol in place. See the [specification](../specs/dcb-resume.md) and [implementation plan](p12-dcb-resume.md). The protocol's existing rule and native hook also support resumption when the skill is absent (DD-11).

`dcb-handoff` is implemented and ships in 1.2.0. At the end of a session it commits the session's work together with its record on the unit's branch. See the [specification](../specs/dcb-handoff.md) and [implementation plan](p13-dcb-handoff.md).

## Project understanding skill: `dcb-learn`

Implemented. It helps the person, not the agent, understand a project whose code an agent wrote, until they can explain it to someone else. The agent explains a piece, asks with multiple choice and corrects; each stage ends with one sentence from the user, and the study ends with a rehearsal. It also draws the system as a PDF, on request. The study stays on the user's machine, in a folder that Git ignores, so it is the one skill that does not share records in `docs/ai/`.

See the [specification](../specs/dcb-learn.md) and [implementation plan](p16-dcb-learn.md).

## System design skill: `dcb-architect`

Implemented. It helps the user design a system at its start, or a change to one that already runs, according to what they actually need. The user makes every choice, one at a time, and the agent helps with options, a suggestion and the reason. It leaves a short document that another agent can build from, with a diagram in Mermaid and, on request, as a PDF. It ships in 1.2.0 without the real design by the maintainer that spec §7 asks for, by the maintainer's decision. Known limit: the builder test (A15) has not passed.

See the [specification](../specs/dcb-architect.md) and [implementation plan](p17-dcb-architect.md).

## Creative web skill: `dcb-creative-web`

Implemented. It creates, redesigns, refines, reviews and prototypes websites whose motion comes from the client's own subject, also from only the address of a present site. It works on its own and shares no records in `docs/ai/`. It ships in 1.2.0. The maintainer judged two whole sites at the level ([results](../../tests/scenarios/results/2026-12-26-creative-web-builds.md)). Known limit: four behavior scenarios failed and were not repeated with the final text.

See the [specification](../specs/dcb-creative-web.md) and [implementation plan](p18-dcb-creative-web.md).
