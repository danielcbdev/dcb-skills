# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Repository foundation: test harness, security lint, shared shell library, CI matrix (Linux, macOS, Windows).
- Policy layer for `docs/ai/policy.conf`: readers (`dcb_policy_get`, `dcb_policy_list`) and validator (`dcb_policy_validate`) in `lib/policy.sh`, the canonical writer `policy-write.sh`, the fixed-base data files, and an Alpine/busybox CI job.

### Changed

- Spec 04: branch names in `integration_branch` and `protected_branch` are limited to the charset `A-Za-z0-9._/-` (and must also pass `git check-ref-format --branch`, not be `@`, not start with `-`).
