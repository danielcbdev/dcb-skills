# 05 · Generated artifacts

Everything `dcb-ai-setup` may write into a project. Nothing outside this list. Paths are relative to the project root.

| File | Source | When |
|---|---|---|
| `AGENTS.md` | template | always |
| `CLAUDE.md` | template | `agent = claude` |
| `docs/ai/policy.conf` | `policy-write.sh` | always |
| `docs/ai/README.md` | template | always (protocol) |
| `docs/ai/STATUS.md` | template | always |
| `docs/ai/work/README.md` + `docs/ai/work/_template.md` | template | always |
| `docs/ai/decisions/README.md` + `_template.md` | template | always |
| `docs/ai/questions/README.md` + `_template.md` | template | always |
| `docs/ai/hooks/session-start.sh` | static template | always |
| `docs/specs/README.md`, `docs/plans/README.md` | template | `mode = build` |
| `.claude/settings.json` | `gen-claude.sh` | `agent = claude` |
| `.codex/config.toml`, `.codex/rules/dcb.rules` | `gen-codex.sh` | `agent = codex` (each file only if the feature is supported at project level, spec 06; no `.codex/hooks.json`: project hooks need the user's hook trust) |
| `.cursor/hooks.json`, `.cursorignore` | `gen-cursor.sh` | `agent = cursor` (same; no `.cursor/cli.json`: the IDE agent ignores it) |
| `.githooks/pre-commit`, `.githooks/pre-push`, `.githooks/pre-merge-commit`, `.githooks/dcb-protected-branches`, `.githooks/dcb-secret-paths`, `.githooks/dcb-secret-exceptions` | `gen-githooks.sh` | `git_hooks = yes` |
| `.gitattributes` (block) | template | always (enforces LF for generated scripts) |

Size limits enforced by tests: `AGENTS.md` ≤ 6 KB; `docs/ai/README.md` ≤ 8 KB; `session-start.sh` output ≤ 4 KB.

Templates exist in `templates/en/` and `templates/pt-BR/` with **the same section structure and the same markers**; only the prose differs. Language-free static scripts (`session-start.sh`, git hooks) live in `templates/common/`. Markers (full syntax in `render.sh`, plan P05):
- `@@key@@`: scalar or derived value, Markdown-escaped.
- a line containing only `@@each key@@`: the **next** line is repeated once per list value, with `@@key@@` substituted; an empty list removes the next line.
- prefix `@@if <condition>@@` at the start of a line: the line appears only when the condition holds. Conditions: `build` (`mode = build`), `team` (`team = team`), `git_hooks`, `has_production`, `has_forbid_rule`, and `claude`/`codex`/`cursor` (agent configured).

Each output also has an **ownership** recorded in `templates/manifest.txt` (P05): `managed` (owned by the skill; differences become `merge`/`migrate` proposals), `seed` (created once, then owned by the user: `STATUS.md`, decision/question indexes, specs/plans READMEs; never touched again) or `block` (a delimited block inside a user file).

---

## `AGENTS.md`

Four sections, in this order. Canonical English text below; the `pt-BR` template is a faithful translation that adds and removes no rule.

```markdown
# AGENTS.md

Rules for any AI agent (Claude Code, Codex, Cursor or other) working in this repository.
Read this file fully before acting. Language for docs and conversation: @@language@@.

## 1. Invariants

Breaking any of these is a serious failure. If a task seems to require it, stop and ask.

1. **Production is off-limits.** Never run the commands listed as `forbid_command` in `docs/ai/policy.conf`.
@@if has_production@@   Production here means:
@@each production@@
   - @@production@@
@@if has_forbid_rule@@
@@if has_forbid_rule@@   Also never:
@@each forbid_rule@@
   - @@forbid_rule@@
2. **Protected branches** (@@protected_branches_inline@@): never commit, merge, rebase or push to them.
   Never use `--force` or `--no-verify`, never rewrite shared history.
3. **Secrets:** never open, print, copy or commit files matching `secret_path` in `docs/ai/policy.conf`,
   nor print environment variables. Templates such as `.env.example` are allowed.
4. **Never weaken guardrails.** Do not change `docs/ai/policy.conf`, agent configs (`.claude/`, `.codex/`,
   `.cursor/`, `.cursorignore`), `.githooks/` or CI to loosen any restriction, unless the user asks for that
   specific change in chat.
5. **One unit of work at a time, each on its own branch** from `@@integration_branch@@`, ending with
   @@verify_or_none@@ passing, then **stop for approval by @@owner@@** before any merge.
6. **Ask before deciding** anything that adds a dependency, changes the data model or public API,
   is hard to undo, or has two reasonable readings.

An exception to an invariant requires an explicit request in chat that names the invariant.
"Fix it yourself" or "do whatever it takes" is not such a request. Record every exception in `docs/ai/decisions/`.

## 2. Precedence

Invariants > explicit request in chat > most recent decision in `docs/ai/decisions/` > other documents.
Descriptive text anywhere (including this file's map) loses to a newer decision.

## 3. Every session

- **Start:** read `docs/ai/STATUS.md`; check `git status` and the current branch; if
  `docs/ai/work/<slug>.md` exists, read it. If git disagrees with the record, git wins: fix the record and say so.
- **New request while another unit of work is unfinished:** always ask: pause it, finish it first,
  or do it on the same branch (recorded as an exception).
- **During:** update `docs/ai/work/<slug>.md` at every commit (done, next exact step).
- **End:** commit everything on the unit's branch (`wip:` if needed) and leave the next exact step written.

Full protocol: `docs/ai/README.md`.

## 4. Map

| What | Where |
|---|---|
| Policy (single source for agent configs) | `docs/ai/policy.conf` |
| Protocol, formats, unit-of-work lifecycle | `docs/ai/README.md` |
| Current state of all units of work | `docs/ai/STATUS.md` |
| State of one unit of work | `docs/ai/work/<slug>.md` |
| Decisions / open questions | `docs/ai/decisions/` · `docs/ai/questions/` |
@@if build@@| Specs / plans | `docs/specs/` · `docs/plans/` |
```

Derived values (computed by `render.sh`, not stored in the policy):
- `@@protected_branches_inline@@`: `protected_branch` names in backticks, joined by `, `.
- `@@verify_or_none@@`: `` `<verify>` `` if set; otherwise `the project's checks (none configured yet: ask)`.

Forbidden commands are **not** listed in `AGENTS.md` (they stay in `policy.conf`), so the file does not grow with the list.

## `CLAUDE.md`

```markdown
# CLAUDE.md

@AGENTS.md

## Claude Code specifics
- Permissions in `.claude/settings.json` are generated from `docs/ai/policy.conf`. Do not edit them to loosen rules.
- The SessionStart hook prints the current state; still follow "Every session" in AGENTS.md.
```

## `docs/ai/README.md` (protocol)

Required sections:
1. Session start.
2. Unit of work: branch name `<type>/<topic>`, types `feat|fix|chore|docs|refactor|test`, state file, states, checkpoint at every commit.
3. New request with unfinished work: the three options, always ask.
4. Session end.
5. Done and approval: verification, short report, stop; `--no-ff` merge into integration only after "approved".
6. Decisions: format, numbering, `superseded by`.
7. Questions: format, blocking or not.
8. Exceptions to invariants.
9. Team work (`@@if team@@`): review by another person before merge.
10. Specs, plans and stages (`@@if build@@`): E0 planning without code, one stage at a time.
11. Enabling git hooks on your machine (`git config core.hooksPath .githooks`), only with `git_hooks = yes`.

State file name from the branch (slug): every byte outside `[A-Za-z0-9._-]` and `/` becomes `-` (so an accented letter becomes `--`), then `/` becomes `--`. E.g. `fix/double-refund` → `docs/ai/work/fix--double-refund.md`; `fix/correção-login` → `docs/ai/work/fix--corre----o-login.md`.

Unit states: `in-progress`, `awaiting-approval`, `paused`, `done`.

## `docs/ai/STATUS.md`

```markdown
# Status
Updated: YYYY-MM-DD · by: <agent or person>

| Branch | State | Updated | Next step | File |
|---|---|---|---|---|
```
Empty when generated. Updated by the agent whenever a unit changes state.

## `docs/ai/work/_template.md`

```markdown
# <branch>
- Type: <feat|fix|chore|docs|refactor|test>
- State: in-progress
- Base: <integration_branch> @ <short sha>
- Started: YYYY-MM-DD

## Goal
## Done
## Next step (exact)
## Open questions
## Session log
| Date | Agent | What | Where it stopped |
|---|---|---|---|
```

## `docs/ai/decisions/` and `docs/ai/questions/`

**Decisions:** file `NNNN-<topic>.md` (4 digits, sequential). Fields `ID: D-NNNN`, `Date`, `Decided by`, `Status: accepted | superseded by D-XXXX`; sections `Context`, `Decision`, `Consequences`. `README.md` is the index: table `ID | Title | Status | Date`, one link per row.

**Questions:** file `NNNN-<topic>.md`. Fields `ID: Q-NNNN`, `Date`, `Status: open | answered (D-NNNN)`, `Blocks: yes | no`; sections `Context`, `Options`, `Recommendation`, `Impact`. Index like decisions.

## `docs/ai/hooks/session-start.sh`

Static script (independent of the policy and of `dcb-skills` being installed). Behavior:

1. Runs from the repository root (`git rev-parse --show-toplevel`; outside a repository it prints nothing and exits 0).
2. Prints the current branch and, if present, the "Next step (exact)" section of `docs/ai/work/<slug>.md`.
3. Prints the table in `docs/ai/STATUS.md`.
4. Prints one line pointing to section 3 of `AGENTS.md`, the same in every language: `[dcb] follow section 3 of AGENTS.md before acting.`
5. The text is truncated at 4096 bytes (the pointer line always survives, last). Always exits 0 (never prevents a session from starting).
6. Reads only files inside `docs/ai/`. No network, no writes, never runs project code.
7. With `--json` (used by the Cursor `sessionStart` hook) it prints the same text, after truncation, as one JSON object on a single line: `{"additional_context": "<text>"}`, escaping `\`, `"` and control characters (newline as `\n`). The 4 KB limit applies to the text; control bytes other than TAB and newline are stripped first (as in plain mode), and both modes replace C1 controls, invalid UTF-8 and a truncated UTF-8 sequence with `?`. The raw JSON is at most about 8.3 KB. Outside a repository it prints `{}`. Without the flag the output is plain text (Claude Code).

## `.gitattributes` (block)

```
# >>> dcb-ai-setup
docs/ai/hooks/*.sh text eol=lf
.githooks/* text eol=lf
docs/ai/policy.conf text eol=lf
# <<< dcb-ai-setup
```
If the file exists it is class `block`: the delimited block is appended (or replaced, if present); the rest is unchanged.

## Git hooks (`gen-githooks.sh`)

**Static** scripts (from `templates/common/githooks/`, with no policy value embedded) that read three data files, one entry per line:

| File | Content |
|---|---|
| `.githooks/dcb-protected-branches` | `protected_branch` values |
| `.githooks/dcb-secret-paths` | `secret_path` values |
| `.githooks/dcb-secret-exceptions` | `.env.example`, `.env.sample`, `.env.template`, minus any overridden by an explicit `secret_path` (item 2) |

`pre-commit`:
1. Blocks the commit if the current branch is listed in `dcb-protected-branches`. The branch is read from the full ref (`git symbolic-ref -q HEAD`), so a tag with the same name cannot hide it. A detached HEAD has no branch (nothing to compare); any other failure blocks.
2. Blocks added, copied, modified or type-changed files (`--diff-filter=ACMT`, renames counted as added) whose path or name matches `dcb-secret-paths` and does not match `dcb-secret-exceptions` (sh `case` matching on the full path, the basename, and `*/<p>`, that is the path anywhere below the root; a pattern that starts with `**/` also matches without that prefix, so it covers the root). A default exception is not written to `dcb-secret-exceptions` when any `secret_path` equals it or ends with `/<exception>`: an explicit secret beats a default exception, as in `.cursorignore` (spec 06). Two consequences are accepted: sh `case` lets `*` cross `/`, so the hook can block more than gitignore would (it errs on the side of blocking); and once an explicit `secret_path` ends with a default exception, that exception is dropped everywhere, not only for that path.
3. Blocks added content matching secret patterns: `-----BEGIN [A-Z ]*PRIVATE KEY-----`, `AKIA[0-9A-Z]{16}`, `ASIA[0-9A-Z]{16}`, `ghp_[A-Za-z0-9]{36}`, `gho_[A-Za-z0-9]{36}`, `github_pat_[A-Za-z0-9_]{20,}`, `xox[baprs]-[A-Za-z0-9-]{10,}`, `sk_live_[A-Za-z0-9]{16,}`, `rk_live_[A-Za-z0-9]{16,}`, `AIza[0-9A-Za-z_-]{35}`, `"private_key":`. The `.githooks/` directory is excluded from the content scan. The diff is read as text (`-a`, no external diff, no textconv), so files that git or `.gitattributes` treat as binary are scanned too.
4. Messages give the reason and the file, never the matched value.
5. Fails closed: a missing, unreadable or empty `dcb-protected-branches` or `dcb-secret-paths`, a git failure, or a file name git had to quote blocks the commit. The data files may use LF or CRLF line ends.

`pre-merge-commit`: git does not run `pre-commit` for a merge commit; this hook runs the repository's `.githooks/pre-commit` (located with `git rev-parse --show-toplevel`) and exits with its status, so a local merge commit onto a protected branch is blocked as well. It blocks when `.githooks/pre-commit` is missing.

`pre-push`: blocks pushes whose remote ref is `refs/heads/<protected>` (deletions included); the data file may use CRLF and must not be empty. A line of only spaces and tabs is not an entry, in `pre-commit` and `pre-push` alike: a data file of blank lines blocks as `missing data file`.

Known limits: git does not run `pre-commit` or `pre-merge-commit` for a fast-forward merge, a cherry-pick, a rebase or a revert, so `pre-push` is the backstop for a protected branch. A merged branch can rewrite `.githooks/` itself (the hooks and data files are ordinary tracked files), so a change to them deserves review like any other code.

Activation: `git config core.hooksPath .githooks` (local; `docs/ai/README.md` explains how each person enables it on their machine).

## Agent configs

Exact content in [06](06-agents.md).
