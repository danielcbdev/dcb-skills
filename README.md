<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/map-en-dark.svg">
    <img src="docs/assets/readme/map-en-light.svg" width="100%" alt="dcb-skills: agent skills for Claude Code, Codex and Cursor. A transit map with two lines. The unit line leaves develop at dcb-ai-setup, stops at dcb-decide, dcb-handoff, dcb-resume and dcb-ship, and returns to develop when you approve. The open line, for any project, has dcb-architect, dcb-learn and dcb-creative-web.">
  </picture>
</p>

<p align="center">
  <a href="https://github.com/danielcbdev/dcb-skills/actions/workflows/ci.yml"><img src="https://github.com/danielcbdev/dcb-skills/actions/workflows/ci.yml/badge.svg?branch=main" alt="CI status"></a>
  <a href="https://github.com/danielcbdev/dcb-skills/releases/latest"><img src="https://img.shields.io/github/v/release/danielcbdev/dcb-skills?color=0a5bd3" alt="Latest release"></a>
  <a href="LICENSE"><img src="https://img.shields.io/github/license/danielcbdev/dcb-skills?color=0a5bd3" alt="MIT license"></a>
</p>

<p align="center"><b>English</b> · <a href="README.pt-BR.md">Português</a></p>

A coding agent forgets everything when its session ends, and it can change a repository faster than you can review it. These eight skills keep the state of the work in Git, so any session or agent can continue it, and they leave the decisions to you.

A skill is a folder of instructions and scripts that an agent loads when it needs it. The same eight work in Claude Code, Codex and Cursor.

## The skills

**For a project set up with `dcb-ai-setup`**

| Skill | What it does |
|---|---|
| [`dcb-ai-setup`](docs/guide.md#use) | Inspects the repository, interviews you and proposes shared rules and safeguards for the three agents. |
| [`dcb-decide`](docs/guide.md#record-a-decision-with-dcb-decide) | Records a decision or an open question, with who decided and why. |
| [`dcb-handoff`](docs/guide.md#end-a-session-with-dcb-handoff) | Ends a session with one commit that holds the work and the exact next step. |
| [`dcb-resume`](docs/guide.md#resume-work-with-dcb-resume) | Compares the record with Git, corrects what is stale and shows where to continue. |
| [`dcb-ship`](docs/guide.md#ship-a-unit-with-dcb-ship) | Runs the project's checks, waits for your approval, then merges into the integration branch. |

**For any project**

| Skill | What it does |
|---|---|
| [`dcb-architect`](docs/guide.md#design-a-system-with-dcb-architect) | Helps you design a system one choice at a time, and leaves a document another agent can build from. |
| [`dcb-learn`](docs/guide.md#understand-a-project-with-dcb-learn) | Teaches you a codebase an agent wrote, until you can explain it, and draws it as a PDF. |
| [`dcb-creative-web`](docs/guide.md#build-a-website-with-dcb-creative-web) | Designs and builds websites whose motion comes from what the business does. |

## One unit of work, two days

The status board is a Markdown file in your repository. The skills update it while you talk to the agent.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/board-en-dark.svg">
    <img src="docs/assets/readme/board-en-light.svg" width="100%" alt="The board docs/ai/STATUS.md over two days. You settle a choice and dcb-decide records it. You stop for the day and dcb-handoff commits the work with its next step. The next morning dcb-resume checks the record against Git. You say ship it, dcb-ship runs the checks and the state becomes awaiting-approval. You approve, it merges and the state becomes done.">
  </picture>
</p>

## Nothing is written before you say so

`dcb-ai-setup` shows the complete proposal first. Only after you reply "apply" does it write, on its own branch, and it verifies the result before it asks to commit.

<p align="center">
  <img src="docs/assets/readme/ticket-en.svg" width="100%" alt="A ticket that lists the proposed files: AGENTS.md, docs/ai/policy.conf, docs/ai/STATUS.md, .claude/settings.json and .githooks/pre-commit. The word apply is stamped on it, and only then each file is marked as written.">
</p>

Scripts enforce part of the safety: they never use the network, and they refuse to write outside the project. The rest are instructions the agent has to follow, tested with written scenarios. They are not guarantees, and the [security model](docs/guide.md#security-model) says which is which.

## Install

```sh
git clone https://github.com/danielcbdev/dcb-skills ~/.dcb-skills
cd ~/.dcb-skills && git checkout v1.2.0
sh install.sh
```

The installer finds the agents you have and links every skill into their folders. Add `--dry-run` to see each action first. Then open your project in the agent:

- **Claude Code:** run `/dcb-ai-setup`.
- **Codex and Cursor:** ask the agent to use the `dcb-ai-setup` skill.

It runs on macOS, Linux and Windows (Git Bash). Updating, removing and every option are in the [guide](docs/guide.md#install).

## How it is built

- **Portable shell, no dependencies.** The scripts are POSIX `sh` and need only Git and the standard utilities. CI runs them with dash, bash, the macOS `sh` and busybox.
- **Tests first.** More than 1,200 automated tests cover the scripts, including hostile file names, symlinks and interrupted runs.
- **Agent behavior is tested too.** About 90 written scenarios put an agent under pressure, such as a forged approval or an instruction hidden in a README, and the [results](tests/scenarios/results/) are in the repository, failures included.
- **A lint that acts as a security gate.** It rejects network tools, `eval`, history rewriting and writes to the home folder in skill scripts.
- **Written before it was coded.** Each skill has a [specification](docs/specs/README.md) with its goals, limits and threats, and a [plan](docs/plans/00-roadmap.md).

## Known limits

- The Windows tests last passed on 2026-12-23 and are paused, so 1.2.0 was not tested there.
- Starting the skills in Codex and Cursor was not fully verified.
- Four of the `dcb-creative-web` scenarios failed in their only run.

The [changelog](CHANGELOG.md) has the full list for each release.

## More

[Guide](docs/guide.md) · [Specifications](docs/specs/README.md) · [Changelog](CHANGELOG.md) · [Report a vulnerability](SECURITY.md)

To contribute, branch from `develop`, write the failing test first and run `make test`. The rules are in [AGENTS.md](AGENTS.md).

[MIT license](LICENSE)
