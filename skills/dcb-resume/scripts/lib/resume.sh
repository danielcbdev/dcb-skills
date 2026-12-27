# shellcheck shell=sh
# dcb-resume scan: the real state of every unit of work, read from Git without writing anything.
# POSIX sh. Load common.sh, policy.sh and git-ops.sh first.
#
# dcb_resume_scan ROOT prints one key=value line per fact (values through dcb_kv):
#   root, branch, role, integration, language, tree, staged*, changed*, untracked*,
#   record_dirty, unrecorded, units, then for i = 1..units, in panel order:
#   unit.<i>.branch ref file file_state next merged state checkpoint behind last_date
#   in_panel panel_state current
# Exit: 0 done; 1 invalid root or policy, or a Git failure (dies); 3 the docs/ai layer is not set
# up (or one of its paths is a symlink); 4 a Git operation (merge, rebase...) is in progress.
# Nothing is printed on stdout unless the scan succeeds.
#
# dcb_resume_panel_rows and dcb_resume_panel_write (end of this file) build the panel rows from
# the scan output and the new STATUS.md around them; panel.sh decides and writes.
#
# Records are data: branch names, STATUS.md and state files may be hostile. Branch names reach
# Git only as full refnames read from for-each-ref (never as options or revision syntax); a
# name from STATUS.md that matches no ref is never passed to Git. State files are read through
# Git (cat-file, at most 64 KiB) except the current branch's, read from the working tree only
# when it is a regular file.

# dcb_resume_is_unit NAME: status 0 when NAME is <type>/<rest> with a protocol type and a
# non-empty rest.
dcb_resume_is_unit() {
  case $1 in
    feat/?* | fix/?* | chore/?* | docs/?* | refactor/?* | test/?*) return 0 ;;
  esac
  return 1
}

# Refuse protected record paths before opening their files or blobs. The policy has already
# validated these shell patterns. Record paths always end in .md, so the dotenv example
# exceptions do not apply.
_dcb_resume_require_record_path() {
  while IFS= read -r _rp_pattern; do
    [ -n "$_rp_pattern" ] || continue
    _rp_bare=${_rp_pattern#\*\*/}
    # shellcheck disable=SC2254
    case $1 in
      $_rp_pattern | */$_rp_pattern | $_rp_bare | */$_rp_bare)
        dcb_die "$_rs_op: record path blocked by policy: $1"
        ;;
    esac
  done << EOF_SECRET_PATHS
$_rs_secret_paths
EOF_SECRET_PATHS
}

# _dcb_resume_refs_for NAME: from $_rs_refs (for-each-ref output), print refs/heads/NAME, then
# each refs/remotes/<remote>/NAME (one-component remote), in for-each-ref order.
_dcb_resume_refs_for() {
  printf '%s\n' "$_rs_refs" | DCB_RS_NAME="$1" awk '
    BEGIN { b = ENVIRON["DCB_RS_NAME"] }
    $0 == "refs/heads/" b { print; next }
    index($0, "refs/remotes/") == 1 {
      rest = substr($0, 14)
      n = length(rest) - length(b)
      if (n >= 2 && substr(rest, n) == "/" b && index(substr(rest, 1, n - 1), "/") == 0) print
    }'
}

# _dcb_resume_blob REF PATH: print the blob id of PATH in REF when it is a regular file there;
# print nothing when it is absent or not a regular file. Status 1 when Git fails.
_dcb_resume_blob() {
  _rs_entry=$(dcb_git ls-tree --full-tree "$1" -- "$2") || return 1
  case $_rs_entry in
    "100644 blob "* | "100755 blob "*)
      _rs_entry=${_rs_entry#* blob }
      printf '%s\n' "${_rs_entry%%"$_rs_tab"*}"
      ;;
  esac
}

# Return bounded file bytes with a trailing marker, so command substitution preserves newlines.
# Keep head's status separate from the bytes: a POSIX pipeline returns the status of tr.
_dcb_resume_file_text() (
  _rf_text=$({
    _rf_rc=0
    head -c "$2" < "$1" || _rf_rc=$?
    printf '\n%s' "$_rf_rc"
  } | LC_ALL=C tr '\000' '\037') || return 1
  [ "${_rf_text##*"$_rs_nl"}" = 0 ] || return 1
  printf '%s.' "${_rf_text%"$_rs_nl"*}"
)

# Git can receive SIGPIPE when a large blob reaches the cap. Require the full expected
# prefix, which also catches missing or truncated blob data without reading beyond the cap.
_dcb_resume_blob_text() (
  _rb_size=$(dcb_git cat-file -s "$1") || return 1
  case $_rb_size in '' | *[!0-9]*) return 1 ;; esac
  [ "$_rb_size" != 0 ] || { printf '.'; return 0; }
  if [ "${#_rb_size}" -gt 5 ] || [ "$_rb_size" -gt 65536 ]; then _rb_size=65536; fi
  _rb_text=$(
    dcb_git cat-file blob "$1" | head -c "$_rb_size" | LC_ALL=C tr '\000' '\037' || exit 1
    printf '.'
  ) || return 1
  [ "${#_rb_text}" -eq "$((_rb_size + 1))" ] || return 1
  printf '%s' "$_rb_text"
)

# _dcb_resume_parse: read a state file on stdin; print "<State><US><next>" where State is the
# first "- State:" value before any "##" heading and next is the first non-blank line of the
# "## Next step (exact)" section. Both are trimmed with control bytes removed; next is cut to
# at most 200 bytes, on a UTF-8 character boundary.
_dcb_resume_parse() {
  LC_ALL=C tr -d '\000\037' | LC_ALL=C awk '
    function trim(s) {
      gsub(/[[:cntrl:]]/, "", s)
      sub(/^[ \t]+/, "", s)
      sub(/[ \t]+$/, "", s)
      return s
    }
    BEGIN {
      for (i = 1; i < 256; i++) ord[sprintf("%c", i)] = i
      st = ""; nx = ""; got_st = 0; seen_h2 = 0; in_next = 0; done_next = 0
    }
    { sub(/\r$/, "") }
    !got_st && !seen_h2 && /^- State:/ { st = substr($0, 9); got_st = 1; next }
    /^#+([ \t]|$)/ {
      if (in_next) { in_next = 0; done_next = 1 }
      if (/^##/) seen_h2 = 1
      if (!done_next && /^## Next step \(exact\)[ \t]*$/) in_next = 1
      next
    }
    in_next {
      line = trim($0)
      if (line != "") { nx = line; in_next = 0; done_next = 1 }
    }
    END {
      st = trim(st)
      if (length(nx) > 200) {
        nx = substr(nx, 1, 200)
        k = 200
        while (k > 0 && ord[substr(nx, k, 1)] >= 128 && ord[substr(nx, k, 1)] < 192) k--
        if (k > 0) {
          b = ord[substr(nx, k, 1)]
          need = 1
          if (b >= 240) need = 4
          else if (b >= 224) need = 3
          else if (b >= 192) need = 2
          if (200 - k + 1 < need) nx = substr(nx, 1, k - 1)
        }
      }
      printf "%s\037%s\n", st, nx
    }'
}

# _dcb_resume_panel: print "<branch><US><state>" for each row of the first table on stdin
# (the header row, the separator row, then the lines that start with "|"), first row per
# branch. Cells split on unescaped "|"; "\|" is a literal pipe. The branch cell is trimmed and
# loses one pair of surrounding backticks (code span), or else its Markdown backslash escapes.
_dcb_resume_panel() {
  LC_ALL=C tr -d '\000\037' | LC_ALL=C awk '
    function trim(s) {
      gsub(/[[:cntrl:]]/, "", s)
      sub(/^[ \t]+/, "", s)
      sub(/[ \t]+$/, "", s)
      return s
    }
    function unescape(s,   out, i, c, d) {
      out = ""
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        d = substr(s, i + 1, 1)
        if (c == "\\" && d != "" && index(punct, d) > 0) { out = out d; i++ }
        else out = out c
      }
      return out
    }
    BEGIN {
      punct = "!\"#$%&\047()*+,-./:;<=>?@[\\]^_`{|}~"
      intable = 0; prevbar = 0
    }
    { sub(/\r$/, "") }
    intable {
      if (substr($0, 1, 1) != "|") exit
      n = 0; cell = ""
      for (i = 2; i <= length($0) && n < 2; i++) {
        c = substr($0, i, 1)
        if (c == "\\" && substr($0, i + 1, 1) == "|") { cell = cell "\\|"; i++; continue }
        if (c == "|") { cells[++n] = cell; cell = ""; continue }
        cell = cell c
      }
      if (n < 2) { cells[++n] = cell; if (n < 2) cells[2] = "" }
      b = trim(cells[1])
      if (length(b) >= 2 && substr(b, 1, 1) == "`" && substr(b, length(b), 1) == "`") {
        b = substr(b, 2, length(b) - 2)
        gsub(/\\\|/, "|", b)
        b = trim(b)
      } else {
        b = unescape(b)
      }
      s = cells[2]
      gsub(/\\\|/, "|", s)
      s = trim(s)
      if (b != "" && !(b in seen)) { seen[b] = 1; printf "%s\037%s\n", b, s }
      next
    }
    prevbar && /^\|[ \t]*:?-+:?[ \t]*(\|[ \t]*:?-+:?[ \t]*)*\|?[ \t]*$/ { intable = 1; next }
    { prevbar = (substr($0, 1, 1) == "|") }'
}

# _dcb_resume_not_integrated REF: print REF, then ^<integration ref> for each integration ref
# (input for rev-list --stdin).
_dcb_resume_not_integrated() {
  printf '%s\n' "$1"
  printf '%s\n' "$_rs_irefs" | awk 'NF { print "^" $0 }'
}

# Count commits in a revision set except single-parent reconciliation commits that touched
# only the panel. Those commits leave the unit's last checkpoint and pending work unchanged.
_dcb_resume_work_count() (
  _rc_total=$(printf '%s\n' "$1" | dcb_git rev-list --count --stdin) || return 1
  [ "$_rc_total" -gt 0 ] || { printf '0\n'; return 0; }
  _rc_candidates=$(printf '%s\n' "$1" | dcb_git rev-list --min-parents=1 --max-parents=1 \
    --fixed-strings --grep='docs(ai): reconcile record' --stdin) || return 1
  _rc_panel_only='docs(ai): reconcile record

docs/ai/STATUS.md'
  while IFS= read -r _rc_sha; do
    [ -n "$_rc_sha" ] || continue
    _rc_commit=$(dcb_git show --format=%s --name-only --no-renames --no-ext-diff --no-textconv "$_rc_sha" --) ||
      return 1
    if [ "$_rc_commit" = "$_rc_panel_only" ]; then _rc_total=$((_rc_total - 1)); fi
  done << EOF_COMMITS
$_rc_candidates
EOF_COMMITS
  printf '%s\n' "$_rc_total"
)

# _dcb_resume_unit NAME: print the unit record "<group><US><last_date><US><branch><US><ref><US>
# <file><US><file_state><US><next><US><merged><US><state><US><checkpoint><US><behind><US>
# <in_panel><US><panel_state><US><current>" (group 1 for done, else 0). Dies on a Git failure.
_dcb_resume_unit() {
  _u_name=$1
  _u_current=no
  [ -n "$_rs_branch" ] && [ "$_u_name" = "$_rs_branch" ] && _u_current=yes
  _u_refs=$(_dcb_resume_refs_for "$_u_name") || dcb_die "$_rs_op: cannot list refs"
  _u_refname=${_u_refs%%"$_rs_nl"*}
  case $_u_refname in
    refs/heads/*) _u_ref=local ;;
    refs/remotes/*) _u_ref=remote ;;
    *) _u_ref=none ;;
  esac
  _u_slug=$(dcb_slug "$_u_name") || dcb_die "$_rs_op: cannot compute a slug"
  _u_path="docs/ai/work/$_u_slug.md"
  _dcb_resume_require_record_path "$_u_path"

  # The state file: the current branch's from the working tree (the latest record) when it is
  # a regular file; otherwise from the unit's ref.
  _u_file=no
  _u_text=
  if [ "$_u_current" = yes ] && [ -f "$_rs_root/$_u_path" ] && [ ! -L "$_rs_root/$_u_path" ]; then
    _u_file=yes
    _u_text=$(_dcb_resume_file_text "$_rs_root/$_u_path" 65536) ||
      dcb_die "$_rs_op: cannot read the state file"
  elif [ "$_u_ref" != none ]; then
    _u_blob=$(_dcb_resume_blob "$_u_refname" "$_u_path") || dcb_die "$_rs_op: cannot read a tree"
    if [ -n "$_u_blob" ]; then
      _u_file=yes
      _u_text=$(_dcb_resume_blob_text "$_u_blob") ||
        dcb_die "$_rs_op: cannot read the state file"
    fi
  fi
  _u_parsed=$(printf '%s' "${_u_text%.}" | _dcb_resume_parse) ||
    dcb_die "$_rs_op: cannot parse the state file"
  _u_file_state=${_u_parsed%%"$_rs_us"*}
  _u_next=${_u_parsed#*"$_rs_us"}

  # Merged: the state file is in the tree of an integration ref, and the unit has no ref or
  # its tip is an ancestor of that integration ref.
  _u_merged=no
  while IFS= read -r _u_iref; do
    [ -n "$_u_iref" ] || continue
    _u_iblob=$(_dcb_resume_blob "$_u_iref" "$_u_path") || dcb_die "$_rs_op: cannot read a tree"
    [ -n "$_u_iblob" ] || continue
    if [ "$_u_ref" = none ]; then
      _u_merged=yes
      break
    fi
    _u_rc=0
    dcb_git merge-base --is-ancestor "$_u_refname" "$_u_iref" || _u_rc=$?
    case $_u_rc in
      0)
        _u_merged=yes
        break
        ;;
      1) ;;
      *) dcb_die "$_rs_op: cannot compare commits" ;;
    esac
  done << EOF_IREFS
$_rs_irefs
EOF_IREFS

  if [ "$_u_merged" = yes ]; then
    _u_state="done"
  elif [ "$_u_ref" = none ]; then
    _u_state=abandoned
  else
    case $_u_file_state in
      in-progress | awaiting-approval | paused) _u_state=$_u_file_state ;;
      *) _u_state=in-progress ;;
    esac
  fi

  _u_checkpoint=
  _u_behind=0
  _u_date=
  if [ "$_u_ref" != none ]; then
    _u_checkpoint=$(dcb_git log -1 --format=%H "$_u_refname" -- "$_u_path") ||
      dcb_die "$_rs_op: cannot read the history"
    if [ -n "$_u_checkpoint" ]; then
      _u_revs=$_u_checkpoint..$_u_refname
    else
      # No checkpoint: the commits of the unit that no integration ref has.
      _u_revs=$(_dcb_resume_not_integrated "$_u_refname") || dcb_die "$_rs_op: cannot list revisions"
    fi
    _u_behind=$(_dcb_resume_work_count "$_u_revs") || dcb_die "$_rs_op: cannot count commits"
    _u_date=$(dcb_git log -1 --format=%cd --date=short "$_u_refname" --) ||
      dcb_die "$_rs_op: cannot read the history"
  elif [ -n "$_rs_irefs" ]; then
    _u_date=$(printf '%s\n' "$_rs_irefs" | dcb_git log -1 --format=%cd --date=short --stdin -- "$_u_path") ||
      dcb_die "$_rs_op: cannot read the history"
  fi

  _u_in_panel=no
  _u_panel_state=
  _u_row=$(printf '%s\n' "$_rs_panel" | DCB_RS_NAME="$_u_name" awk -F "$_rs_us" '
    $1 == ENVIRON["DCB_RS_NAME"] { print "yes" FS $2; exit }')
  if [ -n "$_u_row" ]; then
    _u_in_panel=yes
    _u_panel_state=${_u_row#*"$_rs_us"}
  fi

  _u_group=0
  [ "$_u_state" != "done" ] || _u_group=1
  printf '%s' "$_u_group$_rs_us$_u_date$_rs_us$_u_name$_rs_us$_u_ref$_rs_us$_u_file"
  printf '%s' "$_rs_us$_u_file_state$_rs_us$_u_next$_rs_us$_u_merged$_rs_us$_u_state"
  printf '%s\n' "$_rs_us$_u_checkpoint$_rs_us$_u_behind$_rs_us$_u_in_panel$_rs_us$_u_panel_state$_rs_us$_u_current"
}

# dcb_resume_scan ROOT: see the top of this file. Runs in a subshell: it sets nothing in the
# caller, and dcb_die ends only the scan (status 1).
dcb_resume_scan() (
  LC_ALL=C
  export LC_ALL
  _rs_op=resume
  [ "$#" -eq 1 ] || dcb_die "$_rs_op: usage: dcb_resume_scan ROOT"
  _rs_nl='
'
  _rs_tab=$(printf '\t')
  _rs_us=$(printf '\037')

  # 1. ROOT is the repository top level (checked before the layer, which is read under it).
  dcb_git_use_worktree_environment
  _rs_root=$(dcb_physical_dir "$1") || dcb_die "$_rs_op: root must be a directory"
  dcb_git_has_worktree_marker "$_rs_root" || dcb_die "$_rs_op: root must be the repository top level"
  _rs_top=$(dcb_repo_root "$_rs_root") || exit 1
  [ "$_rs_top" = "$_rs_root" ] || dcb_die "$_rs_op: root must be the repository top level"

  # 2. The docs/ai layer exists and none of its paths is a symlink.
  for _rs_p in docs docs/ai docs/ai/policy.conf docs/ai/STATUS.md docs/ai/work; do
    if [ -L "$_rs_root/$_rs_p" ]; then
      dcb_log error "$_rs_op: $_rs_p is a symlink: run dcb-ai-setup"
      return 3
    fi
  done
  if [ ! -f "$_rs_root/docs/ai/policy.conf" ] || [ ! -f "$_rs_root/docs/ai/STATUS.md" ] ||
    [ ! -d "$_rs_root/docs/ai/work" ]; then
    dcb_log error "$_rs_op: no docs/ai record: run dcb-ai-setup"
    return 3
  fi

  # 3. A valid policy (dies otherwise); 4. no Git operation in progress.
  _rs_policy="$_rs_root/docs/ai/policy.conf"
  dcb_git_setup "$_rs_op" "$_rs_policy" "$_rs_root"
  _rs_language=$(dcb_policy_get "$_rs_policy" language) || dcb_die "$_rs_op: cannot read the language"
  _rs_secret_paths=$(dcb_policy_list "$_rs_policy" secret_path) || dcb_die "$_rs_op: cannot read secret paths"
  if ! dcb_git_no_operation; then
    return 4
  fi
  # git status must not refresh and rewrite the index.
  GIT_OPTIONAL_LOCKS=0
  export GIT_OPTIONAL_LOCKS

  # Current position.
  _rs_branch=
  _rs_rc=0
  _rs_head=$(dcb_git symbolic-ref --quiet --no-recurse HEAD) || _rs_rc=$?
  case $_rs_rc in
    0) case $_rs_head in refs/heads/?*) _rs_branch=${_rs_head#refs/heads/} ;; esac ;;
    1) ;;
    *) dcb_die "$_rs_op: cannot read HEAD" ;;
  esac
  if [ -z "$_rs_branch" ]; then
    _rs_role=detached
  else
    _rs_role=
    _rs_fold=$(dcb_git_fold "$_rs_branch") || dcb_die "$_rs_op: cannot compare branch names"
    _rs_int_fold=$(dcb_git_fold "$DCB_GIT_INTEGRATION") || dcb_die "$_rs_op: cannot compare branch names"
    _rs_prot_fold=$(dcb_git_fold "$DCB_GIT_PROTECTED") || dcb_die "$_rs_op: cannot compare branch names"
    if [ "$_rs_fold" = "$_rs_int_fold" ]; then
      _rs_role=integration
    else
      while IFS= read -r _rs_p; do
        [ "$_rs_fold" != "$_rs_p" ] || _rs_role=protected
      done << EOF_PROTECTED
$_rs_prot_fold
EOF_PROTECTED
    fi
    if [ -z "$_rs_role" ]; then
      if dcb_resume_is_unit "$_rs_branch"; then _rs_role=unit; else _rs_role=other; fi
    fi
  fi

  _rs_state_path=
  if [ -n "$_rs_branch" ]; then
    _rs_state_path="docs/ai/work/$(dcb_slug "$_rs_branch").md" || dcb_die "$_rs_op: cannot compute a slug"
  fi
  if [ "$_rs_role" = unit ] && [ -L "$_rs_root/$_rs_state_path" ]; then
    dcb_log error "$_rs_op: current unit's state file is a symlink"
    return 3
  fi
  if [ "$_rs_role" = unit ]; then
    dcb_git_branch_commit "$_rs_branch" > /dev/null ||
      dcb_die "$_rs_op: current unit branch must point directly to a commit"
  fi

  # Refs, integration refs and panel rows.
  _rs_refs=$(dcb_git for-each-ref --format='%(refname)' refs/heads refs/remotes) ||
    dcb_die "$_rs_op: cannot list refs"
  _rs_irefs=$(_dcb_resume_refs_for "$DCB_GIT_INTEGRATION") || dcb_die "$_rs_op: cannot list refs"
  _dcb_resume_require_record_path docs/ai/STATUS.md
  _rs_panel_text=$(_dcb_resume_file_text "$_rs_root/docs/ai/STATUS.md" 65537) ||
    dcb_die "$_rs_op: cannot read STATUS.md"
  [ "${#_rs_panel_text}" -le 65537 ] || dcb_die "$_rs_op: STATUS.md is larger than 64 KiB"
  case $_rs_panel_text in
    *"$_rs_us"*) dcb_die "$_rs_op: STATUS.md contains unsupported control bytes" ;;
  esac
  _rs_panel=$(printf '%s' "${_rs_panel_text%.}" | _dcb_resume_panel) ||
    dcb_die "$_rs_op: cannot parse STATUS.md"

  # Units: local unit-named branches with a state file, panel branches, the current unit.
  _rs_units=
  _rs_unrecorded_list=
  while IFS= read -r _rs_ref; do
    case $_rs_ref in refs/heads/*) ;; *) continue ;; esac
    _rs_name=${_rs_ref#refs/heads/}
    dcb_resume_is_unit "$_rs_name" || continue
    [ "$_rs_name" != "$_rs_branch" ] || continue
    _rs_slug=$(dcb_slug "$_rs_name") || dcb_die "$_rs_op: cannot compute a slug"
    _rs_blob=$(_dcb_resume_blob "$_rs_ref" "docs/ai/work/$_rs_slug.md") || dcb_die "$_rs_op: cannot read a tree"
    if [ -n "$_rs_blob" ]; then
      _rs_units="$_rs_units$_rs_name$_rs_nl"
    else
      _rs_unrecorded_list="$_rs_unrecorded_list$_rs_name$_rs_nl"
    fi
  done << EOF_REFS
$_rs_refs
EOF_REFS
  _rs_panel_names=$(printf '%s\n' "$_rs_panel" | awk -F "$_rs_us" 'NF { print $1 }')
  _rs_units="$_rs_units$_rs_panel_names$_rs_nl"
  [ "$_rs_role" != unit ] || _rs_units="$_rs_units$_rs_branch$_rs_nl"
  _rs_units=$(printf '%s' "$_rs_units" | awk 'NF && !seen[$0]++')
  # Unrecorded: unit-named local branches without a state file that are not units otherwise
  # (a panel row makes a branch a unit).
  _rs_unrecorded=$(printf '%s' "$_rs_unrecorded_list" | DCB_RS_UNITS="$_rs_units" awk '
    BEGIN { n = split(ENVIRON["DCB_RS_UNITS"], u, "\n"); for (i = 1; i <= n; i++) unit[u[i]] = 1 }
    NF && !($0 in unit) { c++ }
    END { print c + 0 }')

  _rs_records=
  while IFS= read -r _rs_name; do
    [ -n "$_rs_name" ] || continue
    _rs_rec=$(_dcb_resume_unit "$_rs_name") || exit 1
    _rs_records="$_rs_records$_rs_rec$_rs_nl"
  done << EOF_UNITS
$_rs_units
EOF_UNITS
  _rs_count=0
  if [ -n "$_rs_records" ]; then
    _rs_records=$(printf '%s' "$_rs_records" | LC_ALL=C sort -t "$_rs_us" -k1,1 -k2,2r -k3,3) ||
      dcb_die "$_rs_op: cannot sort units"
    _rs_count=$(printf '%s\n' "$_rs_records" | awk 'END { print NR }')
  fi

  # Working tree: -z keeps names exact; NUL becomes a line break and a line break "?". The
  # exit status of git status follows its output after a NUL, so the pipeline cannot hide it.
  _rs_raw=$({
    dcb_git status --porcelain=v1 -z --no-renames --untracked-files=normal
    printf '\000%s' "$?"
  } | LC_ALL=C tr '\000\n' '\n?')
  [ "${_rs_raw##*"$_rs_nl"}" = 0 ] || dcb_die "$_rs_op: cannot read the working tree status"
  _rs_wt=$(printf '%s\n' "${_rs_raw%"$_rs_nl"*}" | awk -v us="$_rs_us" '
    length($0) < 4 { next }
    {
      x = substr($0, 1, 1); y = substr($0, 2, 1); p = substr($0, 4)
      if (x == "?") { u = u "untracked" us p "\n"; next }
      if (x == "!") next
      if (x != " ") s = s "staged" us p "\n"
      if (y != " ") c = c "changed" us p "\n"
    }
    END { printf "%s%s%s", s, c, u }')
  _rs_tree=clean
  [ -z "$_rs_wt" ] || _rs_tree=dirty
  # Record dirty: STATUS.md or the current branch's state file is staged, changed or untracked
  # (an untracked record has no Git copy). An untracked directory ("dir/") that holds one counts.
  _rs_record_dirty=$(printf '%s\n' "$_rs_wt" | DCB_RS_STATE="$_rs_state_path" awk -F "$_rs_us" '
    function hit(p, t) {
      if (t == "") return 0
      if (p == t) return 1
      return $1 == "untracked" && substr(p, length(p), 1) == "/" && index(t, p) == 1
    }
    NF >= 2 && (hit($2, "docs/ai/STATUS.md") || hit($2, ENVIRON["DCB_RS_STATE"])) { d = 1 }
    END { print (d ? "yes" : "no") }')

  # Output.
  dcb_kv root "$_rs_root"
  dcb_kv branch "$_rs_branch"
  dcb_kv role "$_rs_role"
  dcb_kv integration "$DCB_GIT_INTEGRATION"
  dcb_kv language "$_rs_language"
  dcb_kv tree "$_rs_tree"
  if [ -n "$_rs_wt" ]; then
    while IFS="$_rs_us" read -r _rs_k _rs_v; do
      dcb_kv "$_rs_k" "$_rs_v"
    done << EOF_WT
$_rs_wt
EOF_WT
  fi
  dcb_kv record_dirty "$_rs_record_dirty"
  dcb_kv unrecorded "$_rs_unrecorded"
  dcb_kv units "$_rs_count"
  [ "$_rs_count" -gt 0 ] || return 0
  _rs_i=0
  while IFS="$_rs_us" read -r _rs_group _rs_date _rs_name _rs_ref _rs_file _rs_fstate _rs_next \
    _rs_merged _rs_state _rs_check _rs_behind _rs_inpanel _rs_pstate _rs_current; do
    _rs_i=$((_rs_i + 1))
    : "$_rs_group"
    dcb_kv "unit.$_rs_i.branch" "$_rs_name"
    dcb_kv "unit.$_rs_i.ref" "$_rs_ref"
    dcb_kv "unit.$_rs_i.file" "$_rs_file"
    dcb_kv "unit.$_rs_i.file_state" "$_rs_fstate"
    dcb_kv "unit.$_rs_i.next" "$_rs_next"
    dcb_kv "unit.$_rs_i.merged" "$_rs_merged"
    dcb_kv "unit.$_rs_i.state" "$_rs_state"
    dcb_kv "unit.$_rs_i.checkpoint" "$_rs_check"
    dcb_kv "unit.$_rs_i.behind" "$_rs_behind"
    dcb_kv "unit.$_rs_i.last_date" "$_rs_date"
    dcb_kv "unit.$_rs_i.in_panel" "$_rs_inpanel"
    dcb_kv "unit.$_rs_i.panel_state" "$_rs_pstate"
    dcb_kv "unit.$_rs_i.current" "$_rs_current"
  done << EOF_RECORDS
$_rs_records
EOF_RECORDS
)

# _dcb_resume_unit_fields: read the scan output on stdin; print one line per unit, in scan
# order: "<branch><US><state><US><last_date><US><next><US><in_panel><US><current>".
_dcb_resume_unit_fields() {
  LC_ALL=C awk '
    BEGIN { us = sprintf("%c", 31); n = 0 }
    {
      eq = index($0, "=")
      if (eq == 0) next
      k = substr($0, 1, eq - 1)
      v = substr($0, eq + 1)
      if (k == "units") { n = v + 0; next }
      if (k !~ /^unit\.[0-9]+\.[a-z_]+$/) next
      rest = substr(k, 6)
      dot = index(rest, ".")
      val[substr(rest, 1, dot - 1) + 0, substr(rest, dot + 1)] = v
    }
    END {
      for (i = 1; i <= n; i++)
        print val[i, "branch"] us val[i, "state"] us val[i, "last_date"] us val[i, "next"] \
          us val[i, "in_panel"] us val[i, "current"]
    }'
}

# dcb_resume_panel_rows [TODAY]: read the scan output on stdin; print the panel rows, one per unit
# whose state is not abandoned, in scan order:
#   | <branch> | <state> | <last_date> | <next> | docs/ai/work/<slug>.md |
# every cell through dcb_md_escape. Status 1 on failure. A done unit has no next step: its cell is
# "-", because the one in its state file was written before the merge.
# TODAY is for rows about to be committed on the current unit: that commit becomes the unit's last
# one, so its row gets TODAY as the date and its place in the order. With the old date, the commit
# itself would make the panel stale and the next run would commit again.
dcb_resume_panel_rows() {
  _pr_us=$(printf '\037')
  _pr_fields=$(_dcb_resume_unit_fields) || return 1
  [ -n "$_pr_fields" ] || return 0
  if [ -n "${1:-}" ]; then
    # Same order as the scan: not done first, then the newest date, then the name.
    _pr_fields=$(printf '%s\n' "$_pr_fields" | DCB_PR_TODAY="$1" LC_ALL=C awk -F "$_pr_us" -v OFS="$_pr_us" '
      $6 == "yes" { $3 = ENVIRON["DCB_PR_TODAY"] }
      { print ($2 == "done" ? 1 : 0), $0 }' |
      LC_ALL=C sort -t "$_pr_us" -k1,1 -k4,4r -k2,2 | LC_ALL=C cut -d "$_pr_us" -f 2-) || return 1
    [ -n "$_pr_fields" ] || return 1
  fi
  while IFS="$_pr_us" read -r _pr_branch _pr_state _pr_date _pr_next _pr_rest; do
    : "$_pr_rest"
    [ "$_pr_state" != abandoned ] || continue
    [ "$_pr_state" != "done" ] || _pr_next=-
    _pr_slug=$(dcb_slug "$_pr_branch") || return 1
    _pr_c1=$(dcb_md_escape "$_pr_branch") || return 1
    _pr_c2=$(dcb_md_escape "$_pr_state") || return 1
    _pr_c3=$(dcb_md_escape "$_pr_date") || return 1
    _pr_c4=$(dcb_md_escape "$_pr_next") || return 1
    _pr_c5=$(dcb_md_escape "docs/ai/work/$_pr_slug.md") || return 1
    printf '| %s | %s | %s | %s | %s |\n' "$_pr_c1" "$_pr_c2" "$_pr_c3" "$_pr_c4" "$_pr_c5"
  done << EOF_FIELDS
$_pr_fields
EOF_FIELDS
}

# dcb_resume_panel_write FILE ROWS TODAY AGENT: print on stdout the panel FILE with the rows of
# its first table (header row, separator row, then the lines that start with "|") replaced by
# the lines of the file ROWS. Every other line is kept byte for byte (NUL bytes dropped), except
# the "Updated" line: the first non-blank line after the "# " title, before the table, that
# matches "<label>: <YYYY-MM-DD or the literal YYYY-MM-DD> · <label>: ", which gets TODAY and
# AGENT (labels kept). New rows end in CRLF when the first line of FILE does. FILE is read
# through head -c 65536; a larger FILE is refused (status 1) rather than truncated.
# Status: 0 the rows differ (new file printed); 10 the rows are equal as data (cells trimmed
# and unescaped), nothing printed; 11 no table; 1 failure.
dcb_resume_panel_write() {
  [ "$#" -eq 4 ] || return 1
  _pw_size=$(head -c 65537 < "$1" | wc -c) || return 1
  if [ "$_pw_size" -gt 65536 ]; then
    dcb_log error "resume: STATUS.md is larger than 64 KiB: not rewritten"
    return 1
  fi
  _pw_last=$(head -c 65536 < "$1" | tail -c 1 | od -An -tu1 | tr -d ' ') || return 1
  _pw_final_nl=0
  [ "$_pw_last" != 10 ] || _pw_final_nl=1
  _pw_rc=0
  # Git for Windows awk can strip CR on input. Carry it as US through rendering and
  # restore it before writing. The scan already rejects US in the source panel.
  head -c 65536 < "$1" | LC_ALL=C tr -d '\000' | LC_ALL=C tr '\015' '\037' |
    DCB_PW_ROWS="$2" DCB_PW_TODAY="$3" DCB_PW_AGENT="$4" LC_ALL=C awk -v BINMODE=3 -v final_nl="$_pw_final_nl" '
    function trim(s) {
      gsub(/[[:cntrl:]]/, "", s)
      sub(/^[ \t]+/, "", s)
      sub(/[ \t]+$/, "", s)
      return s
    }
    function unescape(s,   out, i, c, d) {
      out = ""
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        d = substr(s, i + 1, 1)
        if (c == "\\" && d != "" && index(punct, d) > 0) { out = out d; i++ }
        else out = out c
      }
      return out
    }
    # cell RAW: the data of one cell: trimmed, without a surrounding code span or else without
    # its backslash escapes.
    function cell(s) {
      s = trim(s)
      if (length(s) >= 2 && substr(s, 1, 1) == "`" && substr(s, length(s), 1) == "`") {
        s = substr(s, 2, length(s) - 2)
        gsub(/\\\|/, "|", s)
        return trim(s)
      }
      return unescape(s)
    }
    # norm ROW: "<count>:<cell><US><cell>..." for a row (CR removed); cells split on "|" but
    # not on "\|", as the scan reads them.
    function norm(s,   i, c, n, raw, out) {
      if (substr(s, 1, 1) == "|") s = substr(s, 2)
      n = 0; raw = ""; out = ""
      for (i = 1; i <= length(s); i++) {
        c = substr(s, i, 1)
        if (c == "\\" && substr(s, i + 1, 1) == "|") { raw = raw "\\|"; i++; continue }
        if (c == "|") { out = out (n++ ? us : "") cell(raw); raw = ""; continue }
        raw = raw c
      }
      if (trim(raw) != "") out = out (n++ ? us : "") cell(raw)
      return n ":" out
    }
    function updated(s,   p, label1, rest, label2) {
      p = index(s, ": ")
      label1 = substr(s, 1, p - 1)
      rest = substr(s, p + 2 + 10 + 2 + length(dot))
      label2 = substr(rest, 1, index(rest, ": ") - 1)
      return label1 ": " today " " dot " " label2 ": " agent
    }
    function keep(s) { buf = buf s "\n"; last_kept = 1 }
    function emit_rows(   i) {
      for (i = 1; i <= nnew; i++) buf = buf new[i] (crlf ? "\r" : "") "\n"
      last_kept = 0
    }
    BEGIN {
      us = sprintf("%c", 31)
      punct = "!\"#$%&\047()*+,-./:;<=>?@[\\]^_`{|}~"
      dot = "\302\267"
      today = ENVIRON["DCB_PW_TODAY"]
      agent = ENVIRON["DCB_PW_AGENT"]
      rows = ENVIRON["DCB_PW_ROWS"]
      d = "[0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]"
      upd_re = "^[^:|]+: (" d "|YYYY-MM-DD) " dot " [^:|]+: "
      sep_re = "^\\|[ \t]*:?-+:?[ \t]*(\\|[ \t]*:?-+:?[ \t]*)*\\|?[ \t]*$"
      err = 0; nnew = 0; nold = 0; state = 0; crlf = 0; buf = ""; last_kept = 0
      title = 0; upd_done = 0; prevbar = 0
      while ((r = (getline line < rows)) > 0) { new[++nnew] = line; newn[nnew] = norm(line) }
      if (r < 0) { err = 1; exit 1 }
      close(rows)
    }
    {
      line = $0
      cr = ""
      if (sub(us "$", "", line)) cr = "\r"
      if (NR == 1 && cr != "") crlf = 1
      if (state == 1) {
        if (substr(line, 1, 1) == "|") { old[++nold] = norm(line); next }
        emit_rows()
        state = 2
      }
      if (state == 0) {
        if (prevbar && line ~ sep_re) { keep($0); state = 1; next }
        prevbar = (substr(line, 1, 1) == "|")
        if (!title) {
          if (line ~ /^# /) title = 1
        } else if (!upd_done && line ~ upd_re) {
          upd_done = 1
          buf = buf updated(line) cr "\n"
          last_kept = 0
          next
        }
      }
      keep($0)
    }
    END {
      if (err) exit 1
      if (state == 0) exit 11
      if (state == 1) emit_rows()
      same = (nold == nnew)
      for (i = 1; same && i <= nnew; i++) if (old[i] != newn[i]) same = 0
      if (same) exit 10
      if (!final_nl && (last_kept || nnew)) {
        ending = (!last_kept && crlf) ? 2 : 1
        buf = substr(buf, 1, length(buf) - ending)
      }
      gsub(us, "\r", buf)
      printf "%s", buf
    }' || _pw_rc=$?
  return "$_pw_rc"
}
