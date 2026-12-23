# shellcheck shell=sh
# dcb-ship helpers. POSIX sh. Load common.sh, policy.sh, git-ops.sh and resume.sh first.

# dcb_ship_scan_get SCAN KEY: the value of KEY in scan output (first line).
dcb_ship_scan_get() {
  printf '%s\n' "$1" | awk -v k="$2=" 'index($0, k) == 1 { print substr($0, length(k) + 1); exit }'
}

# Resume blob helpers expect the tab that dcb_resume_scan sets in its subshell.
dcb_ship_init_resume() {
  _rs_tab=$(printf '\t')
}

# dcb_ship_policy_text REF: print docs/ai/policy.conf at REF (bounded). Empty if absent.
dcb_ship_policy_text() {
  dcb_ship_init_resume
  _sp_blob=$(_dcb_resume_blob "$1" docs/ai/policy.conf) || return 1
  [ -n "$_sp_blob" ] || return 0
  _sp_text=$(_dcb_resume_blob_text "$_sp_blob") || return 1
  printf '%s' "${_sp_text%.}"
}

# dcb_ship_verify_at REF TMP: write the policy at REF into TMP/policy and print verify.
dcb_ship_verify_at() {
  dcb_ship_policy_text "$1" > "$2/policy" || return 1
  [ -s "$2/policy" ] || return 0
  dcb_policy_get "$2/policy" verify
}

# dcb_ship_tree_clean: status 0 when the working tree has no staged, changed or untracked path.
dcb_ship_tree_clean() {
  _st_status=$(GIT_OPTIONAL_LOCKS=0 dcb_git status --porcelain=v1 --untracked-files=all) || return 1
  [ -z "$_st_status" ]
}

# dcb_ship_full_sha REV: print the full SHA of REV.
dcb_ship_full_sha() {
  dcb_git rev-parse --verify "$1^{commit}"
}

# dcb_ship_is_sha TEXT: status 0 when TEXT is 40 lowercase hex digits.
dcb_ship_is_sha() {
  case $1 in
    [0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f][0-9a-f])
      return 0
      ;;
  esac
  return 1
}

# dcb_ship_run_pre_merge_commit: run pre-merge-commit as Git would. Status is the hook's.
dcb_ship_run_pre_merge_commit() {
  if dcb_git hook run --ignore-missing pre-merge-commit; then
    return 0
  else
    _sh_rc=$?
  fi
  # Git without "hook run": resolve the path and run an executable regular file.
  if [ "$_sh_rc" -eq 1 ]; then
    _sh_hook=$(dcb_git rev-parse --git-path hooks/pre-merge-commit) || return 1
    case $_sh_hook in
      /*) ;;
      *) _sh_hook="$DCB_GIT_ROOT/$_sh_hook" ;;
    esac
    if [ -f "$_sh_hook" ] && [ -x "$_sh_hook" ]; then
      "$_sh_hook"
      return $?
    fi
    # hook run exists and refused, or the hook is missing/non-executable.
    # Distinguish "unknown command" from a real hook failure by probing help.
    if dcb_git hook run --ignore-missing pre-merge-commit > /dev/null 2>&1; then
      return 0
    fi
    return "$_sh_rc"
  fi
  return "$_sh_rc"
}

# dcb_ship_rebuild_panel ROOT AGENT TODAY [FORCE_DONE_BRANCH]
# Rebuild STATUS.md from local unit refs. Works while MERGE_HEAD exists.
# When FORCE_DONE_BRANCH is set, that unit is recorded as done with next step "-".
dcb_ship_rebuild_panel() {
  dcb_ship_init_resume
  _sr_root=$1
  _sr_agent=$2
  _sr_today=$3
  _sr_force=${4:-}
  _sr_status="$_sr_root/docs/ai/STATUS.md"
  [ -f "$_sr_status" ] && [ ! -L "$_sr_status" ] || return 1
  _sr_tmp=$(dcb_tmpdir) || return 1
  _sr_rows="$_sr_tmp/rows"
  : > "$_sr_rows"
  _sr_refs=$(dcb_git for-each-ref --format='%(refname)' refs/heads) || {
    rm -rf "$_sr_tmp"
    return 1
  }
  _sr_nl='
'
  _sr_units=
  while IFS= read -r _sr_ref; do
    case $_sr_ref in refs/heads/*) ;; *) continue ;; esac
    _sr_name=${_sr_ref#refs/heads/}
    dcb_resume_is_unit "$_sr_name" || continue
    _sr_units="$_sr_units$_sr_name$_sr_nl"
  done << EOF_REFS
$_sr_refs
EOF_REFS
  _sr_us=$(printf '\037')
  _sr_fields=
  while IFS= read -r _sr_name; do
    [ -n "$_sr_name" ] || continue
    _sr_slug=$(dcb_slug "$_sr_name") || {
      rm -rf "$_sr_tmp"
      return 1
    }
    _sr_path="docs/ai/work/$_sr_slug.md"
    _sr_state=in-progress
    _sr_next=-
    _sr_date=$_sr_today
    if [ -n "$_sr_force" ] && [ "$_sr_name" = "$_sr_force" ]; then
      _sr_state="done"
      _sr_next=-
    else
      _sr_blob=$(_dcb_resume_blob "refs/heads/$_sr_name" "$_sr_path") || {
        rm -rf "$_sr_tmp"
        return 1
      }
      if [ -n "$_sr_blob" ]; then
        _sr_text=$(_dcb_resume_blob_text "$_sr_blob") || {
          rm -rf "$_sr_tmp"
          return 1
        }
        _sr_parsed=$(printf '%s' "${_sr_text%.}" | _dcb_resume_parse) || {
          rm -rf "$_sr_tmp"
          return 1
        }
        _sr_file_state=${_sr_parsed%%"$_sr_us"*}
        _sr_next=${_sr_parsed#*"$_sr_us"}
        case $_sr_file_state in
          in-progress | awaiting-approval | paused) _sr_state=$_sr_file_state ;;
          *) _sr_state=in-progress ;;
        esac
      fi
      # Merged: state file on the integration branch and tip ancestor of integration.
      _sr_merged=no
      if [ -n "$DCB_GIT_INTEGRATION" ]; then
        _sr_iblob=$(_dcb_resume_blob "refs/heads/$DCB_GIT_INTEGRATION" "$_sr_path") || true
        if [ -n "$_sr_iblob" ]; then
          if dcb_git merge-base --is-ancestor "refs/heads/$_sr_name" "refs/heads/$DCB_GIT_INTEGRATION"; then
            _sr_merged=yes
          fi
        fi
      fi
      if [ "$_sr_merged" = yes ]; then
        _sr_state="done"
        _sr_next=-
      fi
    fi
    _sr_date=$(dcb_git log -1 --format=%cs "refs/heads/$_sr_name" 2> /dev/null) || _sr_date=$_sr_today
    [ -n "$_sr_date" ] || _sr_date=$_sr_today
    if [ -n "$_sr_force" ] && [ "$_sr_name" = "$_sr_force" ]; then
      _sr_date=$_sr_today
    fi
    _sr_fields="$_sr_fields$_sr_name$_sr_us$_sr_state$_sr_us$_sr_date$_sr_us$_sr_next$_sr_us$_sr_nl"
  done << EOF_UNITS
$_sr_units
EOF_UNITS
  printf '%s' "$_sr_fields" | awk -F "$_sr_us" -v us="$_sr_us" '
    NF >= 4 {
      print $1 us $2 us $3 us $4 us "yes" us "no"
    }' | dcb_resume_panel_rows "$_sr_today" > "$_sr_rows" || {
    rm -rf "$_sr_tmp"
    return 1
  }
  _sr_rc=0
  dcb_resume_panel_write "$_sr_status" "$_sr_rows" "$_sr_today" "$_sr_agent" > "$_sr_tmp/new" || _sr_rc=$?
  case $_sr_rc in
    0)
      cat "$_sr_tmp/new" > "$_sr_status" || {
        rm -rf "$_sr_tmp"
        return 1
      }
      ;;
    10) ;;
    *)
      rm -rf "$_sr_tmp"
      return 1
      ;;
  esac
  rm -rf "$_sr_tmp"
  return 0
}
