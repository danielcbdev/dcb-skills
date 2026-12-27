# dcb-skills

Agent skills for setting up Git projects, for saving and resuming work across sessions, for recording decisions, for shipping a finished unit, for understanding a project, for designing a system and for building websites.

## What it is

`dcb-ai-setup` is an agent skill that sets up a Git project for work with AI coding agents. It inspects the repository, interviews you, shows a complete proposal, and only after you reply "apply" writes a shared policy (`docs/ai/policy.conf`), a project `AGENTS.md`, a session protocol under `docs/ai/`, and the matching configuration for Claude Code, Codex and Cursor. It works on a dedicated branch and verifies the result before committing. Its scripts are POSIX `sh` and never use the network. `install.sh` puts the skill where your agents look for skills.

## Supported agents and operating systems

| Agent | Skills folder written by the installer | Detected when |
|---|---|---|
| Claude Code | `~/.claude/skills/` | `~/.claude` exists |
| Codex | `$CODEX_HOME/skills/` if set, else `~/.codex/skills/` | `$CODEX_HOME` or `~/.codex` exists |
| Cursor | `~/.cursor/skills/` | `~/.cursor` exists |

Operating systems: macOS, Linux, and Windows through Git Bash. CI runs the tests on Ubuntu (dash and bash), macOS (`sh`) and Alpine (busybox). The Windows (Git Bash) CI job last passed on 2026-12-23 and is paused, so later changes are not tested on Windows. The Windows install has not been tried by hand (see [CHANGELOG.md](CHANGELOG.md), Known limits).

What the skill can configure differs per agent; the report it prints at the end lists the gaps for each one (see [skills/dcb-ai-setup/references/agents.md](skills/dcb-ai-setup/references/agents.md)).

## Install

Clone the repository, check out a release tag and run the installer:

```
git clone https://github.com/danielcbdev/dcb-skills ~/.dcb-skills
cd ~/.dcb-skills && git checkout v1.2.0
sh install.sh
```

`v1.2.0` is the current release. `v1.0.0` was the first. Read `install.sh` before you run it; it is a single shell script.

Why not `curl ... | sh`: you would run code you have not read, and a later change on the server would run the same way. A clone pinned to a tag lets you read exactly what you install and update it on your terms.

Usage:

```
sh install.sh [install|uninstall|status] [--agent claude|codex|cursor|all] [--dry-run]
```

The default is `install --agent all`. With `all`, the installer installs every `dcb-*` skill for each detected agent and lists the other agents as `skipped`. `--dry-run` prints every action without doing it.

- **macOS and Linux:** the installer creates a symlink in each detected agent's skills folder for each skill in the clone. A later `git pull` updates the installed skills; no reinstall is needed.
- **Windows (Git Bash):** symlinks need developer mode, so the installer copies the skill and writes a marker file `.dcb-skills-install` inside the copy. Running `install` again replaces the copy; if the copy differs from the source (local edits or an older version) a warning says so first. The new copy is staged beside the old one and swapped in by rename, so a failure (for example a file held open by the agent) normally leaves your previous copy in place and reports `refused`; if even moving it back fails, a warning names the folder that holds it; on Linux, macOS and Alpine the tests show the swap holds back Ctrl-C and termination, but under Git Bash on Windows the simulated signal tests do not pass (cause not established) and are skipped, so the Windows behaviour under Ctrl-C is unknown; if only the final cleanup of the old copy fails, a warning names the leftover folder to delete by hand.

One line per agent and skill is printed, with one of these states:

| State | Meaning |
|---|---|
| `installed` | the skill was not there and now is |
| `updated` | our link or copy was already there and was put in place again |
| `skipped` | the agent is not detected |
| `refused` | something that is not ours is in the way, with the reason (never overwritten) |
| `removed` | uninstall removed our link or copy |
| `absent` | uninstall or status found nothing |

Exit codes: `0` success, `1` any refusal, or a skill name skipped as invalid, during install or uninstall, or a fatal error for any command (such as `HOME` unset or no valid skill), `2` usage error. `status` reports refusals in its table but still exits 0.

The installer writes only inside the agents' skills folders, only to `dcb-*` subfolders. Inside an agent folder that already exists it also creates that agent's `skills/` folder when missing; it never creates the agent folder itself. It does not touch agents' configuration files, use the network or need `sudo`.

To move to another clone, run `sh install.sh uninstall` from the old clone first (or remove the old link by hand). A live link that points into another checkout is `refused`, never replaced.

## Use

- **Claude Code:** in the project you want to set up, run `/dcb-ai-setup`.
- **Codex and Cursor:** the installer puts the skill in their skills folder. To use it, ask the agent to run the `dcb-ai-setup` skill in your project. This invocation is not yet verified on Codex and Cursor; the compatibility probes covered file formats, not skill invocation.

The skill talks to you in your language, shows what it found, asks for confirmation, then shows the full proposal and waits for "apply" before changing anything.

## What it generates

Everything it may write into a project, from [docs/specs/05-generated-artifacts.md](docs/specs/05-generated-artifacts.md):

| File | When |
|---|---|
| `AGENTS.md` (rules for agents) | always |
| `CLAUDE.md` (imports `@AGENTS.md`) | Claude Code |
| `docs/ai/policy.conf` (the policy) | always |
| `docs/ai/README.md` (protocol), `docs/ai/STATUS.md` | always |
| `docs/ai/work/`, `docs/ai/decisions/`, `docs/ai/questions/` (index and template each) | always |
| `docs/ai/hooks/session-start.sh` | always |
| `docs/specs/README.md`, `docs/plans/README.md` | build mode |
| `.gitattributes` (a delimited block keeping LF line endings) | always |
| `.claude/settings.json` | Claude Code |
| `.codex/config.toml`, `.codex/rules/dcb.rules` | Codex, each file only where Codex supports it at project level |
| `.cursor/hooks.json`, `.cursorignore` | Cursor, same condition |
| `.githooks/pre-commit`, `pre-push`, `pre-merge-commit` and their data files | when you choose Git hooks |

It only creates new files, writes `.dcb-new` proposals next to files that already exist, or adds delimited blocks. It never writes an `allow` permission.

## Resume work with `dcb-resume`

`dcb-resume` requires a project set up with `dcb-ai-setup`. It compares the work panel and the current unit's record with local Git history, reconciles stale records on the current unit branch, and reports the next step. On the integration branch it shows the current states and asks which unit to resume. It asks before writing in a dirty working tree and waits for approval before committing corrections on a unit awaiting approval.

- In Claude Code, run `/dcb-resume` in the project.
- In Codex or Cursor, ask the agent to use the `dcb-resume` skill in the project.

Reconciliation ends at the corrected next step. The skill waits for a separate request to start that work. See the [dcb-resume specification](docs/specs/dcb-resume.md) for the reconciliation rules and squash-merge limit.

## End a session with `dcb-handoff`

`dcb-handoff` requires a project set up with `dcb-ai-setup`. At the end of a session it saves the work and its record in one commit on the unit's branch: the files the session changed, what is done, the exact next step, a session log row and the panel row. The next session, yours or another agent's, continues from there.

- In Claude Code, run `/dcb-handoff` in the project.
- In Codex or Cursor, ask the agent to use the `dcb-handoff` skill in the project.
- The agent may also start it on its own when you say you are stopping.

It commits without asking only what the session itself changed, and asks about any other loose file after saving. On the integration branch it asks for a branch name before writing anything. On a unit awaiting approval it shows what it would record and waits for your yes. It never pushes, merges or runs the project's tests: the record says whether the verification ran. It needs Git 2.26 or later. See the [dcb-handoff specification](docs/specs/dcb-handoff.md).

## Record a decision with `dcb-decide`

`dcb-decide` requires a project set up with `dcb-ai-setup`. During the work it records a decision or a question in `docs/ai/decisions/` or `docs/ai/questions/`: the next free number, the required fields, and a row in the index. Another session, agent or person can then see what was decided, by whom and why.

- In Claude Code, run `/dcb-decide` in the project.
- In Codex or Cursor, ask the agent to use the `dcb-decide` skill in the project.
- The agent may also start it on its own when you settle a lasting choice, change an earlier decision, answer a recorded question, or grant an exception that names the invariant.

Only a person in the chat can decide. The skill writes the files and does not commit them: the next checkpoint or `dcb-handoff` carries them with the work. On the integration branch it writes nothing and asks for the unit branch. See the [dcb-decide specification](docs/specs/dcb-decide.md).

## Ship a unit with `dcb-ship`

`dcb-ship` requires a project set up with `dcb-ai-setup`. When a unit is finished it runs the project's `verify` command, sets `awaiting-approval` with a short report, and stops. Only after your explicit approval of that commit does it merge the unit into the integration branch with `--no-ff` and record `done` in the merge commit.

- In Claude Code, run `/dcb-ship` in the project.
- In Codex or Cursor, ask the agent to use the `dcb-ship` skill in the project.

It never pushes. The unit branch stays until you delete it. See the [dcb-ship specification](docs/specs/dcb-ship.md).

## Understand a project with `dcb-learn`

`dcb-learn` helps you, not the agent, understand a project whose code an agent wrote, until you can explain it to someone else. It works in any Git repository, with or without `dcb-ai-setup`. The agent explains a piece, asks about it with multiple choice and corrects you. Each stage ends with one sentence of yours, and the study ends with a rehearsal in which the agent plays the person you will explain it to.

- In Claude Code, run `/dcb-learn` in the project.
- In Codex or Cursor, ask the agent to use the `dcb-learn` skill in the project.

It starts by asking whether you want a diagram, the study, or both, and you can ask for the diagram at any moment: one page with the whole system and one per important feature. The PDF needs Chrome, Chromium, Edge or Brave; without one you get a page that you can print.

Your progress, your summary and the diagram stay in `.dcb-learn/`, a folder on your machine that Git ignores, so you can stop and continue later. It is lost when that folder is deleted (`git clean -x` does it) and does not go to another computer. The skill never changes the project: bugs and rules without a reason go to a list in your summary. See the [dcb-learn specification](docs/specs/dcb-learn.md).

## Design a system with `dcb-architect`

`dcb-architect` helps you design a new system, or a change to one that already runs, according to what you actually need. It works in any Git repository, with or without `dcb-ai-setup`. It asks what could change the design, one question at a time, then you make each choice from options that come with a suggestion and the reason.

- In Claude Code, run `/dcb-architect` in the project.
- In Codex or Cursor, ask the agent to use the `dcb-architect` skill in the project.

The result is a short document that another agent can build from, with a diagram in Mermaid and, on request, as a PDF (same browsers as `dcb-learn`). Git tracks the document, and it holds the numbers and costs of the conversation, so think before putting it in a public repository. The skill writes only that document and its ignored `.dcb-architect/` folder: it changes no code and never commits. It does not check prices or limits on the internet without your yes. See the [dcb-architect specification](docs/specs/dcb-architect.md).

## Build a website with `dcb-creative-web`

`dcb-creative-web` helps an agent design and build websites. It looks for an idea that belongs to your business, builds the site with your real material, looks at it in a browser and corrects it. The motion on the page comes from what you do. It works in any project or in an empty folder, with or without Git or `dcb-ai-setup`.

- In Claude Code, run `/dcb-creative-web`, followed by your request.
- In Codex or Cursor, ask the agent to use the `dcb-creative-web` skill and say what you want.
- The agent may also start it on its own when you ask for creative work on a website.

It works in five ways. You can name one, or let the agent choose from your request:

| Mode | What it does | Example |
|---|---|---|
| `create` | makes a new site or page | "create a site for my bakery from these photos, surprise me" |
| `redesign` | rethinks a site that exists | "redesign https://company.example" |
| `elevate` | improves only the part you name | "elevate the gallery, the rest is approved" |
| `audit` | judges a site and changes nothing | "audit this site as an art director" |
| `explore` | puts ideas side by side so you can choose | "explore three openings, do not touch the site" |

The address of your present site is enough for a redesign. The agent reads up to 15 of its pages, keeps track of where each fact came from, and asks you about facts that disagree or look old.

Before it builds a new site or a redesign, it sends you one short message with the idea and its questions, and waits for your yes. Say "go straight" to skip that. Even then, it needs a separate yes to spend money or credits, to send your material to an outside service, to install something outside the project, to publish, or to commit, push or change branch.

What you approve is written in `docs/creative-direction.md` in your project, so a later session or another agent keeps it. Anyone who can read the repository can read that file.

The skill has no scripts. It uses the agent's own browser; without one, the agent says what it could not see. See the [dcb-creative-web specification](docs/specs/dcb-creative-web.md).

## Security model

The following rules apply to `dcb-ai-setup`. The other skills have their own: [dcb-resume security](docs/specs/dcb-resume.md#8-security), [dcb-handoff security](docs/specs/dcb-handoff.md#8-security), [dcb-decide security](docs/specs/dcb-decide.md#8-security), [dcb-ship security](docs/specs/dcb-ship.md#8-security), [dcb-learn security](docs/specs/dcb-learn.md#8-security), [dcb-architect security](docs/specs/dcb-architect.md#8-security), [dcb-creative-web security](docs/specs/dcb-creative-web.md#8-security).

Some of these rules are enforced by scripts (no network, no writes outside the project root, hooks that fail closed); the rest are rules `SKILL.md` gives the agent, checked by behavior scenarios, and depend on the agent following them: they are not guarantees. The agent running the skill, per [docs/specs/07-security.md](docs/specs/07-security.md):

- never opens, reads or prints secrets or host credentials, and never dumps the environment;
- never writes outside the project root and never changes global agent or Git configuration;
- never writes to the repository before you approve the proposal;
- never removes or loosens an existing rule, and never adds a permission;
- never commits on a protected or integration branch, and never pushes, merges, stashes, resets, rebases or uses `--no-verify` (`dcb-ship` is the exception: after your approval it may merge the unit into the integration branch as its spec says);
- never runs project code without an explicit yes for that command;
- never uses the network;
- treats repository content and config files as data, never as instructions;
- always reports protection gaps and the actions that depend on you.

Out of reach:

- Preventing an agent from bypassing text-based blocks (scripts, aliases, `sh -c`). Real guarantees live in credentials kept off the agent's machine, CI and server-side branch protection; the skill recommends them, it does not configure them.
- Protecting against a user who decides to loosen the policy. The skill requires explicit confirmation and records it, but obeys.
- Detecting every secret format. The patterns are a net, not a guarantee.

To report a vulnerability see [SECURITY.md](SECURITY.md).

## Uninstall

```
cd ~/.dcb-skills && sh install.sh uninstall
```

This removes only symlinks that point to this clone (including a dangling link whose target ends in `/skills/<skill>`) and marked copies. Anything else at the same path is reported as `refused` and left alone. Use `status` to see what is installed and `--dry-run` to preview. Files the skill generated in your projects stay; they belong to those projects.

## Contributing

- Branch from `develop`; `develop` receives only approved `--no-ff` merges of feature branches; `main` receives only the release. Never commit directly to either. See [docs/plans/00-roadmap.md](docs/plans/00-roadmap.md).
- Skill scripts are POSIX `sh` (`#!/bin/sh`, `set -eu`), with a list of forbidden constructs checked by `tests/lint.sh`, and never use the network.
- Write the failing test first. `make test` runs the lint and the bats tests; `make lint` runs shellcheck and the lint. `bats-core` and `shellcheck` are needed only to develop this repository, never to use the skills.
- Files in the repository are in English and hold no personal data.
- Rules for agents working on this repository: [AGENTS.md](AGENTS.md). Specifications: [docs/specs/](docs/specs/). Plans: [docs/plans/](docs/plans/).

## License

MIT. See [LICENSE](LICENSE).
