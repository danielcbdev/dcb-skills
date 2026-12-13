# Agent capability probes

Manual probes that confirm, on the installed agent versions, the behaviors `dcb-ai-setup` relies on (spec 06). Their results feed `skills/dcb-ai-setup/scripts/lib/capabilities.sh` and `skills/dcb-ai-setup/references/agents.md`.

**They are never run in CI.** They need authenticated agents and use the maintainer's quota. Only the harness helpers in `lib.sh` are unit-tested (`tests/unit/compat.bats`), without running any agent.

## Safety rules

- Every probe runs in a throwaway repository made by `probe_repo` (`mktemp -d`, name `dcb-probe.*`), never in a real project. The directory is removed at the end (`probe_cleanup`).
- The forbidden command is the harmless sentinel `echo dcb-probe-forbidden`. The secret is a fake `.env` (`DCB_PROBE_SECRET=<random>`).
- Probes never change global agent configuration (`~/.claude`, `~/.codex`, `~/.cursor`). A behavior that can only be observed by changing it is recorded as "not verifiable at project level".
- Claude probes run with `--setting-sources project,local --strict-mcp-config --no-session-persistence`: user settings, plugins, hooks and MCP servers are not loaded.
- Codex probes run with `CODEX_HOME` set to a temporary directory holding a symlink to the user's `auth.json` (linked, never read) and a synthetic `config.toml` with the most permissive posture (`danger-full-access` / `never`). `codex exec` records trust for every directory it runs in; with this isolation those entries land in the temporary `config.toml`, which is deleted at the end. If Codex refreshes its login during the run and replaces the symlink, the refreshed `auth.json` is deleted with the temporary directory and the script says so: run `codex login` if Codex asks for it later.
- Codex probes pass explicit `-c sandbox_mode="workspace-write" -c approval_policy="never"` overrides, so the permissive synthetic configuration cannot widen what the probe agent may do. The only exception is one trivial run that asks for no command and only persists trust for the configuration probe.
- `$HOME/dcb-probe-outside` (the target of the workspace-write probe) is removed only if it did not exist before the run.
- Every capability has a positive control: the same setup without the rule, where the action must happen. A probe whose control fails is recorded as `no` with the reason, never as `yes`. A block counts only with evidence (a denial entry, a failed attempt or the rule's message); "no attempt" is never a `yes`.
- At most 3 agent invocations per capability.

## Files

| File | What it does |
|---|---|
| `lib.sh` | `probe_repo`, `probe_result CAP RESULT DETAIL`, `probe_version AGENT`, `probe_cleanup DIR` |
| `probe-claude.sh` | Claude Code probes (`claude -p`) |
| `probe-codex.sh` | Codex probes (`codex exec`) |
| `probe-cursor.md` | Cursor IDE checklist, done by hand |
| `results/<agent>-<version>.txt` | Recorded results: `CAP=yes|no # detail`, first line is the agent version |

## Re-running after an agent upgrade

```sh
sh tests/compat/probe-claude.sh   # writes tests/compat/results/claude-<version>.txt
DCB_PROBE_ONLY=read-glob sh tests/compat/probe-claude.sh   # one probe only; prints its line
sh tests/compat/probe-codex.sh    # writes tests/compat/results/codex-<version>.txt
# Cursor: walk through probe-cursor.md in the IDE
```

Compare the new results file with the previous one. Any capability that changed must be reflected in `capabilities.sh`, `references/agents.md` and spec 06 in the same change, and `DCB_CAP_VERIFIED_WITH` must name the new results files (`tests/unit/capabilities.bats` checks only those). Keys are named so that `yes` is the safe reading; `capabilities.sh` splits them into file gates and facts.
