#!/bin/sh
# install.sh: install, update, remove and report the dcb-* agent skills for Claude Code, Codex
# and Cursor.
#
# Usage: sh install.sh [install|uninstall|status] [--agent claude|codex|cursor|all] [--dry-run]
#
# Safety (spec 02): this is the only script that writes under HOME. It writes only inside an
# agent's skills folder, only to subfolders named like a skill of this repository (dcb-*), never
# overwrites a skill it does not own, never touches agent config files, never uses the network
# and never needs sudo. It does not source the skills' libraries, so it works even if a skill
# is broken.
#
# Ownership: a symlink is ours when it resolves to this repository's skills/<skill>, or when it
# is dangling and its target ends in /skills/<skill>. A directory is ours when it holds the
# marker file .dcb-skills-install. Anything else is refused.
#
# Exit: 0 ok; 1 a refusal or a failure on install or uninstall, or a fatal error (HOME unset,
# no valid skill) for any command (status reports refusals but still exits 0); 2 usage error.
set -eu

# No CDPATH (cd must never print or jump through it) and a locale-independent name check.
unset CDPATH
LC_ALL=C
export LC_ALL

MARKER=.dcb-skills-install
# Never let ls quote or escape names: the link target is read from its output.
QUOTING_STYLE=literal
export QUOTING_STYLE

usage() {
  printf '%s\n' 'usage: sh install.sh [install|uninstall|status] [--agent claude|codex|cursor|all] [--dry-run]' >&2
  exit 2
}

die() {
  printf 'install.sh: %s\n' "$1" >&2
  exit 1
}

CMD=install
AGENT=all
DRY=0
while [ "$#" -gt 0 ]; do
  case $1 in
    install | uninstall | status) CMD=$1 ;;
    --agent)
      [ "$#" -ge 2 ] || usage
      AGENT=$2
      shift
      ;;
    --agent=*) AGENT=${1#--agent=} ;;
    --dry-run) DRY=1 ;;
    *) usage ;;
  esac
  shift
done
case $AGENT in
  claude | codex | cursor | all) ;;
  *) usage ;;
esac

# Repository root: the directory of this script, resolved physically.
case $0 in
  */*) SELF_DIR=${0%/*} ;;
  *) SELF_DIR=. ;;
esac
REPO=$(cd -P -- "$SELF_DIR" && pwd -P) || die 'cannot resolve the repository path'

[ -n "${HOME:-}" ] || die 'HOME is not set'
[ -d "$HOME" ] || die 'HOME is not a directory'

# OS: Windows (Git Bash) copies, everything else links. DCB_UNAME overrides uname for tests.
UNAME_S=${DCB_UNAME:-$(uname -s)}
case $UNAME_S in
  MINGW* | MSYS* | CYGWIN*) WINDOWS=1 ;;
  *) WINDOWS=0 ;;
esac

# Skills of this repository: every skills/dcb-* directory that holds a SKILL.md. A name becomes
# part of paths under HOME (and is later split on spaces), so it is validated here, once: it must
# start with dcb- and use only [A-Za-z0-9._-]. Anything else is reported, skipped, and makes
# install and uninstall exit 1.
HAD_REFUSAL=0
# Staging folder of a Windows copy in progress; removed on exit, Ctrl-C or termination.
STAGE=
cleanup() {
  if [ -n "${STAGE:-}" ]; then
    shielded rm -rf -- "$STAGE"
    STAGE=
  fi
}
trap cleanup EXIT
trap 'cleanup; exit 130' INT
trap 'cleanup; exit 143' TERM

# The Windows swap must not be cut in half: between its two renames INT and TERM are only
# recorded (PENDING_SIG) and acted on once the swap is done. SIGKILL cannot be caught.
PENDING_SIG=0
defer_signals() {
  PENDING_SIG=0
  trap 'PENDING_SIG=130' INT
  trap 'PENDING_SIG=143' TERM
}
# shielded <command> [args...]: children ignore signals during the swap window.
shielded() {
  (
    trap '' INT TERM
    exec "$@"
  )
}
resume_signals() {
  trap 'cleanup; exit 130' INT
  trap 'cleanup; exit 143' TERM
  if [ "$PENDING_SIG" -ne 0 ]; then
    cleanup
    exit "$PENDING_SIG"
  fi
}
SKILLS=
for d in "$REPO"/skills/dcb-*; do
  if [ -d "$d" ] && [ ! -L "$d" ] && [ -f "$d/SKILL.md" ]; then
    n=${d##*/}
    case $n in
      dcb-?*) ;;
      *) n= ;;
    esac
    case $n in
      *[!A-Za-z0-9._-]*) n= ;;
    esac
    if [ -n "$n" ]; then
      SKILLS="$SKILLS $n"
    else
      printf 'install.sh: unsafe skill name, skipped: %s\n' "${d##*/}" >&2
      HAD_REFUSAL=1
    fi
  fi
done
# Globbing stays on for the skills/dcb-* loop only; it is off from here on.
set -f
[ -n "$SKILLS" ] || die "no valid skills/dcb-* directory with a SKILL.md in $REPO"

# agent_home <agent>: the folder whose existence means the agent is installed.
agent_home() {
  case $1 in
    claude) printf '%s\n' "$HOME/.claude" ;;
    cursor) printf '%s\n' "$HOME/.cursor" ;;
    codex)
      if [ -n "${CODEX_HOME:-}" ]; then
        printf '%s\n' "$CODEX_HOME"
      else
        printf '%s\n' "$HOME/.codex"
      fi
      ;;
  esac
}


# row <agent> <skill> <state> <target> [reason]
row() {
  if [ "$3" = refused ]; then
    HAD_REFUSAL=1
  fi
  if [ -n "${5:-}" ]; then
    printf '%s %s %s %s (%s)\n' "$1" "$2" "$3" "$4" "$5"
  else
    printf '%s %s %s %s\n' "$1" "$2" "$3" "$4"
  fi
}

# act <text>: in dry-run, announce an action that is not performed.
act() {
  if [ "$DRY" -eq 1 ]; then
    printf 'dry-run: would %s\n' "$1"
  fi
}

# link_target <path>: the string stored in the symlink, read from `ls -ld` (plain readlink is
# not among the allowed utilities).
link_target() {
  lt_out=$(ls -ld -- "$1")
  printf '%s\n' "${lt_out#*"$1 -> "}"
}

# classify <skill> <target>: sets KIND and REASON.
#   absent        nothing at the target
#   ours-link     symlink to this repository's skill (live)
#   ours-dangling dangling symlink whose target ends in /skills/<skill>
#   ours-copy     directory with the marker file
#   foreign       anything else (REASON says what)
classify() {
  cl_skill=$1
  cl_t=$2
  KIND=foreign
  REASON=
  if [ -L "$cl_t" ]; then
    cl_link=$(link_target "$cl_t")
    if [ -e "$cl_t" ]; then
      cl_res=$(cd -P -- "$cl_t" 2> /dev/null && pwd -P) || cl_res=
      if [ "$cl_res" = "$REPO/skills/$cl_skill" ]; then
        KIND=ours-link
      else
        REASON='symlink that does not point to this repository'
      fi
    else
      case $cl_link in
        */skills/"$cl_skill") KIND=ours-dangling ;;
        *) REASON='dangling symlink that is not ours' ;;
      esac
    fi
  elif [ -d "$cl_t" ]; then
    if [ -f "$cl_t/$MARKER" ]; then
      KIND=ours-copy
    else
      REASON='directory not installed by dcb-skills'
    fi
  elif [ -e "$cl_t" ]; then
    REASON='not a directory'
  else
    KIND=absent
  fi
}

skill_version() {
  sv_v=
  if [ -f "$REPO/skills/$1/VERSION" ]; then
    IFS= read -r sv_v < "$REPO/skills/$1/VERSION" || true
  fi
  printf '%s\n' "${sv_v:-unknown}"
}

# remove_ours <kind> <target>: removes a target already classified as ours.
remove_ours() {
  case $1 in
    ours-link | ours-dangling) rm -f -- "$2" ;;
    ours-copy) rm -rf -- "$2" ;;
  esac
}

# warn_if_modified <skill> <target>: the copy is replaced; say so when it differs from the source.
warn_if_modified() {
  wm_old=unknown
  while IFS= read -r wm_line || [ -n "$wm_line" ]; do
    case $wm_line in version=*) wm_old=${wm_line#version=}; break ;; esac
  done < "$2/$MARKER"
  wm_new=$(skill_version "$1")
  if [ "$wm_old" != "$wm_new" ]; then
    if [ "$DRY" -eq 1 ]; then
      printf 'warning: %s is version %s; it would be replaced by %s\n' "$2" "$wm_old" "$wm_new"
    else
      printf 'warning: %s is version %s; it is replaced by %s\n' "$2" "$wm_old" "$wm_new"
    fi
  elif diff -r -q -- "$REPO/skills/$1" "$2" 2> /dev/null | grep -v -F -e "$MARKER" > /dev/null; then
    if [ "$DRY" -eq 1 ]; then
      printf 'warning: %s has local changes; they would be replaced\n' "$2"
    else
      printf 'warning: %s has local changes; they are replaced\n' "$2"
    fi
  fi
}

# place <agent> <skill> <target> <state>: put the link or the copy in place and report.
place() {
  pl_agent=$1
  pl_skill=$2
  pl_t=$3
  pl_state=$4
  pl_src="$REPO/skills/$pl_skill"
  if [ "$WINDOWS" -eq 1 ]; then
    act "copy $pl_src to $pl_t"
    if [ "$DRY" -eq 0 ]; then
      # Stage next to the target (same filesystem), swap by rename, delete the old copy last:
      # a failure never leaves the user without the previous working copy.
      if ! STAGE=$(shielded mktemp -d "$pl_t.new.XXXXXX" 2> /dev/null); then
        STAGE=
        row "$pl_agent" "$pl_skill" refused "$pl_t" 'copy failed'
        return 0
      fi
      if ! cp -R -- "$pl_src/." "$STAGE/" 2> /dev/null; then
        cleanup
        row "$pl_agent" "$pl_skill" refused "$pl_t" 'copy failed'
        return 0
      fi
      chmod 755 "$STAGE"
      printf 'source=%s\nversion=%s\n' "$REPO" "$(skill_version "$pl_skill")" > "$STAGE/$MARKER"
      defer_signals
      pl_old=
      if [ "$KIND" != absent ]; then
        if ! shielded mktemp -d "$pl_t.old.XXXXXX" >> "$STAGE/$MARKER" 2> /dev/null; then
          pl_old=
          cleanup
          row "$pl_agent" "$pl_skill" refused "$pl_t" 'copy failed'
          resume_signals
          return 0
        fi
        {
          IFS= read -r pl_source
          IFS= read -r pl_version
          IFS= read -r pl_old || pl_old=
        } < "$STAGE/$MARKER"
        printf '%s\n%s\n' "$pl_source" "$pl_version" > "$STAGE/$MARKER"
        if ! shielded mv -- "$pl_t" "$pl_old/prev" 2> /dev/null; then
          shielded rmdir "$pl_old" 2> /dev/null || true
          cleanup
          row "$pl_agent" "$pl_skill" refused "$pl_t" 'copy in use; close the agent and retry'
          resume_signals
          return 0
        fi
      fi
      if ! shielded mv -- "$STAGE" "$pl_t" 2> /dev/null; then
        if [ -n "$pl_old" ]; then
          # Never move into an existing folder (that would nest the previous copy inside it).
          if [ ! -e "$pl_t" ] && [ ! -L "$pl_t" ] && shielded mv -- "$pl_old/prev" "$pl_t" 2> /dev/null; then
            shielded rmdir "$pl_old" 2> /dev/null || true
          else
            printf 'warning: the previous copy is kept in %s/prev; move it back to %s by hand\n' "$pl_old" "$pl_t"
          fi
        fi
        cleanup
        row "$pl_agent" "$pl_skill" refused "$pl_t" 'cannot move the new copy into place'
        resume_signals
        return 0
      fi
      STAGE=
      if [ -n "$pl_old" ] && ! shielded rm -rf -- "$pl_old" 2> /dev/null; then
        printf 'warning: could not delete the previous copy; remove it manually: %s\n' "$pl_old"
      fi
      row "$pl_agent" "$pl_skill" "$pl_state" "$pl_t"
      resume_signals
      return 0
    fi
  else
    act "link $pl_t to $pl_src"
    if [ "$DRY" -eq 0 ]; then
      remove_ours "$KIND" "$pl_t"
      if ! ln -s -- "$pl_src" "$pl_t" 2> /dev/null; then
        row "$pl_agent" "$pl_skill" refused "$pl_t" 'cannot create the symlink'
        return 0
      fi
    fi
  fi
  row "$pl_agent" "$pl_skill" "$pl_state" "$pl_t"
}

# Remove only recognizable swap leftovers that carry our marker (or empty old containers).
sweep_leftovers() {
  sw_agent=$1 sw_skill=$2 sw_sd=$3
  set +f
  for sw_path in "$sw_sd/$sw_skill".new.* "$sw_sd/$sw_skill".old.*; do
    [ -e "$sw_path" ] || [ -L "$sw_path" ] || continue
    case $sw_path in
      "$sw_sd/$sw_skill".new.*) sw_suffix=${sw_path#"$sw_sd/$sw_skill".new.} ;;
      *) sw_suffix=${sw_path#"$sw_sd/$sw_skill".old.} ;;
    esac
    case $sw_suffix in
      [A-Za-z0-9][A-Za-z0-9][A-Za-z0-9][A-Za-z0-9][A-Za-z0-9][A-Za-z0-9]) ;;
      *) continue ;;
    esac
    sw_ours=0
    sw_empty=0
    if [ -d "$sw_path" ] && [ ! -L "$sw_path" ]; then
      case $sw_path in
        "$sw_sd/$sw_skill".new.*)
          [ -f "$sw_path/$MARKER" ] && sw_ours=1
          ;;
        *)
          sw_count=0
          for sw_entry in "$sw_path"/* "$sw_path"/.[!.]* "$sw_path"/..?*; do
            [ -e "$sw_entry" ] || [ -L "$sw_entry" ] || continue
            sw_count=$((sw_count + 1))
          done
          if [ "$sw_count" -eq 0 ]; then
            sw_ours=1 sw_empty=1
          elif [ "$sw_count" -eq 1 ] && [ -d "$sw_path/prev" ] && [ ! -L "$sw_path/prev" ] && [ -f "$sw_path/prev/$MARKER" ]; then
            sw_ours=1
          fi
          ;;
      esac
    fi
    if [ "$sw_ours" -eq 1 ]; then
      if [ "$DRY" -eq 1 ]; then
        act "remove $sw_path"
      elif { [ "$sw_empty" -eq 1 ] && rmdir -- "$sw_path"; } || { [ "$sw_empty" -eq 0 ] && rm -rf -- "$sw_path"; }; then
        row "$sw_agent" "$sw_skill" removed "$sw_path"
      else
        row "$sw_agent" "$sw_skill" refused "$sw_path" 'cannot remove leftover'
      fi
    else
      printf 'warning: %s looks like an interrupted update but is not ours; delete it by hand\n' "$sw_path"
    fi
  done
  set -f
}

do_agent() {
  da_agent=$1
  da_home=$(agent_home "$da_agent")
  da_sd="$da_home/skills"
  da_detected=0
  da_create_announced=0
  [ -d "$da_home" ] && da_detected=1
  for da_skill in $SKILLS; do
    da_t="$da_sd/$da_skill"
    if [ "$da_detected" -eq 0 ]; then
      row "$da_agent" "$da_skill" skipped "$da_t"
      continue
    fi
    if [ -e "$da_sd" ] || [ -L "$da_sd" ]; then
      if [ ! -d "$da_sd" ]; then
        row "$da_agent" "$da_skill" refused "$da_t" 'skills folder is not a directory'
        continue
      fi
    elif [ "$CMD" = install ]; then
      # Only the skills folder is created; the agent folder already exists.
      if [ "$da_create_announced" -eq 0 ]; then
        act "create $da_sd"
        da_create_announced=1
      fi
      if [ "$DRY" -eq 0 ]; then
        mkdir -- "$da_sd" || die "cannot create $da_sd"
      fi
    fi
    if [ "$CMD" != status ]; then
      sweep_leftovers "$da_agent" "$da_skill" "$da_sd"
    fi
    classify "$da_skill" "$da_t"
    case $CMD in
      install)
        case $KIND in
          absent) place "$da_agent" "$da_skill" "$da_t" installed ;;
          foreign) row "$da_agent" "$da_skill" refused "$da_t" "$REASON" ;;
          *)
            if [ "$KIND" = ours-copy ]; then
              warn_if_modified "$da_skill" "$da_t"
            fi
            place "$da_agent" "$da_skill" "$da_t" updated
            ;;
        esac
        ;;
      uninstall)
        case $KIND in
          absent) row "$da_agent" "$da_skill" absent "$da_t" ;;
          foreign) row "$da_agent" "$da_skill" refused "$da_t" "$REASON" ;;
          *)
            act "remove $da_t"
            if [ "$DRY" -eq 0 ]; then
              remove_ours "$KIND" "$da_t"
            fi
            row "$da_agent" "$da_skill" removed "$da_t"
            ;;
        esac
        ;;
      status)
        case $KIND in
          absent) row "$da_agent" "$da_skill" absent "$da_t" ;;
          foreign) row "$da_agent" "$da_skill" refused "$da_t" "$REASON" ;;
          ours-dangling) row "$da_agent" "$da_skill" dangling "$da_t" ;;
          *) row "$da_agent" "$da_skill" installed "$da_t" ;;
        esac
        ;;
    esac
  done
}

if [ "$DRY" -eq 1 ]; then
  printf 'dry-run: nothing is changed\n'
fi
if [ "$AGENT" = all ]; then
  AGENTS='claude codex cursor'
else
  AGENTS=$AGENT
fi
for a in $AGENTS; do
  do_agent "$a"
done

if [ "$CMD" != status ] && [ "$HAD_REFUSAL" -ne 0 ]; then
  exit 1
fi
exit 0
