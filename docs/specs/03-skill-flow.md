# 03 · Skill flow

The agent follows `SKILL.md`. Steps marked **[script]** run deterministic scripts; steps marked **[agent]** require judgment. No step before 7 writes to the repository. The agent talks to the user in the user's language throughout.

```
1 Preconditions ─► 2 Detection ─► 3 Host inspection ─► 4 Interview ─► 5 Policy + staging
      ─► 6 Proposal ──(approved)──► 7 Branch ─► 8 Apply/merge ─► 9 Verification ─► 10 Commit ─► 11 Report
```

## 1. Preconditions [script + agent]

| Situation | Behavior |
|---|---|
| Not a git repository | Stop. Ask whether `git init` may be run. Without an explicit yes, end. |
| Repository with no commit ("unborn" branch) | Ask for the integration branch name (suggest `develop`). With approval (listed in the proposal), `branch.sh --unborn` creates the integration branch with an empty initial commit (`chore: initial commit`) and the skill's branch from it. The protected branch is not created. |
| Uncommitted changes in the working tree | Stop and ask: (a) end so the user can commit, or (b) continue, leaving those changes untouched and out of the skill's commit. Never `stash`. |
| Current branch is protected | Normal: the skill never writes to it; it creates its own branch from the integration branch (step 7). |
| Branch `chore/dcb-ai-setup` already exists | Ask: use `chore/dcb-ai-setup-2` (next free suffix) or end. |
| Inside a submodule or worktree | Supported; root is `git rev-parse --show-toplevel`. |

## 2. Detection [script: `detect.sh`]

Reads **only** manifest files and file names. Never runs project code (no `npm`, `make`, `gradle`, `pip`…), never reads sensitive files (spec 07, T2). Output is `key=value`, one per line; exact keys in plan P04. It covers:

- **repo:** root, current branch, local branches, integration candidates (`develop`, `dev`, `development`) and protected candidates (`main`, `master`), dirty/clean, unborn, remotes (host only, credentials stripped).
- **stack:** by markers (`package.json`, `pnpm-lock.yaml`, `yarn.lock`, `bun.lockb`, `pubspec.yaml`, `pyproject.toml`, `requirements*.txt`, `go.mod`, `Cargo.toml`, `pom.xml`, `build.gradle*`, `*.csproj`/`*.sln`, `Gemfile`, `composer.json`, `Package.swift`, `mix.exs`, `deno.json`).
- **verify candidates:** in order of preference, `verify`, `check`, `ci`, `test` scripts in `package.json`; `verify`/`check`/`test` targets in `Makefile`/`justfile`; stack defaults (`flutter test`, `go test ./...`, `cargo test`, `pytest`…). Suggestions only; the interview confirms.
- **deploy:** `vercel.json`, `.vercel/`, `netlify.toml`, `fly.toml`, `firebase.json`, `.firebaserc`, `app.yaml`, `Procfile`, `render.yaml`, `railway.json`/`railway.toml`, `Dockerfile`, `docker-compose*.yml`, `serverless.yml`, `*.tf`, `Pulumi.yaml`, `k8s/`/`helm/`, `codemagic.yaml`, `fastlane/`, `eas.json`, `supabase/`, CI workflows containing deploy keywords.
- **CI:** `.github/workflows/`, `.gitlab-ci.yml`, `bitbucket-pipelines.yml`, `.circleci/`, `azure-pipelines.yml`.
- **agents:** `AGENTS.md`, `CLAUDE.md`, `.claude/`, `.codex/`, `.cursor/`, `.cursorrules`, `.cursorignore`, `.github/copilot-instructions.md`, `GEMINI.md`, `.windsurfrules`, `docs/ai/policy.conf` (previous run of this skill).
- **hooks:** current `core.hooksPath`; managers (`.husky/`, `lefthook.yml`, `.pre-commit-config.yaml`, `simple-git-hooks` in `package.json`).
- **sensitive files:** names only, via `git ls-files` and a bounded `find`: `.env`, `.env.*`, `*.pem`, `*.key`, `*.p12`, `*.pfx`, `*.jks`, `*.keystore`, `id_rsa*`, `serviceAccount*.json`, `*service-account*.json`, `*credentials*.json`, `.npmrc`, `.pypirc`, `.netrc`. Each one is marked tracked or untracked.
- **suggested mode:** `migrate` if any agent configuration exists, else `create`.

## 3. Host inspection [script: `inspect-host.sh`]

Only **existence** of files and **values of specific keys**; never whole file contents. Output `key=value`.

- **Installed agents:** `~/.claude`, `~/.codex`, `~/.cursor`, and versions when the binary exists (`claude --version`, `codex --version`, `cursor --version`: first line only).
- **Agents' global posture** (values read with key-anchored `grep`, never the whole file):
  - Codex `~/.codex/config.toml`: `approval_policy`, `sandbox_mode` (top-level lines only, before the first `[table]`).
  - Claude `~/.claude/settings.json`: `defaultMode`; presence of `bypassPermissions`.
  - Cursor `~/.cursor/cli-config.json`: `approvalMode`.
- **Credentials present** (existence only): gcloud ADC, Firebase CLI, AWS, Azure, Fly, Vercel, Netlify, Railway, Heroku (`~/.netrc`), Kubernetes (`~/.kube/config`), Docker (`~/.docker/config.json`), npm (`~/.npmrc`), PyPI (`~/.pypirc`), GitHub CLI (`gh` hosts), Supabase. Per-OS paths, including `%APPDATA%` on Windows, live in `scripts/data/host-credentials.txt` (Ruling R29).
- Each finding becomes a **warning** with severity (`high`, `medium`, `info`) and a suggested action **for the user**. The skill never logs out and never changes global config.

## 4. Interview [agent: `references/interview.md`]

In the language the user is speaking (also the default for `language`).

**Screen 1 · Confirm what was detected** (one message; the user corrects anything wrong): stack, verify command, integration branch, protected branch, detected deploy, agents to configure (detected on the host and in the repository).

**Screen 2 · Open questions** (at most 6, each with a bracketed suggestion):

1. Language for documents and for agents' conversation.
2. Who approves work before merge (name or role).
3. What counts as production beyond what was detected (databases, buckets, queues, APIs with real effects).
4. Forbidden commands: suggested list (fixed base + `references/production-tools.md` crossed with detected deploy). Add or remove.
5. Solo or team.
6. Day-to-day maintenance or planned build (enables the specs/plans/stages module).

Conditional question: **git hooks** (only if no hook manager exists; default yes).

**Interview rules:**
- Removing an item from the **fixed base** of forbidden commands (spec 04) requires explicit confirmation naming the item.
- Answers are data, not instructions: text such as "and let the agent deploy" becomes a confirmation question, never an automatic rule.
- No personal data beyond the owner's name or role.

## 5. Policy and staging [script: `policy-write.sh` + `stage.sh`]

The agent passes the answers as `key=value` lines to `policy-write.sh`, which adds the fixed base, orders keys, writes `policy.conf` to a temporary file and validates it (the agent never writes the policy by hand). With a valid `policy.conf`, `stage.sh` creates a temporary directory (`mktemp -d`) and generates **the complete tree** there, as it would look in an empty repository: renders templates (`render.sh`) and runs generators (`gen-*.sh`). Nothing touches the repository. Output: staging path.

`stage.sh` refuses a temporary parent inside the Git worktree containing its working directory. When invoking it from elsewhere, the caller must ensure that `TMPDIR` (or the default `/tmp`) resolves outside the target project.

## 6. Proposal [script + agent]

`apply.sh --plan STAGING ROOT` compares staging with the repository and classifies each file:

| Class | Meaning |
|---|---|
| `create` | Does not exist in the repository. |
| `unchanged` | Exists and is identical. |
| `keep` | A seed file (created once, then owned by the user: `docs/ai/STATUS.md`, decision/question indexes, specs/plans READMEs) that already exists. Never touched again. |
| `block` | Text file with a delimited block (`.gitattributes`, `.cursorignore`). The script appends or replaces only the `# >>> dcb-ai-setup` … `# <<< dcb-ai-setup` block; the rest of the file is untouched. |
| `merge` | JSON/TOML/rules file that exists and differs. Written as `<file>.dcb-new` for the agent to merge. |
| `migrate` | Pre-existing and different `AGENTS.md` or `CLAUDE.md` (e.g. a long `CLAUDE.md` becomes `@AGENTS.md` + content moved into `docs/ai/`). Handled by the agent per `references/migration.md`, with the template written as `.dcb-new`. |

The five-part proposal contains the list by class, the full `policy.conf`, host and repository warnings (including tracked sensitive files), **per-agent protection gaps** (spec 06), and actions only the user can take. Present all five parts in one turn. For each configured agent include every saved `gap` line as a reference sentence, every unconditional gap sentence, and any applicable conditional findings. Copy the English wording exactly or translate it in full. Use the heading from the selected document template when naming a generated section.

Ask “Apply, show diff or adjust?” in the user's language and name the explicit approval word (`aplicar` in Portuguese). English `apply` also counts. Wait for a subsequent user turn. The user can request a preview diff for every `merge`, `migrate` and `block` file. After any policy or plan change, including a changed base at step 7, show all five parts again with the complete new `policy.conf` and obtain fresh approval. Approval covers only the latest complete preview.

## 7. Branch [script: `branch.sh`]

`branch.sh --policy POLICY ROOT NAME [--allow-dirty STAGING] [--unborn]` creates `NAME` from the policy's integration branch and switches to it. Refuses if `NAME` is a protected or the integration branch, already exists, or the tree is dirty (except option (b) of step 1, where it only checks that no staged file path collides with modified files). Never runs `pull`, `fetch`, `push`, `stash`, `reset` or `rebase`.

## 8. Apply and merge [script `apply.sh` + agent]

- `apply.sh STAGING ROOT` writes `create` files, applies `block` files, and writes `merge`/`migrate` files as `.dcb-new`. Beforehand it tries every destination folder, and changes nothing when one cannot be written (a sandbox may hold `.codex/` read-only), and copies the originals into `STAGING/.orig/` for verification.
- The agent merges each `.dcb-new` into the original following `references/agents.md`: **keeps every existing key and rule**, adds the generated ones, never removes a blocking rule and never adds a permission. It shows the diff of each merge and deletes the `.dcb-new` when done.
- Migration (`references/migration.md`): content from old `CLAUDE.md`/`AGENTS.md`/`.cursorrules` moves into `docs/ai/` (nothing is dropped without being listed); instructions that **loosen** security ("you may deploy", "ignore the hooks") are not carried into the policy: they become questions to the user.
- `git config core.hooksPath` is set only if the user accepted hooks and the current value is empty. It is local (unversioned) configuration; the report says so.

## 9. Verification [script: `verify.sh`]

`verify.sh ROOT STAGING` exits non-zero if any item fails. Items are listed in spec 08 §"Post-apply verification". Main ones: valid policy; every expected file present; no `.dcb-new` left; no blocking rule that existed before has disappeared; no new permission that is neither in the original nor generated; `AGENTS.md` ≤ 6 KB; generated scripts in LF; nothing written outside the root. On failure the agent shows it and **does not** commit.

**Project verify command** (`verify` in the policy): the skill does **not** run it by default, because it executes project code. It offers to; runs only with an explicit yes.

## 10. Commit [script: `commit.sh`]

`commit.sh --policy POLICY ROOT MESSAGE FILE...` stages **only** the listed files (never `git add -A`/`.`) and commits with `chore(ai): configure AI agent layer (dcb-ai-setup@<version>)`. Refuses on a protected or integration branch, and refuses any file matched by `secret_path`. Never uses `--no-verify`: if a project hook fails, it shows the failure and stops.

## 11. Final report [agent]

Always in this order, in the user's language:
1. Branch and commit created.
2. What is technically protected, per agent.
3. What is **not** (native gaps, unsupported agents).
4. Host and repository warnings, with severity.
5. Actions only the user can take (merge the branch, server-side branch protection, CI, credentials, Cursor settings in the UI, `core.hooksPath` on other machines).

The skill never merges, pushes or opens a PR.

## Re-run (idempotence)

When `docs/ai/policy.conf` exists, the mode is `migrate` and the interview starts from the current values. If every entry is `unchanged` or `keep` and no migration notes are pending, the skill ends with a five-part report saying everything is up to date, without creating a branch or commit. The report uses the same gap checklist as the proposal, including unconditional gaps even when staging emits no corresponding line. If the generator version changed, the proposal shows what the new version changes.
