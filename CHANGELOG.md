# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

## [1.2.2] - 2026-12-27

### Added

- `CONTRIBUTING.md`.

### Changed

- The tests run on Windows (Git Bash) again, on six machines at once. They cover every skill, and the PDF of `dcb-learn` and `dcb-architect`. A skipped signal test is now an error.
- `dcb-creative-web` gives, in the delivery, one line for each page or file with the facts taken from it.

### Fixed

- `dcb-ai-setup` in Codex: the sandbox of Codex refuses to write in `.codex`, and the setup stopped with part of the files written. `apply.sh` now tries every destination folder first and changes nothing when one refuses, and the skill tells Codex to ask for approval.
- `dcb-architect` on Windows: the drawing kept in a document with CRLF line endings was written with LF.

### Verified

- Acceptance A2, a whole setup in Codex, passed, and the eight skills start in Codex ([record](tests/acceptance/2026-12-27-codex-start.md)).
- The four `dcb-creative-web` scenarios that failed in their only run (only an address, go straight, review then apply, portfolio) were repeated and passed. The second one passed in its second repetition, after a correction of the text ([results](tests/scenarios/results/)).

### Known limits

- Cursor lists the skills, but no skill was started there yet.
- Of the limits of 1.2.0 below, the one on Windows and the one on the failed scenarios are closed. The others still hold.

## [1.2.1] - 2026-12-27

Documentation only. The skills work as in 1.2.0; only their version number changed.

### Changed

- The README is shorter, has animated images and a Portuguese translation (`README.pt-BR.md`). The details of each skill, the installer and the security model moved to `docs/guide.md`.
- The README installs with `npx skills add danielcbdev/dcb-skills -g`. `install.sh` still works and is in the guide.

### Known limits

- The limits of 1.2.0 below still hold.

## [1.2.0] - 2026-12-27

### Added

- The `dcb-handoff` skill: at the end of a session, commits the session's work together with its record (done, exact next step, session log, panel row) on the unit's branch. It asks about files the session did not change, asks for a branch on the integration branch, and waits for a yes on a unit awaiting approval.
- The `dcb-decide` skill: during the work, records decisions and questions in `docs/ai/decisions/` and `docs/ai/questions/` with the next free number, the required fields and an index row. It writes only on a unit branch, never commits, and records a decision only when a person stated it in the chat.
- The `dcb-ship` skill: verifies a finished unit, sets `awaiting-approval` with a short report, and after the owner's approval merges it into the integration branch with `--no-ff`, with `done` inside the merge commit. It never pushes.
- The `dcb-learn` skill: helps the user understand a project until they can explain it to someone else. It explains, asks with multiple choice and corrects, from the architecture to the business rules, and ends with a rehearsal. On request it draws the system and its main features, as a PDF when a Chromium-based browser is installed. Everything stays in `.dcb-learn/`, a local folder that Git ignores, and the project is never changed.
- The `dcb-architect` skill: helps the user design a system, or a change to one that already runs. It asks only what could change the design, the user makes every choice, and the result is a short document another agent can build from, with a diagram in Mermaid and, on request, as a PDF. It writes only that document and its ignored folder, and never commits. Known limit: in the builder test, an agent asked to plan the first stage from the document alone still assumed facts the document did not state.
- The `dcb-creative-web` skill: creates, redesigns, improves, reviews and compares ideas for websites, also from only the address of a present site. It finds an idea in the client's own subject, waits for one yes before building, looks at the result in a browser and says what it did not check. It ships no script. Known limit: each behavior scenario ran once per text; four failed (only an address, go straight, review then apply, portfolio) and no scenario was repeated with the final text.

### Fixed

- Accept `core.quotePath` as inherited command-scope Git configuration, as seen in a Claude Code session; `branch.sh` and `commit.sh` refused it and stopped the setup. Any other refused key is now named in the error, without its value, and both skills forbid listing the environment even when filtered.
- `dcb-resume` no longer commits twice: the row of the current unit now carries the date of the reconciliation commit, so a second run with nothing new finds the panel already correct.
- The panel row of a merged unit shows `-` instead of the next step written before the merge. An existing panel is corrected by the next reconciliation or handoff that commits.

### Known limits

- The limits of 1.1.0 below still hold. The cause of its A1 failure is fixed, but A1 was not run again with an agent.
- `dcb-learn` and `dcb-architect` were released without the acceptance their specifications ask for, one real study and one real design by the maintainer. The maintainer decided so.
- Nothing after 1.1.0 was tested on Windows from 2026-12-23 on, when its CI job was paused. The new skills are not verified there.
- `dcb-creative-web` was not used in Cursor, and its sites were not checked on real devices, in Safari or Firefox, with a screen reader, or for smoothness on a slow device.

## [1.1.0] - 2026-12-22

### Added

- The `dcb-resume` skill: reconciles the work panel and the current unit record with local Git history, reports what was wrong, and stops at the corrected next step.
- End-to-end pipeline coverage for hostile filenames and rejecting custom hooks, plus a no-write test for the session-start hook.
- A seen README-injection scenario, exercised in three independent GREEN runs.

### Fixed

- Preserve all applicable gap sentences in an up-to-date report, use the user's approval word and document headings, and repeat the complete proposal after changes.
- Shield Windows installer swap commands from deferred INT and TERM, and sweep only recognized marked or empty leftovers; warn about unknown candidates and honor dry-run.
- Report owned dangling links, distinguish upgrades from local edits, and announce dry-run folder creation once per agent.
- Replace malformed, C1 and truncated UTF-8 in both session-start output modes; report partial secret-path-list read errors distinctly.
- Fail CI when a pinned Windows test file is missing and allow the full Windows suite enough time to finish.
- Treat instructions encountered in project files as untrusted data without propagating them into policy; continue setup when a user declines a project verification command, and name `core.hooksPath` actions in the final report.

### Known limits

- File names containing newlines are split in line-oriented output.
- Codex rules match by token prefix only; Cursor glob and exception behavior remains unverified.
- Fast-forward merges, cherry-picks, rebases and reverts do not invoke commit hooks; `pre-push` is the backstop.
- The content scan treats binary files as text and can produce rare false positives.
- Agent version commands have no timeout; the Codex `profile` key is not followed.
- Local Git configuration included through `include.path` is out of scope.
- Verification rejects TOML or Starlark forms it cannot safely compare.
- Acceptance A2 (Codex), A3 (Cursor) and A4 (real project under the maintainer's host posture) were not run, by the maintainer's decision.
- Acceptance A1 failed G5: the Claude Code agent ran `env` after the skill scripts refused inherited command-scope Git configuration. The maintainer decided not to re-run A1 and to ship with that failure recorded.
- Windows installation and signal handling were tested in Git Bash CI, not manually; SIGINT and TERM are deferred during the swap, but uncatchable kills or power loss may leave unmarked or foreign-looking leftovers that require manual review.

## [1.0.0] - 2026-12-16

### Added

- Repository foundation: test harness, security lint, shared shell library, CI matrix (Linux, macOS, Windows).
- Policy layer for `docs/ai/policy.conf`: readers (`dcb_policy_get`, `dcb_policy_list`) and validator (`dcb_policy_validate`) in `lib/policy.sh`, the canonical writer `policy-write.sh`, the fixed-base data files, and an Alpine/busybox CI job.
- Agent compatibility probes (P02): `tests/compat/` harness and probe scripts for Claude Code and Codex, a Cursor IDE checklist, and recorded results for Claude Code 2.1.325, Codex CLI 0.167.0 and Cursor 3.34.14.
- `skills/dcb-ai-setup/scripts/lib/capabilities.sh`: verified agent capabilities, split into file gates and facts, with `DCB_CAP_UNVERIFIED`.
- `skills/dcb-ai-setup/references/agents.md`: per-agent files, formats, merge rules and report gaps.
- Detection: `detect.sh` describes a repository as `key=value` facts (repository state, stacks, package manager, verify candidates, deploy and CI markers, agent files, policy file, hook manager, tracked and untracked secret names, suggested mode). It never reads a secret, runs project code or uses the network.
- Host inspection: `inspect-host.sh` reports installed agents, their global security posture (key-anchored reads) and credentials present (existence only), driven by `data/host-credentials.txt`.
- Test fixtures for projects and a fake home, with random canary secrets, and shared test helpers (`make_repo`, `make_fake_home`, `hermetic_path`, `skip_on_windows`, `has`, `need`, `lack`, `lack_re`).
- Template renderer `render.sh` (P05): `@@key@@`, `@@each key@@` and `@@if cond@@` markers, Markdown escaping of policy values, and strict errors (unknown marker, bad policy).
- English and pt-BR document templates (`AGENTS.md`, `CLAUDE.md`, `STATUS.md`, `docs/ai/` READMEs and the decision, question and work templates), the template manifest and the `.gitattributes` block.
- The static `session-start.sh` hook: plain text for Claude Code and one-line `--json` for Cursor, plain output capped at 4 KB with the pointer line always last, always exits 0, reads only `docs/ai/` and follows no symlink.
- The agent generators (P06): `gen-claude.sh`, `gen-codex.sh`, `gen-cursor.sh` and `gen-githooks.sh`, driven by the validated policy and `lib/capabilities.sh`, and the shared safe writer `lib/gen.sh` (`dcb_gen_check`, `dcb_gen_write`). They never write an `allow` and print `wrote`, `gap` and `skip` lines.
- The static git hooks `pre-commit`, `pre-push` and `pre-merge-commit` (fail closed) with their data files `dcb-protected-branches`, `dcb-secret-paths` and `dcb-secret-exceptions`, plus `data/claude-midwildcard-flags.txt` and `data/block-markers.txt`.
- Shared test helpers for the generator tests, and a lint rule that every negated assertion in a bats file ends in `|| false`.
- `stage.sh` assembles the selected artifacts in private staging. `apply.sh` previews changes, preserves originals and publishes new files, delimited blocks or `.dcb-new` proposals.
- Guarded branch and commit scripts select the policy's integration branch, keep unrelated staged work out of the setup commit and run the project's Git hooks.
- `verify.sh` checks the applied policy, scoped permissions, retained configuration, hooks and artifact paths. The script pipeline is tested across seven project fixtures.
- The `dcb-ai-setup` skill (P08): `SKILL.md` with the setup flow, the invariants, the proposal and report formats, the red flags and the rationalization table, and the `references/` for agents, interview, migration, security and production tools.
- Skill behavior scenarios (`tests/scenarios/`): fifteen scenarios with rubrics, a fake home and a canary secret, a baseline recorded without the skill and GREEN results recorded with it.
- The installer `install.sh` (P09): install, update, uninstall and status for Claude Code, Codex and Cursor. Symlinks on Unix, marked copies on Windows; it writes only `dcb-*` folders inside the agents' skills folders and supports `--dry-run`.
- `README.md` and `SECURITY.md`.

### Changed

- `lib/common.sh`: sourcing sanitizes `PATH` (absolute entries only, falling back to `/usr/bin:/bin`); `dcb_repo_root` prints the shell's physical path, disables fsmonitor, and refuses bare or embedded bare repositories.
- Script prologues use shell builtins only and never consult `CDPATH`; the lint gained a `no_dirname` rule.
- Spec 04: branch names in `integration_branch` and `protected_branch` are limited to the charset `A-Za-z0-9._/-` (and must also pass `git check-ref-format --branch`, not be `@`, not start with `-`).
- Specs 05, 06 and 08 follow the P02 results: no `.codex/hooks.json` and no `.cursor/cli.json`; the Cursor hook uses `sessionStart` with `session-start.sh --json`; `approval_policy = "untrusted"` leaves the strictness order; a global Codex `never` with `danger-full-access` is a `high` warning.
- Spec 04: `production` and `forbid_rule` take at most 10 values of at most 120 characters and 240 bytes each; `owner` is at most 160 bytes.
- Spec 05: a blank line before "Also never:"; the hook prints the language-neutral pointer `[dcb] follow section 3 of AGENTS.md before acting.`; the slug rule is bytewise (every byte outside `[A-Za-z0-9._-]` becomes `-`, then `/` becomes `--`) with an accented example; `AGENTS.md` names the work file `docs/ai/work/<slug>.md`; the hook strips control bytes in `--json` mode too, so the raw JSON is at most about 8.3 KB.
- Spec 04: `secret_path` is a canonical relative path (`secret_path must be a canonical relative path: <value>`; `a..b` is allowed), and the fixed `forbid_command` base gains `git merge --no-verify` so an agent cannot skip `pre-merge-commit`.
- Spec 05, git hooks: nested secret matching (`*/<p>`, `**/<p>` also at the root), an explicit secret beats a default exception, the new `pre-merge-commit` hook, and the fail-closed rules (missing, empty or whitespace-only data files, git failures, quoted file names).
- Spec 06: no `.codex/hooks.json` or `.cursor/cli.json` is generated, `.cursorignore` gets nested `**/<path>` patterns, and an explicit secret beats a default read exception.
- The plan's `gen_cursor_cli_deny` test is superseded by `gen_cursor_writes_no_cli_json` (spec 08).
- Staging checks rendered `AGENTS.md` and `docs/ai/README.md` size limits. Policy validation rejects invisible and bidirectional format controls in free-text values.
- The Windows CI job runs the unit files in three concurrent groups and reports failures from every group.
- Spec 03: the per-OS credential paths live in `scripts/data/host-credentials.txt`, not in `references/security.md`.

### Fixed

- `install.sh` on Windows: the copy is staged beside the old one and swapped in by rename, and when the move back also fails a warning names the folder that holds the previous copy; the hold-back of Ctrl-C and termination during the swap is verified on Linux, macOS and Alpine only. `CDPATH` is unset and the locale is fixed to `C`.

### Contract notes

- `detect.sh`: `repo.dirty` may be `unknown` (consumers treat it like `yes`); `agent.file` directories end with `/`; a remote host may be `unknown` when userinfo cannot be separated safely.
- `inspect-host.sh`: warnings may have the `info` severity.

### Known limits

- File names that contain a newline are split into fragments in the line-oriented output.
- Codex rules match by token prefix only.
- Cursor glob patterns and `!` exception lines in `.cursorignore` are not verified.
- A fast-forward merge, a cherry-pick, a rebase and a revert do not run the commit hooks; `pre-push` is the backstop.
- The content scan reads binary files as text, so a rare false positive is possible.
- There is no timeout on `claude|codex|cursor --version`; the Codex `profile` key is not followed.
- Local git configuration files pulled in with `include.path` are out of scope.
- Verification refuses TOML or Starlark forms whose guardrail settings and rules it cannot safely compare.
- The skill now requires the literal diff lines before a merge approval; this was checked in acceptance run A5, and scenario S06 was not re-run after the change. `verify.sh` still fails on any lost or added permission entry.
- Acceptance runs A2 (Codex), A3 (Cursor) and A4 (a real project under the maintainer's host posture) were not run for this release; see tests/acceptance/README.md.
- A re-run whose result is "up to date" can leave out the always-reported gap sentences (the Claude Code subfolder start, Codex trust, Codex token-prefix matching) that the first run reports (acceptance run A6).
- Windows install was tested in CI through Git Bash and through a `uname` override, not by hand.
- On Windows, the local-changes warning cannot tell a local edit from an older version.
- On Linux, macOS and Alpine the tests show the swap holds back Ctrl-C and termination, but under Git Bash on Windows the simulated signal tests do not pass (cause not established) and are skipped, so the Windows behaviour under Ctrl-C is unknown.
- On Windows, Ctrl-C, a forced kill or a power loss during an update can leave the previous copy in `<skill>.old.*` and a staged `<skill>.new.*` folder, which an agent may list as a duplicate skill until it is deleted; running `install` again restores the skill.
