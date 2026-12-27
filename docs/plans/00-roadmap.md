# Implementation roadmap · dcb-ai-setup v1.0.0

Specs: [`docs/specs/`](../specs/README.md). Each plan below produces software that is testable on its own, on its own branch from `develop`, merged into `develop` with `--no-ff` after the maintainer's approval. `main` only receives the final merge of P10 (DD-16).

## Order and dependencies

| Plan | Branch | Delivers | Depends on |
|---|---|---|---|
| [P01](p01-foundation.md) | `chore/p01-foundation` | Repository files, CI on 3 OSes, test helpers, repository lint, `lib/common.sh` | — |
| [P02](p02-agent-compatibility.md) | `docs/p02-agent-compatibility` | Native formats confirmed on installed versions; `references/agents.md`; `lib/capabilities.sh`; spec 06 corrected | P01 |
| [P03](p03-policy.md) | `feat/p03-policy` | `lib/policy.sh`, `policy-write.sh` | P01 |
| [P04](p04-detection.md) | `feat/p04-detection` | `detect.sh`, `inspect-host.sh`, fixtures | P01 |
| [P05](p05-templates.md) | `feat/p05-templates` | `render.sh`, `en`/`pt-BR` templates, `session-start.sh` | P03 |
| [P06](p06-generators.md) | `feat/p06-generators` | `gen-claude.sh`, `gen-codex.sh`, `gen-cursor.sh`, `gen-githooks.sh` | P02, P03 |
| [P07](p07-apply.md) | `feat/p07-apply` | `stage.sh`, `apply.sh`, `branch.sh`, `commit.sh`, `verify.sh` | P04, P05, P06 |
| [P08](p08-skill.md) | `feat/p08-skill` | `SKILL.md` + `references/`, RED/GREEN/REFACTOR cycle with scenarios S1–S13 | P07 |
| [P09](p09-installer.md) | `feat/p09-installer` | `install.sh`, README, SECURITY, CHANGELOG | P01 (final README waits for P08) |
| [P10](p10-acceptance-and-release.md) | `release/1.0.0` | End-to-end acceptance, final security review, tag `v1.0.0`, merge into `main` | all |

P02, P03 and P04 can run in parallel (disjoint files). P09 can start after P01; only the final README waits for P08.

## After v1.0.0

| Plan | Branches | Delivers | Depends on |
|---|---|---|---|
| [P11](p11-hardening-1.1.0.md) | `fix/p11-skill-wording`, `fix/p11-installer-signals`, `test/p11-pipeline-coverage`, `fix/p11-minors`, `release/1.1.0` | Done: the 1.0.0 Known limits and deferred minors closed; tag `v1.1.0` | v1.0.0 |
| [P12](p12-dcb-resume.md) | `feat/dcb-resume` | Done: the `dcb-resume` skill reconciles work records with local Git history ([spec](../specs/dcb-resume.md)). Ships in 1.1.0 | v1.0.0 |
| [P13](p13-dcb-handoff.md) | `feat/dcb-handoff` | Done: the `dcb-handoff` skill commits a session's work together with its record ([spec](../specs/dcb-handoff.md)). Ships in 1.2.0 | P12 |
| [P14](p14-dcb-decide.md) | `feat/dcb-decide` | Done: the `dcb-decide` skill records decisions and questions during the work ([spec](../specs/dcb-decide.md)). Ships in 1.2.0 | P13 |
| [P15](p15-dcb-ship.md) | `feat/dcb-ship` | Done: the `dcb-ship` skill verifies a finished unit and, after approval, merges it into the integration branch ([spec](../specs/dcb-ship.md)). Ships in 1.2.0 | P14 |
| [P16](p16-dcb-learn.md) | `feat/dcb-learn` | Done: the `dcb-learn` skill helps the user understand a project until they can explain it, and draws it ([spec](../specs/dcb-learn.md)). Ships in 1.2.0 | v1.1.0 |
| [P17](p17-dcb-architect.md) | `feat/dcb-architect` | Done: the `dcb-architect` skill helps the user design a system, or a change to one, and leaves a document to build from ([spec](../specs/dcb-architect.md)). Ships in 1.2.0 | P16 |
| [P18](p18-dcb-creative-web.md) | `feat/dcb-creative-web` | Done: the `dcb-creative-web` skill designs and builds websites whose motion comes from the client's own subject ([spec](../specs/dcb-creative-web.md)). Ships in 1.2.0. Independent of P17, `dcb-architect` | v1.1.0 |

Implementation status and further skill proposals: [planned-skills.md](planned-skills.md).

## Per-plan cycle

1. `git switch develop && git pull --ff-only && git switch -c <branch>`.
2. Execute tasks in order, TDD: failing test → minimal implementation → passing test → commit (Conventional Commits; scope = script or area, e.g. `feat(policy): …`).
3. At the end: `make test` green locally; push the branch; CI green on every active job (Windows is paused, see [planned-skills.md](planned-skills.md)).
4. Security review of the diff against T1–T17 (spec 07), recorded in the merge message.
5. Stop and ask the maintainer for approval. After "approved": `git switch develop && git merge --no-ff <branch> -m "merge: <plan> · <topic>"` and push `develop`.

## Global constraints (apply to every plan)

- Scripts: POSIX `sh`, `#!/bin/sh`, `set -eu`, no dependencies beyond the utilities in spec 02; forbidden: `eval`, arrays, `[[`, `sed -i`, `readlink -f`, `realpath`, `grep -P`, `stat`, `echo -e/-n`.
- Scripts are always invoked as `sh <script>`, tests included.
- No skill script uses the network, `git config --global`, `push`, `fetch`, `pull`, `stash`, `reset`, `rebase`, `--no-verify`.
- LF everywhere; `.gitattributes` enforces it.
- Everything in this repository is in English (DD-14). Only `templates/pt-BR/`, `README.pt-BR.md` and its images in `docs/assets/readme/` contain Portuguese prose.
- Test names: exactly the ones in spec 08.
- No personal data, tokens or paths from the maintainer's machine in versioned files (public repository, DD-15). Fixtures use fictitious names.
- Developer tools: `bats-core` ≥ 1.10 and `shellcheck` ≥ 0.9 (only for development; install steps in P01).
- Script interfaces (names, arguments, output keys) are defined once, in the plan that creates the script; later plans consume them as written.
