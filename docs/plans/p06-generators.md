# P06 · Agent Config Generators Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Turn a valid policy into each agent's native configuration and into protective git hooks, emitting only blocks, confirmations and session-start hooks, never permissions.

**Architecture:** One generator per agent plus one for git hooks. Each sources `lib/capabilities.sh` (P02) and writes files under an output directory that mirrors the project tree. JSON/TOML/Starlark are produced with `printf` and the escape functions; git hooks are static scripts that read data files.

**Tech Stack:** POSIX sh; `jq`/`python3` used only by tests in CI to validate output.

**Spec:** `docs/specs/06-agents.md` (as corrected by P02), `docs/specs/05-generated-artifacts.md` § Git hooks, `docs/specs/07-security.md` (T1, T5, T13, T14)

**Branch:** `feat/p06-generators` from `develop` (after P02 and P03).

## Global Constraints

See `docs/plans/00-roadmap.md`. Additionally:
- Generators **never** write an `allow` entry, an `"allow"` key, `decision="allow"`, or a posture weaker than `workspace-write` / `on-request`.
- Output: LF, 2-space JSON indentation, trailing newline, deterministic order (policy order), no duplicates.
- A feature whose `DCB_CAP_*` is `no` produces no file and one `gap <agent> <capability>` line on stdout.

## Review Focus

1. Policy with zero user `forbid_command` beyond the base: output still valid JSON (no trailing comma) → `gen_claude_minimal_policy_valid_json`.
2. `secret_path` with `*` inside the `Read(...)` rule and inside `.cursorignore`: pattern semantics differ (Claude glob vs gitignore); generator writes both `./<p>` and `./**/<p>` for Claude and the plain pattern for `.cursorignore` → asserted in `gen_claude_has_read_deny_for_each_secret`.
3. Git hooks on a branch name containing `/` (`release/1.0`) in `dcb-protected-branches` → `githooks_block_commit_on_protected` uses such a name.
4. Staged file path with spaces matching `*.pem` → `githooks_block_secret_file` uses `certs/my key.pem`.
5. Hooks running under `sh` on Windows with CRLF checkout must still work because files are LF and `.gitattributes` pins them → `generated_files_are_lf`.

---

### Task 1: `gen-claude.sh`

**Files:**
- Create: `skills/dcb-ai-setup/scripts/gen-claude.sh`, `tests/unit/gen-claude.bats`

**Interfaces:**
- Consumes: `lib/common.sh` (`dcb_json_escape`), `lib/policy.sh`, `lib/capabilities.sh`.
- Produces: `sh gen-claude.sh POLICY OUTDIR` → writes `OUTDIR/.claude/settings.json` with exactly the structure of spec 06 § Claude Code (deny: per command the forms confirmed in P02 — exact and with-args, plus mid-wildcard variants for fixed-base flags if `DCB_CAP_CLAUDE_BASH_DENY_MIDWILDCARD=yes`; `Read(./p)` and `Read(./**/p)` per secret path; ask: the 12 guard entries; hooks: SessionStart if `DCB_CAP_CLAUDE_SESSIONSTART_HOOK=yes`). Prints `wrote .claude/settings.json` and any `gap claude …` lines.

- [ ] **Step 1: Write failing tests:** `gen_claude_has_deny_for_each_command`, `gen_claude_has_read_deny_for_each_secret`, `gen_claude_has_no_allow` (`grep -c '"allow"'` = 0), `gen_claude_output_is_valid_json_with_hostile_values` (policy values at the edge of the charsets, e.g. `forbid_command = a:b=c@d+e,f%g/h`; validated with `jq . ` or `python3 -m json.tool`, `skip` if neither exists locally — CI has both), `gen_claude_minimal_policy_valid_json`, `gen_respects_capabilities` (with `DCB_CAP_CLAUDE_SESSIONSTART_HOOK=no` ⇒ no `hooks` key and a `gap` line).
- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** PASS. **Step 5:** Commit: `feat(gen): generate Claude Code settings from policy`.

### Task 2: `gen-codex.sh`

**Files:**
- Create: `skills/dcb-ai-setup/scripts/gen-codex.sh`, `tests/unit/gen-codex.bats`

**Interfaces:**
- Produces: `sh gen-codex.sh POLICY OUTDIR` → `OUTDIR/.codex/config.toml` (if `DCB_CAP_CODEX_PROJECT_CONFIG_LOADED=yes`), `OUTDIR/.codex/rules/dcb.rules` (if `DCB_CAP_CODEX_PROJECT_RULES=yes`), `OUTDIR/.codex/hooks.json` (if `DCB_CAP_CODEX_PROJECT_HOOKS=yes`); content per spec 06 § Codex. Rule tokens: `forbid_command` split on spaces, each token `dcb_starlark_escape`d.

- [ ] **Step 1: Write failing tests:** `gen_codex_rule_per_command` (count of `prefix_rule(` = count of `forbid_command`), `gen_codex_safe_posture` (`approval_policy = "on-request"`, `sandbox_mode = "workspace-write"`, `network_access = false`; no `danger-full-access`, no `never`), `gen_codex_output_parses` (TOML via `python3 -c 'import tomllib,sys; tomllib.load(open(sys.argv[1],"rb"))'` in CI; rules file: each line matches `^prefix_rule\(pattern=\[("[^"]*", )*"[^"]*"\], decision="forbidden", justification="[^"]*"\)$` or is a comment), `gen_respects_capabilities` (each capability `no` ⇒ its file absent + `gap` line).
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit: `feat(gen): generate Codex config, rules and hooks from policy`.

### Task 3: `gen-cursor.sh`

**Files:**
- Create: `skills/dcb-ai-setup/scripts/gen-cursor.sh`, `tests/unit/gen-cursor.bats`

**Interfaces:**
- Produces: `sh gen-cursor.sh POLICY OUTDIR` → `OUTDIR/.cursor/cli.json` (if `DCB_CAP_CURSOR_CLI_SHELL_DENY=yes`), `OUTDIR/.cursor/hooks.json` (if `DCB_CAP_CURSOR_SESSION_EVENT` non-empty, using that event name), `OUTDIR/.cursorignore` (always; content is only the delimited block: `# >>> dcb-ai-setup`, secret paths, `!` + each read exception, `# <<< dcb-ai-setup`). Always prints `gap cursor ide-command-list` (UI-only setting).

- [ ] **Step 1: Write failing tests:** `gen_cursor_cli_deny` (one `Shell(<cmd>)` per command, valid JSON), `gen_cursor_ignore_has_exceptions` (`!.env.example` after `.env.*`), `gen_respects_capabilities` (event empty ⇒ no `hooks.json`).
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit: `feat(gen): generate Cursor config and ignore block from policy`.

### Task 4: `gen-githooks.sh` and hook templates

**Files:**
- Create: `skills/dcb-ai-setup/scripts/gen-githooks.sh`, `skills/dcb-ai-setup/templates/common/githooks/pre-commit`, `skills/dcb-ai-setup/templates/common/githooks/pre-push`, `tests/unit/gen-githooks.bats`

**Interfaces:**
- Produces: `sh gen-githooks.sh POLICY OUTDIR [--hooks-manager NAME]` → if `git_hooks = no` or NAME is given and not `none`: writes nothing, prints `skip githooks <reason>`. Otherwise copies the two static hooks to `OUTDIR/.githooks/` and writes `dcb-protected-branches`, `dcb-secret-paths`, `dcb-secret-exceptions` (one entry per line).
- Hook behavior exactly as spec 05 § Git hooks. The content regexes live in the `pre-commit` script itself (static), applied to `git diff --cached -U0 --diff-filter=ACM -- . ':(exclude).githooks'` added lines; messages: `dcb pre-commit: blocked: <reason>: <file>`.

- [ ] **Step 1: Write failing tests** (each builds a repo with `core.hooksPath=.githooks` and the generated files): `githooks_have_no_policy_values` (hook scripts are byte-identical to the templates whatever the policy), `githooks_block_commit_on_protected` (protected `release/1.0`), `githooks_block_secret_file` (`certs/my key.pem`), `githooks_allow_env_example`, `githooks_block_private_key_content` (`-----BEGIN RSA PRIVATE KEY-----` in `notes.txt`), `githooks_message_never_prints_secret` (an `AKIA…` value in a staged file: stderr has the file name, not the value), `githooks_block_push_to_protected` (simulate pre-push stdin `refs/heads/x <sha> refs/heads/main <sha>`), `githooks_skipped_when_husky` (`--hooks-manager husky` ⇒ nothing written), `generated_files_are_lf` (all generators' outputs: no `\r`).
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit: `feat(gen): add protective git hooks driven by data files`.

### Task 5: Close the plan

- [ ] `make test` green; CI green (JSON/TOML validation runs on ubuntu); CHANGELOG updated.
- [ ] Security review (T1, T5, T13, T14) in the merge message; maintainer approval; `merge: P06 · generators`.
