# Changelog

All notable changes to this project are documented in this file.

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/),
and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [Unreleased]

### Added

- Repository foundation: test harness, security lint, shared shell library, CI matrix (Linux, macOS, Windows).
- Policy layer for `docs/ai/policy.conf`: readers (`dcb_policy_get`, `dcb_policy_list`) and validator (`dcb_policy_validate`) in `lib/policy.sh`, the canonical writer `policy-write.sh`, the fixed-base data files, and an Alpine/busybox CI job.
- Detection: `detect.sh` describes a repository as `key=value` facts (repository state, stacks, package manager, verify candidates, deploy and CI markers, agent files, policy file, hook manager, tracked and untracked secret names, suggested mode). It never reads a secret, runs project code or uses the network.
- Host inspection: `inspect-host.sh` reports installed agents, their global security posture (key-anchored reads) and credentials present (existence only), driven by `data/host-credentials.txt`.
- Test fixtures for projects and a fake home, with random canary secrets, and shared test helpers (`make_repo`, `make_fake_home`, `hermetic_path`, `skip_on_windows`, `has`, `need`, `lack`, `lack_re`).

### Changed

- `lib/common.sh`: sourcing sanitizes `PATH` (absolute entries only, falling back to `/usr/bin:/bin`); `dcb_repo_root` prints the shell's physical path, disables fsmonitor, and refuses bare or embedded bare repositories.
- Script prologues use shell builtins only and never consult `CDPATH`; the lint gained a `no_dirname` rule.
- Spec 04: branch names in `integration_branch` and `protected_branch` are limited to the charset `A-Za-z0-9._/-` (and must also pass `git check-ref-format --branch`, not be `@`, not start with `-`).

### Contract notes

- `detect.sh`: `repo.dirty` may be `unknown` (consumers treat it like `yes`); `agent.file` directories end with `/`; a remote host may be `unknown` when userinfo cannot be separated safely.
- `inspect-host.sh`: warnings may have the `info` severity.

### Known limits

- File names that contain a newline are split into fragments in the line-oriented output.
- There is no timeout on `claude|codex|cursor --version`; the Codex `profile` key is not followed.
- Local git configuration files pulled in with `include.path` are out of scope.
