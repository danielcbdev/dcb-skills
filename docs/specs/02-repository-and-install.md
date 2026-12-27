# 02 · Repository and install

## Layout of the `dcb-skills` repository

```
dcb-skills/
├── README.md                  what it is, install, limits (README.pt-BR.md: translation)
├── LICENSE                    MIT
├── SECURITY.md                how to report vulnerabilities; guarantees and non-guarantees
├── CHANGELOG.md               Keep a Changelog + SemVer
├── AGENTS.md                  rules for agents working ON THIS repository
├── CLAUDE.md                  @AGENTS.md
├── Makefile                   developer convenience only (test, lint); the skill never depends on it
├── .gitattributes             LF enforced for *.sh, *.tmpl, *.md, *.conf
├── .editorconfig
├── .github/workflows/ci.yml   shellcheck + bats on ubuntu, macos, windows; dash on ubuntu
├── install.sh                 install / update / uninstall / status
├── skills/
│   └── dcb-ai-setup/
│       ├── SKILL.md           ≤ 500 lines
│       ├── references/        read on demand by the agent
│       │   ├── interview.md
│       │   ├── migration.md
│       │   ├── agents.md
│       │   ├── security.md
│       │   └── production-tools.md
│       ├── templates/
│       │   ├── en/            document templates (spec 05)
│       │   ├── pt-BR/         same structure and markers, Portuguese prose
│       │   └── common/        language-free static scripts (session-start.sh, githooks/)
│       └── scripts/
│           ├── lib/common.sh
│           ├── lib/policy.sh
│           ├── lib/capabilities.sh   per-agent capabilities confirmed in P02
│           ├── data/                 fixed-base lists, host credential paths (data, never code)
│           ├── policy-write.sh
│           ├── detect.sh
│           ├── inspect-host.sh
│           ├── render.sh
│           ├── gen-claude.sh
│           ├── gen-codex.sh
│           ├── gen-cursor.sh
│           ├── gen-githooks.sh
│           ├── stage.sh
│           ├── branch.sh
│           ├── apply.sh
│           ├── verify.sh
│           └── commit.sh
├── tests/
│   ├── helpers/               test helpers (temp repo, secret canary, fake HOME)
│   ├── fixtures/              sample project trees (no .git; tests initialize them)
│   ├── unit/                  *.bats, one file per script
│   ├── lint.sh                repository lint (forbidden constructs)
│   ├── scenarios/             skill behavior scenarios (markdown) + rubric
│   ├── compat/                manual agent capability probes (P02), not run in CI
│   └── acceptance/            acceptance run records (P10)
└── docs/
    ├── specs/                 this set
    └── plans/                 implementation plans
```

Naming: every skill in the set starts with `dcb-`. Scripts are always invoked through the interpreter (`sh scripts/x.sh`), never by bare path, because packagers and Windows may drop the executable bit.

## Shell and portability

| Item | Rule |
|---|---|
| Dialect | POSIX `sh`. Shebang `#!/bin/sh`. `local` is allowed (dash, bash, ksh and busybox support it). |
| Tested shells | `dash` (Ubuntu), `bash 3.2` in sh mode (macOS `/bin/sh`), Git for Windows `bash`. |
| Forbidden | Arrays, `[[ ]]`, `$'…'`, `<<<`, `source` (use `.`), `echo -e`/`-n` (use `printf`), `sed -i`, `readlink -f`, `realpath`, `grep -P`, `find -print0`, `stat`, `eval`. |
| Allowed utilities | `sh`, `printf`, `cat`, `awk`, `sed`, `grep -E`, `find`, `sort`, `uniq`, `tr`, `cut`, `head`, `tail`, `wc`, `ls`, `mkdir`, `rmdir`, `cp`, `mv`, `rm`, `chmod`, `mktemp`, `date`, `uname`, `git`, `cmp`, `diff`, `od`; `sleep` only in the `lib/learn.sh` that `dcb-learn` and `dcb-architect` share, to wait for the browser. Apply publishes new files with `link` or a checked exact-target `ln -T` fallback. |
| Optional (used only if present, never required) | `jq`, `python3`, `node` to **validate** JSON after a merge. When absent, the report marks "JSON not validated". |
| Shell options | Every script starts with `set -eu`. Variables always quoted. `--` before externally supplied paths. |
| Line endings | LF for everything executed or generated. The repository's `.gitattributes` enforces it; generated project files also (spec 05). |
| Network | No script touches the network. Enforced by test (spec 08). |
| Developer tools | `bats-core` and `shellcheck` are required **only** to develop `dcb-skills` (and in CI). Skill users do not need them. |

## `install.sh`

### Usage

```
sh install.sh [install|uninstall|status] [--agent claude|codex|cursor|all] [--dry-run]
```

Default: `install --agent all`.

### Targets

| Agent | User skills folder | Detected by |
|---|---|---|
| Claude Code | `$HOME/.claude/skills/` | `$HOME/.claude` exists |
| Codex | `$CODEX_HOME/skills/` if set, else `$HOME/.codex/skills/` | `$CODEX_HOME` or `$HOME/.codex` exists |
| Cursor | `$HOME/.cursor/skills/` | `$HOME/.cursor` exists |

With `--agent all`, it installs only into detected agents and lists the undetected ones. On Windows (Git Bash), `$HOME` is the user profile and the folders are the same.

### Method

- **macOS and Linux:** symlink `<target>/<skill>` → `<repo>/skills/<skill>`. Updating `dcb-skills` (`git pull`) updates the skill without reinstalling.
- **Windows** (`uname` contains `MINGW`, `MSYS` or `CYGWIN`): **copy**, because symlinks require developer mode. The copy gets a marker file `.dcb-skills-install` with the version and source path. Running `install` again replaces the copy.

### Installer safety rules

1. Writes only inside the agents' skills folders, and only to subfolders prefixed `dcb-`.
2. If the target exists and is **neither** a symlink to this repository **nor** a marked copy: refuse and explain. Never overwrites someone else's skill.
3. `uninstall` removes only symlinks pointing to this repository and marked copies.
4. No downloads, no network, no `sudo`, no changes to agents' config files.
5. `--dry-run` prints every action without executing it.
6. Before install or uninstall, inspect six-alphanumeric-character `.new.` and `.old.` swap leftovers for each skill. Remove only a non-symlink new directory with the marker, an empty old directory, or an old directory containing only a non-symlink `prev` directory with the marker. Warn about other candidates and leave them untouched. Dry-run reports removals without performing them.
7. Final output: agent × skill × state table (`installed`, `updated`, `skipped`, `refused`, `removed`, `dangling`).

### Recommended install (README)

Decided by the maintainer on 2026-12-27: the README teaches one remote command, `npx skills add danielcbdev/dcb-skills -g`. It uses the third-party `skills` installer, which reads `skills/` from the default branch, so it installs the last release. `docs/guide.md` keeps the clone below for whoever wants no Node.js, or wants to read the code before it runs:

```
git clone https://github.com/danielcbdev/dcb-skills ~/.dcb-skills
cd ~/.dcb-skills && git checkout v1.0.0
sh install.sh
```

The guide discourages `curl … | sh` and explains why (users should be able to read what they install). Versions are published as tags, signed when possible.

## Versioning

SemVer. `1.0.0` is the first version released to `main` (DD-16). `CHANGELOG.md` records each version. The skill version appears in the `SKILL.md` frontmatter (`metadata.version`) and in the generated `policy.conf` (`generator = dcb-ai-setup@<version>`), so a re-run knows which version produced the project's setup.
