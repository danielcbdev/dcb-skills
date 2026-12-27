# AGENTS.md (dcb-skills)

Rules for agents working on this repository. It holds agent skills; the first is `dcb-ai-setup` (POSIX `sh` scripts).

## Invariants

- Never commit directly to `main` or `develop`. Branch from `develop`; `develop` receives only approved `--no-ff` merges of feature branches; `main` receives only the release. Details: `docs/plans/00-roadmap.md`.
- Skill scripts are POSIX `sh`: `#!/bin/sh` and `set -eu`. Forbidden: `eval`, arrays, `[[`, `sed -i`, `readlink -f`, `realpath`, `grep -P`, `stat`, `echo -e`/`echo -n`, `source`, `<<<`, `$'...'`, `find -print0`.
- Skill scripts never use the network.
- Never read secrets (`.env`, credential files).
- TDD: write the failing test first, then the code.
- English only in versioned files, except `README.pt-BR.md`, the Portuguese texts of its images in `docs/assets/readme/` and `templates/pt-BR/`. A change to `README.md` changes `README.pt-BR.md` too. No personal data, e-mail addresses or local machine paths.

## Precedence

When sources conflict: the maintainer in chat, then the latest spec in `docs/specs/`, then the plans in `docs/plans/`.

## Map

- `docs/specs/` : specifications.
- `docs/plans/` : implementation plans.
- `skills/` : the skills (one folder per skill, prefixed `dcb-`).
- `tests/` : lint, unit tests, fixtures, scenarios.

## Developer commands

`make test` and `make lint` are developer conveniences only; skills never depend on them. `bats-core` and `shellcheck` are dev-only tools (developers and CI), never required by skill users.
