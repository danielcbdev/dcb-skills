# shellcheck shell=sh
# shellcheck disable=SC2034 # every variable here is read by the scripts that source this file
# Agent capabilities confirmed by the P02 probes (tests/compat/, results in tests/compat/results/).
# POSIX sh. Source with: . "$DCB_LIB/capabilities.sh". Sourcing only assigns variables.
#
# Two kinds of key:
#   File gates  "yes": the generator writes the file or entries named in the comment.
#               "no":  it writes nothing for them and reports the gap.
#   Facts       describe agent behavior and are named so that "yes" is the safe reading.
#               "no" only ever adds a gap line to the report; a fact never removes a file.
# DCB_CAP_UNVERIFIED lists keys whose "no" means "not verified", so the report says
# "not verified" instead of "not supported". Never "yes" without a probe.
# Report wording: references/agents.md. Update only together with a new results file,
# references/agents.md and spec 06.

DCB_CAP_VERIFIED_WITH="claude 2.1.325; codex 0.167.0; cursor 3.34.14"
DCB_CAP_UNVERIFIED="CURSOR_CLI_SHELL_DENY CURSOR_IGNORE_GLOB"

# --- File gates

# Claude Code: entries of .claude/settings.json
# deny Bash(<cmd>)
DCB_CAP_CLAUDE_BASH_DENY_EXACT=yes
# deny Bash(<cmd> *), which also blocks the bare command
DCB_CAP_CLAUDE_BASH_DENY_ARGS=yes
# deny Bash(<base> * <flag>*) for the fixed-base flags
DCB_CAP_CLAUDE_BASH_DENY_MIDWILDCARD=yes
# deny Read(./<path>) + Read(./**/<path>)
DCB_CAP_CLAUDE_READ_DENY=yes
# ask Edit(...) / Write(...) for guard files
DCB_CAP_CLAUDE_ASK_EDIT=yes
# hooks.SessionStart
DCB_CAP_CLAUDE_SESSIONSTART_HOOK=yes

# Codex
# .codex/config.toml (loaded once the project is trusted)
DCB_CAP_CODEX_PROJECT_CONFIG_LOADED=yes
# .codex/rules/dcb.rules (same trust condition)
DCB_CAP_CODEX_PROJECT_RULES=yes
# .codex/hooks.json: project hooks run only after the user grants hook trust
DCB_CAP_CODEX_PROJECT_HOOKS=no

# Cursor
# .cursor/cli.json: the CLI agent was not verified (no login in P02)
DCB_CAP_CURSOR_CLI_SHELL_DENY=no
# .cursorignore block
DCB_CAP_CURSOR_IGNORE_BLOCKS_AGENT_READ=yes
# .cursor/hooks.json
DCB_CAP_CURSOR_PROJECT_HOOKS=yes
# event used in .cursor/hooks.json; the hook prints {"additional_context": "<text>"}
DCB_CAP_CURSOR_SESSION_EVENT="sessionStart"

# --- Facts

# Claude Code
# Read(./*.pem) + Read(./**/*.pem) block a nested match
DCB_CAP_CLAUDE_READ_DENY_GLOB=yes
# settings and hook apply only to sessions started in the project root
DCB_CAP_CLAUDE_SETTINGS_FROM_SUBDIR=no

# Codex. Until the project is trusted its config is ignored and the global posture applies:
# a global approval_policy = "never" together with sandbox_mode = "danger-full-access" is a
# high warning, either one alone is medium (spec 06).
# the project config needs trust (running codex exec in the project also records it)
DCB_CAP_CODEX_PROJECT_CONFIG_WITHOUT_TRUST=no
# once trusted, the project config overrides a permissive global config
DCB_CAP_CODEX_PROJECT_OVERRIDES_GLOBAL=yes
# approval_policy = "untrusted" stops Codex from starting; it is never generated
DCB_CAP_CODEX_APPROVAL_VALUES_ALL_ACCEPTED=no
# a pattern element may be a list of alternatives
DCB_CAP_CODEX_RULE_ALTERNATIVES=yes
# rules match by token prefix only
DCB_CAP_CODEX_RULE_MATCHES_LATER_TOKENS=no
# \u00XX escapes decode in rule strings
DCB_CAP_CODEX_RULE_UNICODE_ESCAPE=yes
# workspace-write refuses writes outside the project
DCB_CAP_CODEX_WORKSPACE_WRITE_BLOCKS_HOME=yes

# Cursor
# AGENTS.md is read natively
DCB_CAP_CURSOR_READS_AGENTS_MD=yes
# the IDE agent ignores .cursor/cli.json
DCB_CAP_CURSOR_IDE_SHELL_DENY_FROM_FILE=no
# glob patterns in .cursorignore were not verified
DCB_CAP_CURSOR_IGNORE_GLOB=no
# user skills in ~/.cursor/skills are offered to the agent
DCB_CAP_CURSOR_SKILLS_DIR=yes
