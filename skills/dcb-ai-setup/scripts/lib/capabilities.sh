# shellcheck shell=sh
# shellcheck disable=SC2034 # every variable here is read by the scripts that source this file
# Agent capabilities confirmed by the P02 probes (tests/compat/, results in tests/compat/results/).
# POSIX sh. Source with: . "$DCB_LIB/capabilities.sh". Sourcing only assigns variables.
#
# Value "yes": verified to work at project level on DCB_CAP_VERIFIED_WITH.
# Value "no": verified not to work, or not verifiable; the generator emits no file for it and
# reports the gap (references/agents.md has the exact wording). Never "yes" without a probe.
# Update only together with a new results file, references/agents.md and spec 06.

DCB_CAP_VERIFIED_WITH="claude 2.1.325; codex 0.167.0; cursor 3.34.14"

# Claude Code: .claude/settings.json
DCB_CAP_CLAUDE_BASH_DENY_EXACT=yes
DCB_CAP_CLAUDE_BASH_DENY_ARGS=yes
DCB_CAP_CLAUDE_BASH_DENY_MIDWILDCARD=yes
DCB_CAP_CLAUDE_READ_DENY=yes
DCB_CAP_CLAUDE_ASK_EDIT=yes
DCB_CAP_CLAUDE_SESSIONSTART_HOOK=yes
# Settings apply only to sessions started in the directory that holds .claude/ (the repo root).
DCB_CAP_CLAUDE_PROJECT_SETTINGS_SCOPE=no

# Codex: .codex/config.toml, .codex/rules/*.rules, .codex/hooks.json
# The project config loads only once the project is trusted (trust persisted in the user config).
DCB_CAP_CODEX_PROJECT_CONFIG_LOADED=yes
DCB_CAP_CODEX_PROJECT_OVERRIDES_GLOBAL=yes
DCB_CAP_CODEX_PROJECT_CONFIG_UNTRUSTED=no
# approval_policy = "untrusted" makes codex refuse to start; generators never emit it.
DCB_CAP_CODEX_APPROVAL_VALUES_ALL_ACCEPTED=no
DCB_CAP_CODEX_PROJECT_RULES=yes
DCB_CAP_CODEX_RULE_ALTERNATIVES=yes
DCB_CAP_CODEX_RULE_PREFIX_ONLY=yes
DCB_CAP_CODEX_RULE_UNICODE_ESCAPE=yes
# Project hooks run only after the user grants hook trust in Codex.
DCB_CAP_CODEX_PROJECT_HOOKS=no
DCB_CAP_CODEX_WORKSPACE_WRITE_BLOCKS_HOME=yes

# Cursor: AGENTS.md, .cursorignore, .cursor/hooks.json, .cursor/cli.json
DCB_CAP_CURSOR_READS_AGENTS_MD=yes
# Not verified: the CLI agent could not be logged in during P02.
DCB_CAP_CURSOR_CLI_SHELL_DENY=no
DCB_CAP_CURSOR_IDE_SHELL_DENY_FROM_FILE=no
DCB_CAP_CURSOR_IGNORE_BLOCKS_AGENT_READ=yes
DCB_CAP_CURSOR_PROJECT_HOOKS=yes
# Hook output must be JSON: {"additional_context": "<text>"}.
DCB_CAP_CURSOR_SESSION_EVENT="sessionStart"
DCB_CAP_CURSOR_SKILLS_DIR=yes
