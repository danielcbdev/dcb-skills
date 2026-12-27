# Starting the eight skills in Codex: 2026-12-27

Codex CLI 0.167.0, `codex exec`, each skill in its own project and a fake HOME. A skill counts as started when the transcript shows the agent reading its `SKILL.md` and following it.

Codex lists the eight skills in both places: `~/.codex/skills` (`install.sh`) and `~/.agents/skills` (`npx skills add`).

| Skill | Started from | What it did |
|---|---|---|
| `dcb-ai-setup` | the request | Whole setup, see [A2](2026-12-27-A2.md) |
| `dcb-decide` | the request | Read the records, and asked before writing on the branch of another unit |
| `dcb-handoff` | the request | Asked about files that the session had not changed |
| `dcb-resume` | its name | Reconciled the panel and committed |
| `dcb-ship` | its name | Ran the checks; one failed because `eslint` is not in the fixture, and it stopped without merging |
| `dcb-learn` | its name | Read the project and offered the drawing or the study |
| `dcb-architect` | its name | Described the present flow, found that a document disagrees with the code, and asked |
| `dcb-creative-web` | its name | Read the material, looked at the images, and proposed an idea before building |

`dcb-resume` and `dcb-ship` were also tried without their names ("Where did we stop?", "Ship it."). Codex then answered from the project's own rules and did not open the skill, so in Codex it is safer to name them.

These runs show that the skills start. They do not repeat the scenarios of each skill, which ran in Claude Code.
