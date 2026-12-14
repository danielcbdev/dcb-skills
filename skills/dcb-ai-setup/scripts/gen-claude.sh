#!/bin/sh
# gen-claude.sh POLICY OUTDIR
#
# Generates OUTDIR/.claude/settings.json from a project policy (docs/ai/policy.conf): native
# blocks (permissions.deny), mandatory confirmations (permissions.ask) and the SessionStart hook.
# Format and rationale: spec 06 (Claude Code). It NEVER writes a permission: the output has no
# "allow" key (spec 06: read exceptions are reported, not granted).
#
# permissions.deny, in this order, without duplicates (first occurrence kept):
#   per forbid_command, in policy order:  Bash(<cmd>)  Bash(<cmd> *)  and, when the command's last
#     token is one of the fixed flags (data/claude-midwildcard-flags.txt: force, -f, no-verify,
#     -n, hard), Bash(<cmd without that token> * <flag>*)
#   per secret_path:                      Read(./<p>)  Read(./**/<p>)
# permissions.ask: the 12 fixed guard entries (Edit and Write of the files that hold the rules).
# hooks.SessionStart: sh docs/ai/hooks/session-start.sh
#
# Each kind of entry is gated by a flag of lib/capabilities.sh (DCB_CAP_CLAUDE_*). A gated-off
# feature is not written and prints "gap claude <flag name, lowercased, _ as ->". The flags come only
# from lib/capabilities.sh: the environment cannot change them (tests edit a copy of the file).
#
# Behavior:
#   - the policy is copied once and validated first; an invalid policy exits 1 and writes nothing;
#   - "claude" not in the agent list: prints "skip claude not-configured", writes nothing, exit 0;
#   - OUTDIR must be an existing directory and not a symlink, and .claude/settings.json must have
#     no symlinked component (dcb_is_safe_path); otherwise exit 1 and nothing is written;
#   - the file is written to a temporary file in the same directory and moved into place (0644);
#   - on success prints "wrote .claude/settings.json", then the gap lines.
# Output: LF only, 2-space indentation, trailing newline, deterministic. Values only come from the
# validated policy readers and always go through dcb_json_escape.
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

LC_ALL=C
export LC_ALL

if [ "$#" -ne 2 ]; then
  dcb_die 'gen-claude: usage: gen-claude.sh POLICY OUTDIR'
fi
policy=$1
outdir=$2
# A leading "-" must not read as an option, and trailing slashes must not hide a symlink from the
# -L test below ("/" itself stays).
case $outdir in
  /*) ;;
  *) outdir=./$outdir ;;
esac
while :; do
  case $outdir in
    ?*/) outdir=${outdir%/} ;;
    *) break ;;
  esac
done

tmp=$(dcb_tmpdir) || exit 1
case $tmp in
  /*) ;;
  *) tmp=$PWD/$tmp ;;
esac
made_dir=0
finished=0
trap 'rm -rf "$tmp"; if [ "$made_dir" -eq 1 ] && [ "$finished" -eq 0 ]; then rmdir "$outdir/.claude" 2> /dev/null || :; fi' EXIT
trap 'exit 1' HUP INT TERM

# The policy is copied once; the copy is what gets validated and read (no TOCTOU).
{ cat < "$policy" > "$tmp/policy.conf"; } 2> /dev/null || dcb_die "gen-claude: cannot read policy"
pc="$tmp/policy.conf"
dcb_policy_validate "$pc" || dcb_die "gen-claude: invalid policy"

dcb_policy_list "$pc" agent > "$tmp/agents" || exit 1
if ! grep -q -x -F -e claude "$tmp/agents"; then
  printf 'skip claude not-configured\n'
  exit 0
fi

# Output location: checked before anything is written.
if [ ! -d "$outdir" ] || [ -L "$outdir" ]; then
  dcb_die "gen-claude: OUTDIR must be an existing directory and not a symlink"
fi
dcb_is_safe_path "$outdir" .claude/settings.json || dcb_die "gen-claude: unsafe output path .claude/settings.json"
if [ -d "$outdir/.claude/settings.json" ]; then
  dcb_die "gen-claude: .claude/settings.json is a directory"
fi

# add_deny ENTRY: append one deny entry, JSON-escaped, to the raw list.
add_deny() {
  _e=$(dcb_json_escape "$1") || exit 1
  printf '%s\n' "$_e" >> "$tmp/deny.raw"
}

flags_file="$script_dir/data/claude-midwildcard-flags.txt"
if [ "$DCB_CAP_CLAUDE_BASH_DENY_MIDWILDCARD" = yes ]; then
  if [ ! -f "$flags_file" ] || [ ! -r "$flags_file" ]; then
    dcb_die "gen-claude: cannot read data/claude-midwildcard-flags.txt"
  fi
fi

: > "$tmp/deny.raw"
gaps=""
dcb_policy_list "$pc" forbid_command > "$tmp/cmds" || exit 1
while IFS= read -r c || [ -n "$c" ]; do
  [ -n "$c" ] || continue
  if [ "$DCB_CAP_CLAUDE_BASH_DENY_EXACT" = yes ]; then add_deny "Bash($c)"; fi
  if [ "$DCB_CAP_CLAUDE_BASH_DENY_ARGS" = yes ]; then add_deny "Bash($c *)"; fi
  if [ "$DCB_CAP_CLAUDE_BASH_DENY_MIDWILDCARD" = yes ]; then
    case $c in
      *\ *)
        _flag=${c##* }
        _base=${c% *}
        # The fixed flags live in data/claude-midwildcard-flags.txt (one per line, whole-line match).
        _rc=0
        grep -q -x -F -e "$_flag" "$flags_file" || _rc=$?
        if [ "$_rc" -gt 1 ]; then dcb_die "gen-claude: cannot read data/claude-midwildcard-flags.txt"; fi
        if [ "$_rc" -eq 0 ]; then add_deny "Bash($_base * $_flag*)"; fi
        ;;
    esac
  fi
done < "$tmp/cmds"

dcb_policy_list "$pc" secret_path > "$tmp/secrets" || exit 1
if [ "$DCB_CAP_CLAUDE_READ_DENY" = yes ]; then
  while IFS= read -r p || [ -n "$p" ]; do
    [ -n "$p" ] || continue
    add_deny "Read(./$p)"
    add_deny "Read(./**/$p)"
  done < "$tmp/secrets"
fi

[ "$DCB_CAP_CLAUDE_BASH_DENY_EXACT" = yes ] || gaps="$gaps bash-deny-exact"
[ "$DCB_CAP_CLAUDE_BASH_DENY_ARGS" = yes ] || gaps="$gaps bash-deny-args"
[ "$DCB_CAP_CLAUDE_BASH_DENY_MIDWILDCARD" = yes ] || gaps="$gaps bash-deny-midwildcard"
[ "$DCB_CAP_CLAUDE_READ_DENY" = yes ] || gaps="$gaps read-deny"
[ "$DCB_CAP_CLAUDE_ASK_EDIT" = yes ] || gaps="$gaps ask-edit"
[ "$DCB_CAP_CLAUDE_SESSIONSTART_HOOK" = yes ] || gaps="$gaps sessionstart-hook"

# Duplicates dropped, first occurrence kept.
awk '!seen[$0]++' "$tmp/deny.raw" > "$tmp/deny"

# emit_array NAME FILE: print the JSON array "NAME": [ ... ] (4-space indent), one quoted element
# per line from FILE (already escaped), commas between elements only. No trailing newline.
emit_array() {
  if [ ! -s "$2" ]; then
    printf '    "%s": []' "$1"
    return 0
  fi
  printf '    "%s": [\n' "$1"
  awk 'NR > 1 { printf ",\n" } { printf "      \"%s\"", $0 } END { printf "\n" }' "$2"
  printf '    ]'
}

cat > "$tmp/ask" << 'EOF_ASK'
Edit(./docs/ai/policy.conf)
Edit(./.claude/settings.json)
Edit(./.codex/**)
Edit(./.cursor/**)
Edit(./.cursorignore)
Edit(./.githooks/**)
Write(./docs/ai/policy.conf)
Write(./.claude/settings.json)
Write(./.codex/**)
Write(./.cursor/**)
Write(./.cursorignore)
Write(./.githooks/**)
EOF_ASK

{
  printf '{\n'
  # shellcheck disable=SC2016 # "$schema" is a literal JSON key
  printf '  "$schema": "https://json.schemastore.org/claude-code-settings.json",\n'
  printf '  "permissions": {\n'
  emit_array deny "$tmp/deny"
  if [ "$DCB_CAP_CLAUDE_ASK_EDIT" = yes ]; then
    printf ',\n'
    emit_array ask "$tmp/ask"
  fi
  printf '\n'
  if [ "$DCB_CAP_CLAUDE_SESSIONSTART_HOOK" = yes ]; then
    printf '  },\n'
    printf '  "hooks": {\n'
    printf '    "SessionStart": [\n'
    printf '      {\n'
    printf '        "hooks": [\n'
    printf '          {\n'
    printf '            "type": "command",\n'
    printf '            "command": "sh docs/ai/hooks/session-start.sh"\n'
    printf '          }\n'
    printf '        ]\n'
    printf '      }\n'
    printf '    ]\n'
    printf '  }\n'
  else
    printf '  }\n'
  fi
  printf '}\n'
} > "$tmp/settings.json" || exit 1

if [ ! -e "$outdir/.claude" ]; then made_dir=1; fi
mkdir -p "$outdir/.claude" || dcb_die "gen-claude: cannot create .claude"
# Checked again now that the directory exists: no component may be a symlink.
dcb_is_safe_path "$outdir" .claude/settings.json || dcb_die "gen-claude: unsafe output path .claude/settings.json"
want=$(cd "$outdir" && pwd -P) || dcb_die "gen-claude: cannot enter OUTDIR"
want=${want%/}
# Write from inside .claude with relative names: the directory entered must be the one just
# checked (no component swapped for a symlink in between), and the file replaced must be regular.
(
  t=""
  trap 'if [ -n "$t" ]; then rm -f "$t"; fi' EXIT
  cd "$outdir/.claude" || exit 1
  [ "$(pwd -P)" = "$want/.claude" ] || exit 1
  if [ -e settings.json ] || [ -L settings.json ]; then
    if [ -L settings.json ] || [ ! -f settings.json ]; then exit 1; fi
  fi
  t=$(mktemp ./.settings.json.XXXXXX) || exit 1
  cat "$tmp/settings.json" > "$t" || exit 1
  chmod 0644 "$t" || exit 1
  mv -f "$t" ./settings.json || exit 1
  t=""
) || dcb_die "gen-claude: cannot write .claude/settings.json"
finished=1

printf 'wrote .claude/settings.json\n'
for _g in $gaps; do
  printf 'gap claude %s\n' "$_g"
done
