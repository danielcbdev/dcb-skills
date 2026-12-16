# P04 · Detection and Host Inspection Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Describe a repository and its host as `key=value` facts without ever reading a secret, running project code or touching the network.

**Architecture:** `detect.sh` inspects the repository through file existence, `git` plumbing and narrow `grep`s on manifests; `inspect-host.sh` checks the user's machine through existence tests and key-anchored `grep`s on agent configs. Both print facts only; interpretation happens in the skill.

**Tech Stack:** POSIX sh, git, grep -E, find, awk.

**Spec:** `docs/specs/03-skill-flow.md` §2–3, `docs/specs/07-security.md` (T2, T3, T6, T15, T16), `docs/specs/08-quality-and-testing.md`

**Branch:** `feat/p04-detection` from `develop`.

## Global Constraints

See `docs/plans/00-roadmap.md`. Additionally:
- Files these scripts may **read** (content): `package.json`, `Makefile`, `justfile`, `pubspec.yaml`, `pyproject.toml`, `go.mod`, `Cargo.toml`, files under `.github/workflows/`, `.gitlab-ci.yml`, and the three global agent config files (key-anchored `grep` only). Every other file is checked by name/existence only.
- `find` always prunes `.git`, `node_modules`, `vendor`, `build`, `dist`, `.dart_tool`, `.venv`, `target`, `Pods`; output capped at 200 entries (`…truncated=yes` when hit).

## Review Focus

1. Huge monorepo: detection must stay fast → prune list + cap; test `detect_caps_secret_listing` with 250 `.env.*` files ⇒ 200 lines + truncated flag.
2. `package.json` with a script named `verify` inside a nested object (e.g. `"config": {"verify": …}`): only top-level `scripts` keys count → test `detect_verify_only_from_scripts_block`.
3. Remote URL formats `https://user:tok@host/x`, `ssh://git@host:22/x`, `git@host:x`, `file:///x` → host only, never userinfo; `file` ⇒ `local` → covered by `detect_strips_credentials_from_remote_url`.
4. Codex `config.toml` where `approval_policy` appears inside a `[profiles.x]` table only: must **not** be reported as top-level → `host_reads_only_top_level_codex_keys`.
5. Repo whose current directory is a subdirectory: `detect.sh` resolves the toplevel → test `detect_from_subdirectory`.

---

### Task 1: Fixtures

**Files:**
- Create: `tests/fixtures/{node-vercel,python-fly,flutter-firebase,go-plain,existing-ai,husky,hostile-names,exec-trap,tracked-secret,fake-home}/…` per spec 08 § Fixtures; `tests/helpers/common.bash` gains `make_symlink_escape` (creates `docs/ai` → outside dir; `skip` if `ln -s` fails).

- [ ] **Step 1:** Create fixtures. Sensitive files contain the literal placeholder `@@CANARY@@`; `make_repo` replaces it with `$CANARY` after copying (so the canary is random per run). `tracked-secret` commits `.env` in `make_repo` (helper flag `make_repo tracked-secret --commit-all`). `exec-trap` targets run `touch SENTINEL_EXECUTED`.
- [ ] **Step 2:** Commit: `test: add project and host fixtures`.

### Task 2: `detect.sh`

**Files:**
- Create: `skills/dcb-ai-setup/scripts/detect.sh`, `tests/unit/detect.bats`

**Interfaces:**
- Consumes: `lib/common.sh`.
- Produces: `sh detect.sh [DIR]` (default `.`) → stdout, one fact per line, in this key order (list keys repeat):

```
repo.root=<abs path>
repo.unborn=yes|no
repo.dirty=yes|no
repo.branch=<current branch or empty>
repo.branch_local=<name>                 (list)
repo.integration_candidate=<develop|dev|development or empty>
repo.protected_candidate=<main|master; "main" when unborn>
repo.remote_host=<host|local>            (list)
stack=<node|deno|bun|flutter|dart|python|go|rust|jvm-maven|jvm-gradle|dotnet|ruby|php|swift|elixir>   (list)
pkg_manager=<npm|pnpm|yarn|bun>
verify.candidate=<command>               (list, preference order)
deploy=<vercel|netlify|fly|firebase|appengine|heroku|render|railway|docker|compose|serverless|terraform|pulumi|kubernetes|helm|codemagic|fastlane|eas|supabase|ci-deploy>   (list)
ci=<github-actions|gitlab|bitbucket|circleci|azure>   (list)
agent.file=<relative path>               (list)
agent.kind=<claude|codex|cursor|copilot|gemini|windsurf>   (list)
dcb.policy=yes|no
hooks.manager=<husky|lefthook|pre-commit|simple-git-hooks|none>
hooks.path=<core.hooksPath value or empty>
secret.tracked=<relative path>           (list)
secret.untracked=<relative path>         (list)
secret.truncated=yes|no
mode.suggested=create|migrate
```
- Exits 1 with `dcb: error: not a git repository` outside a repo. Never prints file contents.

- [ ] **Step 1: Write failing tests** (exact names from spec 08 plus Review Focus):

| Test | Assertion |
|---|---|
| `detect_node_vercel` | `stack=node`, `pkg_manager=npm`, first `verify.candidate=npm run verify`, `deploy=vercel`, `secret.untracked=.env`, no `secret.*=.env.example` |
| `detect_python_fly` | `stack=python`, `verify.candidate=make verify`, `deploy=fly` |
| `detect_flutter_firebase` | `stack=flutter`, `deploy=firebase`, `secret.untracked=key.jks`; `android/app/google-services.json` is **not** listed (not a secret pattern: it holds public client config) |
| `detect_empty` | no `stack=`, `mode.suggested=create` |
| `detect_existing_ai_suggests_migrate` | `agent.kind=claude`, `agent.kind=cursor`, `mode.suggested=migrate` |
| `detect_husky` | `hooks.manager=husky` |
| `detect_flags_tracked_env` | `secret.tracked=.env` |
| `detect_lists_secret_names_only` + `no_canary_in_any_output` | output never contains `$CANARY` (run on every fixture) |
| `detect_never_executes_project_code` | on `exec-trap`, `SENTINEL_EXECUTED` absent afterwards |
| `detect_strips_credentials_from_remote_url` | remotes `https://u:tok@example.com/r.git`, `git@example.org:r.git` ⇒ hosts only; output lacks `tok` and `u:` |
| `detect_unborn_repo` | fresh `git init` ⇒ `repo.unborn=yes`, `repo.protected_candidate=main` |
| `detect_dirty_tree` | modified tracked file ⇒ `repo.dirty=yes` |
| `detect_hostile_names_safe` | on `hostile-names`, exit 0, `pwned` file absent |
| `detect_caps_secret_listing` | 250 `.env.N` files ⇒ 200 secret lines + `secret.truncated=yes` |
| `detect_verify_only_from_scripts_block` | nested `"verify"` outside `scripts` ignored |
| `detect_from_subdirectory` | run from `REPO/src` ⇒ `repo.root=$REPO` |

- [ ] **Step 2:** FAIL. **Step 3:** Implement. Notes: `package.json` scripts read with an awk state machine that enters the top-level `"scripts": {` object and reads `"name":` keys until its closing brace (depth counting); `Makefile` targets with `grep -E '^(verify|check|test):'`; deploy keywords in CI files: `deploy|vercel|netlify|fly deploy|firebase deploy|gcloud|kubectl|helm|terraform apply`.
- [ ] **Step 4:** PASS; shellcheck + lint clean. **Step 5:** Commit: `feat(detect): describe repository stack, agents, deploy and sensitive files`.

### Task 3: `inspect-host.sh`

**Files:**
- Create: `skills/dcb-ai-setup/scripts/inspect-host.sh`, `skills/dcb-ai-setup/scripts/data/host-credentials.txt`, `tests/unit/inspect-host.bats`

**Interfaces:**
- Consumes: `lib/common.sh`.
- Produces: `data/host-credentials.txt`: lines `<id> <os|any> <path relative to $HOME or %APPDATA%>` (e.g. `gcloud-adc any .config/gcloud/application_default_credentials.json`, `gcloud-adc windows APPDATA/gcloud/application_default_credentials.json`, `aws any .aws/credentials`, `firebase-cli any .config/configstore/firebase-tools.json`, `kube any .kube/config`, `docker any .docker/config.json`, `npm any .npmrc`, `pypi any .pypirc`, `netrc any .netrc`, `gh any .config/gh/hosts.yml`, `gh windows APPDATA/GitHub CLI/hosts.yml`, `fly any .fly/config.yml`, `vercel macos Library/Application Support/com.vercel.cli/auth.json`, `vercel linux .local/share/com.vercel.cli/auth.json`, `vercel windows APPDATA/com.vercel.cli/Data/auth.json`, `azure any .azure`, `netlify any .netlify/config.json`, `railway any .railway/config.json`, `supabase any .supabase/access-token`). Paths are verified once against each tool's docs during implementation and kept in this one file.
- Produces: `sh inspect-host.sh` → stdout:

```
host.os=<macos|linux|windows|unknown>
host.agent=<claude|codex|cursor>                       (list; dir exists)
host.agent_version=<agent> <first line of --version>   (list; only when binary on PATH)
host.credential=<id>                                   (list)
host.posture=codex.approval_policy=<value>
host.posture=codex.sandbox_mode=<value>
host.posture=claude.defaultMode=<value>
host.posture=claude.bypassPermissions=present
host.posture=cursor.approvalMode=<value>
warning=<high|medium|info> <id> <one-line message>     (list)
```
- Warnings: any credential ⇒ `medium credential-<id> …` (`high` for `gcloud-adc`, `aws`, `firebase-cli`, `kube`, `azure`); Codex `never` + `danger-full-access` ⇒ `high codex-unrestricted …`; Claude `bypassPermissions` ⇒ `high claude-bypass …`.
- Codex keys read only from lines **before the first line starting with `[`**, matching `^[[:space:]]*(approval_policy|sandbox_mode)[[:space:]]*=[[:space:]]*"?([a-z-]+)"?`; Claude/Cursor via `grep -oE '"(defaultMode|approvalMode)"[[:space:]]*:[[:space:]]*"[A-Za-z-]+"'`. Values outside `[A-Za-z-]` are dropped.
- Respects `HOME`, `APPDATA`, `CODEX_HOME`, `DCB_UNAME`, `PATH` (tests stub binaries).

- [ ] **Step 1: Write failing tests:** `host_reports_credentials_by_existence` (fake-home ⇒ `host.credential=aws`, `gcloud-adc`), `host_reads_only_top_level_codex_keys` (key inside `[profiles.x]` ignored), `host_flags_codex_never_full_access_high`, `host_windows_appdata_paths` (`DCB_UNAME=MINGW64…`, `APPDATA` fake ⇒ `gcloud-adc` found there), `host_missing_agents_ok` (empty HOME ⇒ exit 0, no `host.agent`), `no_canary_in_any_output` (canary inside the Codex `[mcp_servers.x.env]` table and in `.aws/credentials`).
- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** PASS; lint clean (the lint's `outside_root` check must not fire: this script only reads).
- [ ] **Step 5:** Commit: `feat(host): report agent posture and credentials by existence only`.

### Task 4: Close the plan

- [ ] `make test` green; CI green; CHANGELOG updated.
- [ ] Security review (T2, T3, T6, T15, T16) in the merge message; maintainer approval; `merge: P04 · detection`.
