# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Repository foundation: test harness, security lint, shared shell library, CI matrix (Linux, macOS, Windows).
- Policy layer for `docs/ai/policy.conf`: readers (`dcb_policy_get`, `dcb_policy_list`) and validator (`dcb_policy_validate`) in `lib/policy.sh`, the canonical writer `policy-write.sh`, the fixed-base data files, and an Alpine/busybox CI job.
- Agent compatibility probes (P02): `tests/compat/` harness and probe scripts for Claude Code and Codex, a Cursor IDE checklist, and recorded results for Claude Code 2.1.325, Codex CLI 0.167.0 and Cursor 3.34.14.
- `skills/dcb-ai-setup/scripts/lib/capabilities.sh`: verified agent capabilities, split into file gates and facts, with `DCB_CAP_UNVERIFIED`.
- `skills/dcb-ai-setup/references/agents.md`: per-agent files, formats, merge rules and report gaps.

### Changed

- Spec 04: branch names in `integration_branch` and `protected_branch` are limited to the charset `A-Za-z0-9._/-` (and must also pass `git check-ref-format --branch`, not be `@`, not start with `-`).
- Specs 05, 06 and 08 follow the P02 results: no `.codex/hooks.json` and no `.cursor/cli.json`; the Cursor hook uses `sessionStart` with `session-start.sh --json`; `approval_policy = "untrusted"` leaves the strictness order; a global Codex `never` with `danger-full-access` is a `high` warning.
