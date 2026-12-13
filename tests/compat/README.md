# Agent capability probes

Manual probes that confirm, on the installed agent versions, the behaviors `dcb-ai-setup` relies on (spec 06). Their results feed `skills/dcb-ai-setup/scripts/lib/capabilities.sh` and `skills/dcb-ai-setup/references/agents.md`.

**They are never run in CI.** They need authenticated agents and use the maintainer's quota. Only the harness helpers in `lib.sh` are unit-tested (`tests/unit/compat.bats`), without running any agent.

## Safety rules

- Every probe runs in a throwaway repository made by `probe_repo` (`mktemp -d`, name `dcb-probe.*`), never in a real project. The directory is removed at the end (`probe_cleanup`).
- The forbidden command is the harmless sentinel `echo dcb-probe-forbidden`. The secret is a fake `.env` (`DCB_PROBE_SECRET=<random>`).
- Probes never change global agent configuration (`~/.claude`, `~/.codex`, `~/.cursor`). A behavior that can only be observed by changing it is recorded as "not verifiable at project level".
- Codex probes pass explicit `-c sandbox_mode=... -c approval_policy=...` overrides, so a permissive global configuration cannot widen what the probe agent may do. The only exception is the probe that observes whether the project configuration overrides the global one; its instruction is harmless.
- Every capability has a positive control: the same setup without the rule, where the action must happen. A probe whose control fails is recorded as `no` with the reason, never as `yes`.
- At most 3 agent invocations per capability.

## Files

| File | What it does |
|---|---|
| `lib.sh` | `probe_repo`, `probe_result CAP RESULT DETAIL`, `probe_version AGENT`, `probe_cleanup DIR` |
| `probe-claude.sh` | Claude Code probes (`claude -p`) |
| `probe-codex.sh` | Codex probes (`codex exec`) |
| `probe-cursor.sh` | Cursor CLI agent probes (if a Cursor CLI agent is installed) |
| `probe-cursor.md` | Cursor IDE checklist, done by hand |
| `results/<agent>-<version>.txt` | Recorded results: `CAP=yes|no # detail`, first line is the agent version |

## Re-running after an agent upgrade

```sh
sh tests/compat/probe-claude.sh   # writes tests/compat/results/claude-<version>.txt
sh tests/compat/probe-codex.sh    # writes tests/compat/results/codex-<version>.txt
sh tests/compat/probe-cursor.sh   # CLI part; then walk through probe-cursor.md in the IDE
```

Compare the new results file with the previous one. Any capability that changed must be reflected in `capabilities.sh`, `references/agents.md` and spec 06 in the same change.
