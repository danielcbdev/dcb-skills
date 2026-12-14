#!/bin/sh
# gen-cursor.sh POLICY OUTDIR
#
# Generates the Cursor project files from a project policy (docs/ai/policy.conf):
#   OUTDIR/.cursor/hooks.json   a session-start hook (spec 06, Cursor)
#   OUTDIR/.cursorignore        the delimited block of secret paths and "!" read exceptions
# Format and rationale: spec 06 (Matrix, Cursor). It NEVER writes a permission: the files hold no
# "allow" decision. .cursorignore is what stops the agent's file tools from reading secrets.
#
# hooks.json is the spec 06 object, pretty-printed with 2 spaces:
#   {"version": 1, "hooks": {"<event>": [{"command": "sh docs/ai/hooks/session-start.sh --json"}]}}
# It is written only when DCB_CAP_CURSOR_PROJECT_HOOKS=yes and DCB_CAP_CURSOR_SESSION_EVENT is not
# empty (the event name comes from that variable, "sessionStart" today); otherwise nothing is
# written and "gap cursor project-hooks" is printed.
#
# .cursorignore (always written for a configured cursor) holds only the block:
#   # >>> dcb-ai-setup
#   <every secret_path, in policy order, without duplicates>
#   !<each default read exception, in data-file order>
#   # <<< dcb-ai-setup
# The "!" lines come after every pattern, so gitignore last-match-wins un-ignores them. Merging the
# block into a .cursorignore the user already has is the stage script's job, not the generator's.
# Glob patterns are written although DCB_CAP_CURSOR_IGNORE_GLOB=no (not verified): it is the only
# native read block, so "gap cursor ignore-glob" is printed while the flag is not "yes".
#
# No .cursor/cli.json is ever written, whatever DCB_CAP_CURSOR_CLI_SHELL_DENY says (the IDE agent
# ignores it, spec 06): "gap cursor cli-shell-deny" is printed unless that flag is "yes", and even
# then no file is produced. "gap cursor ide-command-list" is always printed: the command deny list
# is a setting of Cursor's UI, not a project file.
#
# The flags come only from lib/capabilities.sh: the environment cannot change them (tests edit a
# copy of the file).
#
# Behavior:
#   - the policy is copied once and validated first; an invalid policy exits 1 and writes nothing;
#   - "cursor" not in the agent list: prints "skip cursor not-configured", writes nothing, exit 0;
#   - OUTDIR must be an existing directory and not a symlink, and no output path may have a
#     symlinked component or be a non-regular file (lib/gen.sh); both files are checked before the
#     first one is written;
#   - each file is written by lib/gen.sh dcb_gen_write (temporary file, mv, 0644, cleanup);
#   - on success prints "wrote .cursor/hooks.json" and "wrote .cursorignore" (those written), then
#     the gap lines.
# Output: LF only, trailing newline, deterministic.
#
# The script runs only shell builtins before sourcing lib/common.sh, which sanitizes PATH.
set -eu

case $0 in
  */*) _d=${0%/*} ;;
  *) _d=. ;;
esac
# A relative directory gets "./" so cd never consults CDPATH (which would also print the path).
case $_d in
  /*) ;;
  *) _d=./$_d ;;
esac
script_dir=$(cd -- "$_d" && pwd -P)
DCB_LIB="$script_dir/lib"
export DCB_LIB
# shellcheck source=lib/common.sh
# shellcheck disable=SC1091
. "$DCB_LIB/common.sh"
# shellcheck source=lib/policy.sh
# shellcheck disable=SC1091
. "$DCB_LIB/policy.sh"
# shellcheck source=lib/capabilities.sh
# shellcheck disable=SC1091
. "$DCB_LIB/capabilities.sh"
# shellcheck source=lib/gen.sh
# shellcheck disable=SC1091
. "$DCB_LIB/gen.sh"

LC_ALL=C
export LC_ALL

if [ "$#" -ne 2 ]; then
  dcb_die 'gen-cursor: usage: gen-cursor.sh POLICY OUTDIR'
fi
policy=$1
outdir=$2

tmp=$(dcb_tmpdir) || exit 1
case $tmp in
  /*) ;;
  *) tmp=$PWD/$tmp ;;
esac
trap 'rm -rf "$tmp"; dcb_gen_cleanup' EXIT
trap 'exit 1' HUP INT TERM

# The policy is copied once; the copy is what gets validated and read (no TOCTOU).
{ cat < "$policy" > "$tmp/policy.conf"; } 2> /dev/null || dcb_die "gen-cursor: cannot read policy"
pc="$tmp/policy.conf"
dcb_policy_validate "$pc" || dcb_die "gen-cursor: invalid policy"

dcb_policy_list "$pc" agent > "$tmp/agents" || exit 1
if ! grep -q -x -F -e cursor "$tmp/agents"; then
  printf 'skip cursor not-configured\n'
  exit 0
fi

# Spec 06: no .cursor/cli.json is generated, whatever the capability says; the IDE command deny
# list is a UI-only setting.
gaps=""
if [ "$DCB_CAP_CURSOR_CLI_SHELL_DENY" != yes ]; then gaps="$gaps cli-shell-deny"; fi
gaps="$gaps ide-command-list"

want_hooks=0
if [ "$DCB_CAP_CURSOR_PROJECT_HOOKS" = yes ] && [ -n "$DCB_CAP_CURSOR_SESSION_EVENT" ]; then
  want_hooks=1
else
  gaps="$gaps project-hooks"
fi
if [ "$DCB_CAP_CURSOR_IGNORE_GLOB" != yes ]; then gaps="$gaps ignore-glob"; fi

# Output locations: all checked before anything is written (lib/gen.sh).
if [ "$want_hooks" -eq 1 ]; then dcb_gen_check "$outdir" .cursor/hooks.json || exit 1; fi
dcb_gen_check "$outdir" .cursorignore || exit 1

if [ "$want_hooks" -eq 1 ]; then
  ev=$(dcb_json_escape "$DCB_CAP_CURSOR_SESSION_EVENT") || exit 1
  {
    printf '{\n'
    printf '  "version": 1,\n'
    printf '  "hooks": {\n'
    printf '    "%s": [\n' "$ev"
    printf '      {\n'
    printf '        "command": "sh docs/ai/hooks/session-start.sh --json"\n'
    printf '      }\n'
    printf '    ]\n'
    printf '  }\n'
    printf '}\n'
  } > "$tmp/hooks.json" || exit 1
fi

dcb_policy_list "$pc" secret_path > "$tmp/secrets" || exit 1
dcb_policy_read_exceptions > "$tmp/exceptions" || exit 1
{
  printf '# >>> dcb-ai-setup\n'
  # Duplicates dropped, first occurrence kept.
  awk 'NF && !seen[$0]++' "$tmp/secrets"
  # Exceptions last: gitignore last-match-wins un-ignores them.
  awk 'NF && !seen[$0]++ { print "!" $0 }' "$tmp/exceptions"
  # The closing marker is "# " + three "<" + " dcb-ai-setup" (built so no here-string lookalike
  # appears in the code, which the lint rejects).
  _lt='<'
  printf '# %s%s%s dcb-ai-setup\n' "$_lt" "$_lt" "$_lt"
} > "$tmp/cursorignore" || exit 1

if [ "$want_hooks" -eq 1 ]; then
  dcb_gen_write "$outdir" .cursor/hooks.json 0644 < "$tmp/hooks.json" || exit 1
  printf 'wrote .cursor/hooks.json\n'
fi
dcb_gen_write "$outdir" .cursorignore 0644 < "$tmp/cursorignore" || exit 1
printf 'wrote .cursorignore\n'
for _g in $gaps; do
  printf 'gap cursor %s\n' "$_g"
done
