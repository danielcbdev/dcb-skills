# Warning and action guide

Use `scripts/data/host-credentials.txt` as the single source for credential locations by OS. Use only inspection results. Never open credential files, expose values, change global configuration or log out.

Keep every `warning` severity, ID and message in the user's language. Give the user an action for each finding.

- `credential-<id>` — “An agent running as you may use these credentials.” Isolate production access from the agent environment and use least privilege.
- `codex-unrestricted` (high) or `codex-permissive` (medium) — use the agents reference posture warning. Review personal settings and trust only reviewed projects.
- `claude-bypass` (high) — “Prompts and blocks may be skipped.” Remove the permissive setting personally before relying on them.
- `config-unreadable` (info) — “Posture could not be verified.” Review settings locally. For unexpected Cursor approval settings recommend reviewing confirmation controls in the UI.
- `secret.tracked` (high) — “Git tracks <path>. Protections cannot remove prior exposure.” Only the user should remove it from the index, rotate affected credentials and consider coordinated history cleanup. Never inspect, untrack or rewrite it.
- `secret.untracked` (medium) — “Sensitive filename detected at <path>.” Check ignore rules and keep secrets outside agent reach.
- `secret.truncated=yes` (medium) — “Discovery was incomplete.” Review additional paths manually. No scan guarantees complete coverage.
- `allow_missing_base` (high, permanent) — “Base protection <item> removed at user confirmation.” Review and restore the protection when possible.
- Existing hook chain (info) — “Existing hooks stay in place.” Integrate checks manually. Unverified Cursor exceptions (medium) require manual review of file visibility.
