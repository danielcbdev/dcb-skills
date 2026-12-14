# shellcheck shell=sh
# Shared output writer of the generators (gen-claude.sh, gen-codex.sh, ...). POSIX sh.
# Source with: . "$DCB_LIB/gen.sh" (after lib/common.sh, which provides dcb_is_safe_path).
# Sourcing only defines functions.
#
# dcb_gen_check OUTDIR REL
#   Status 0 only if REL could be written below OUTDIR; touches nothing. Checks:
#     - OUTDIR has no newline in its name, is an existing directory and not a symlink (trailing
#       slashes are ignored; a relative OUTDIR gets "./" so a leading "-" is never an option and
#       CDPATH is never used);
#     - dcb_is_safe_path OUTDIR REL (no ".." or ".git" component, no symlinked component);
#     - REL does not name an existing directory or other non-regular file.
#   A reason goes to stderr on failure, in the common format: "dcb: error: gen: <reason>"
#   (dcb_log, so lib/common.sh must be sourced first).
#
# dcb_gen_write OUTDIR REL MODE
#   Reads the content from stdin and writes OUTDIR/REL (REL may be nested: the missing
#   directories are created). Steps: dcb_gen_check; mkdir -p; dcb_is_safe_path again (now that
#   the directories exist); cd into the parent and compare pwd -P with the real OUTDIR (the
#   directory entered is the one just checked); refuse a target that exists and is not a regular
#   file; write a relative mktemp file in that directory, chmod MODE, mv -f into place.
#   Side-effect free on failure: the temporary file is removed, and every directory this call
#   created is removed again (rmdir, deepest first), so a failed run leaves no new directory.
#   Status 0 on success, 1 on failure (reason on stderr, same format).
#
# dcb_gen_cleanup
#   For an EXIT trap: removes the directories of a dcb_gen_write that was interrupted before it
#   returned (a signal). A no-op otherwise.

# Directories created by the dcb_gen_write in progress, one per line, deepest first.
_DCB_GEN_MADE=""

# _dcb_gen_outdir OUTDIR: set _dcb_gen_o to the normalized OUTDIR.
_dcb_gen_outdir() {
  _dcb_gen_o=$1
  case $_dcb_gen_o in
    /*) ;;
    *) _dcb_gen_o=./$_dcb_gen_o ;;
  esac
  while :; do
    case $_dcb_gen_o in
      ?*/) _dcb_gen_o=${_dcb_gen_o%/} ;;
      *) break ;;
    esac
  done
}

# _dcb_gen_canon REL: set _dcb_gen_c to REL without empty and "." components; status 1 if
# nothing is left, REL is absolute, or REL ends in "/" (it would name a directory).
_dcb_gen_canon() {
  _dcb_gen_c=""
  case $1 in
    /* | */) return 1 ;;
  esac
  _dcb_gen_r=$1
  while [ -n "$_dcb_gen_r" ]; do
    case $_dcb_gen_r in
      */*)
        _dcb_gen_k=${_dcb_gen_r%%/*}
        _dcb_gen_r=${_dcb_gen_r#*/}
        ;;
      *)
        _dcb_gen_k=$_dcb_gen_r
        _dcb_gen_r=""
        ;;
    esac
    case $_dcb_gen_k in
      '' | .) continue ;;
    esac
    _dcb_gen_c=${_dcb_gen_c:+$_dcb_gen_c/}$_dcb_gen_k
  done
  [ -n "$_dcb_gen_c" ]
}

dcb_gen_check() {
  if [ "$#" -ne 2 ]; then
    dcb_log error "gen: usage: dcb_gen_check OUTDIR REL"
    return 1
  fi
  case $1 in
    *"
"*)
      dcb_log error "gen: OUTDIR must not contain a newline"
      return 1
      ;;
  esac
  _dcb_gen_outdir "$1"
  if [ ! -d "$_dcb_gen_o" ] || [ -L "$_dcb_gen_o" ]; then
    dcb_log error "gen: OUTDIR must be an existing directory and not a symlink"
    return 1
  fi
  if ! _dcb_gen_canon "$2"; then
    dcb_log error "gen: bad output path $2"
    return 1
  fi
  if ! dcb_is_safe_path "$_dcb_gen_o" "$_dcb_gen_c"; then
    dcb_log error "gen: unsafe output path $2"
    return 1
  fi
  if [ -e "$_dcb_gen_o/$_dcb_gen_c" ] || [ -L "$_dcb_gen_o/$_dcb_gen_c" ]; then
    if [ -L "$_dcb_gen_o/$_dcb_gen_c" ] || [ ! -f "$_dcb_gen_o/$_dcb_gen_c" ]; then
      dcb_log error "gen: $2 is not a regular file"
      return 1
    fi
  fi
  return 0
}

# _dcb_gen_undo: remove the directories listed in _DCB_GEN_MADE (deepest first), forget them.
_dcb_gen_undo() {
  while IFS= read -r _dcb_gen_d; do
    [ -n "$_dcb_gen_d" ] || continue
    rmdir "$_dcb_gen_d" 2> /dev/null || :
  done << EOF_GEN_MADE
$_DCB_GEN_MADE
EOF_GEN_MADE
  _DCB_GEN_MADE=""
}

dcb_gen_cleanup() {
  _dcb_gen_undo
  return 0
}

dcb_gen_write() {
  if [ "$#" -ne 3 ]; then
    dcb_log error "gen: usage: dcb_gen_write OUTDIR REL MODE"
    return 1
  fi
  dcb_gen_check "$1" "$2" || return 1
  _dcb_gen_w_out=$_dcb_gen_o
  _dcb_gen_w_rel=$_dcb_gen_c
  _dcb_gen_w_mode=$3
  case $_dcb_gen_w_rel in
    */*)
      _dcb_gen_w_par=${_dcb_gen_w_rel%/*}
      _dcb_gen_w_base=${_dcb_gen_w_rel##*/}
      ;;
    *)
      _dcb_gen_w_par=""
      _dcb_gen_w_base=$_dcb_gen_w_rel
      ;;
  esac

  # Directories that do not exist yet (mkdir -p creates all of them, from the first missing one).
  _DCB_GEN_MADE=""
  _dcb_gen_w_cur=$_dcb_gen_w_out
  _dcb_gen_w_rest=$_dcb_gen_w_par
  _dcb_gen_w_missing=0
  while [ -n "$_dcb_gen_w_rest" ]; do
    case $_dcb_gen_w_rest in
      */*)
        _dcb_gen_w_k=${_dcb_gen_w_rest%%/*}
        _dcb_gen_w_rest=${_dcb_gen_w_rest#*/}
        ;;
      *)
        _dcb_gen_w_k=$_dcb_gen_w_rest
        _dcb_gen_w_rest=""
        ;;
    esac
    _dcb_gen_w_cur=$_dcb_gen_w_cur/$_dcb_gen_w_k
    if [ "$_dcb_gen_w_missing" -eq 1 ] || { [ ! -e "$_dcb_gen_w_cur" ] && [ ! -L "$_dcb_gen_w_cur" ]; }; then
      _dcb_gen_w_missing=1
      _DCB_GEN_MADE="$_dcb_gen_w_cur
$_DCB_GEN_MADE"
    fi
  done

  if [ -n "$_dcb_gen_w_par" ]; then
    if ! mkdir -p "$_dcb_gen_w_out/$_dcb_gen_w_par"; then
      _dcb_gen_undo
      dcb_log error "gen: cannot create the directory of $2"
      return 1
    fi
  fi
  # Checked again now that the directories exist: no component may be a symlink.
  if ! dcb_is_safe_path "$_dcb_gen_w_out" "$_dcb_gen_w_rel"; then
    _dcb_gen_undo
    dcb_log error "gen: unsafe output path $2"
    return 1
  fi
  if ! _dcb_gen_w_want=$(cd "$_dcb_gen_w_out" && pwd -P); then
    _dcb_gen_undo
    dcb_log error "gen: cannot enter OUTDIR"
    return 1
  fi
  _dcb_gen_w_want=${_dcb_gen_w_want%/}
  _dcb_gen_w_dir=$_dcb_gen_w_out
  _dcb_gen_w_exp=$_dcb_gen_w_want
  if [ -n "$_dcb_gen_w_par" ]; then
    _dcb_gen_w_dir=$_dcb_gen_w_out/$_dcb_gen_w_par
    _dcb_gen_w_exp=$_dcb_gen_w_want/$_dcb_gen_w_par
  fi

  # Write from inside the parent directory with relative names: the directory entered must be
  # the one just checked (no component swapped for a symlink in between), and the file replaced
  # must be regular.
  if (
    t=""
    trap 'if [ -n "$t" ]; then rm -f "$t"; fi' EXIT
    trap 'exit 1' HUP INT TERM
    cd "$_dcb_gen_w_dir" || exit 1
    [ "$(pwd -P)" = "$_dcb_gen_w_exp" ] || exit 1
    if [ -e "./$_dcb_gen_w_base" ] || [ -L "./$_dcb_gen_w_base" ]; then
      if [ -L "./$_dcb_gen_w_base" ] || [ ! -f "./$_dcb_gen_w_base" ]; then exit 1; fi
    fi
    t=$(mktemp "./.$_dcb_gen_w_base.XXXXXX") || exit 1
    cat > "$t" || exit 1
    chmod "$_dcb_gen_w_mode" "$t" || exit 1
    mv -f "$t" "./$_dcb_gen_w_base" || exit 1
    t=""
  ); then
    _DCB_GEN_MADE=""
    return 0
  fi
  _dcb_gen_undo
  dcb_log error "gen: cannot write $2"
  return 1
}
