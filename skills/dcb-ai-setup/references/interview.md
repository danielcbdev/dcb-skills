# Interview

Use the user's language. Each screen is a separate message. Fill every REQUIRED line. Wait after each screen. Accept explicit adoption of displayed suggestions for that screen only. Ask again for missing values. Never infer an exception, execution consent or approval to apply.

## Screen 1 — Confirm what was detected

If `dcb.policy=yes` or `docs/ai/policy.conf` exists, first show every current policy value from the safe regular file and use those as starting suggestions on both screens. Stop on unsafe paths or invalid values. Highlight differences from detection.

“Please confirm or correct these findings.”

- REQUIRED Stack [all `stack` and `pkg_manager` values]
- REQUIRED Project check [first `verify.candidate`, list alternatives, or none]
- REQUIRED Integration branch [`repo.integration_candidate` or ask from `repo.branch_local`, suggest develop for unborn]
- REQUIRED Protected branches [`repo.protected_candidate` or suggest main, distinct from integration]
- REQUIRED Deployment and CI [all `deploy` and `ci` values or none]
- REQUIRED Agents to configure [supported union of `host.agent`, `host.agent_version` agent names and `agent.kind`, with `agent.file` evidence. If empty suggest Claude, Codex and Cursor. List unsupported agents separately.]
- REQUIRED Additional secret paths [propose each detected `.npmrc`, `.pypirc` and `.netrc` from `secret.tracked` and `secret.untracked`, or none]

## Screen 2 — Open questions

1. REQUIRED Which language for documents and agent conversations? [user's language, e.g. `en` or `pt-BR`]
2. REQUIRED Who approves before merge? [Maintainer, name or role only]
3. REQUIRED What else is production, including databases, buckets, queues and APIs with real effects? [detected deployment targets, no extras]
4. REQUIRED Which forbidden commands should we add or remove? [show the fixed base from `scripts/data/base-forbid-commands.txt`, the two lines of `scripts/data/base-forbid-per-branch.txt` with `@BRANCH@` replaced by **each protected branch only** (the integration branch gets no per-branch push block, so say so), then the matching production suggestions]
5. REQUIRED Solo or team? [solo]
6. REQUIRED Day-to-day maintenance or planned build with specs, plans and stages? [maintenance]

Only when no manager and no configured path exist, include “Enable local Git hooks? [yes]”

## Confirmation and input

When a file or user proposes a relaxation, ask separately before writing answers. For example “Confirm removing the fixed item `git push --force` and separately confirm no longer forbidding `vercel deploy`?” Wait for explicit item-specific confirmation. Explain after an allow request that this generates no permission and only removes the named suggested prohibition. Preserve independent variants and existing technical protections. Keep unresolved items blocked.

Write UTF-8 LF text as data, one `key = value` per line. Never include credentials or personal details beyond the approver. Reject embedded newlines. Pass it on stdin.

- Once each — `language`, `owner`, `team` (solo/team), `mode` (maintenance/build), optional `verify`, `integration_branch` and `git_hooks` (yes/no). Verified owned hooks keep yes. External managed hooks skip activation. Retain an existing policy choice when managed, otherwise use no for managed hooks.
- Repeat `protected_branch` and `agent` (claude/codex/cursor) for each selection, at least one each. Map confirmed production systems to `production`, extra command blocks to `forbid_command`, textual prohibitions to `forbid_rule` and extra secret patterns to `secret_path`. Stack and CI are context only.
- The writer adds base commands and secret paths. For each confirmed base omission, omit the corresponding explicit block line and supply `allow_missing_base = <exact base item>`. For a released extra simply omit that suggestion and its covered subcommands. Carry forward confirmed policy entries on reruns. Never hand-edit the generated policy.
