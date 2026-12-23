# shellcheck shell=sh
# dcb-decide scan: position, policy, existing decisions and questions, next numbers.
# POSIX sh. Load common.sh, policy.sh and git-ops.sh first.
#
# dcb_decide_scan ROOT prints one key=value line per fact (values through dcb_kv).
# Exit: 0 done; 1 invalid root or policy, or a Git failure (dies); 3 the docs/ai layer is not
# set up (or one of its paths is a symlink, or a record is larger than 64 KiB); 4 a Git
# operation is in progress. Nothing is printed on stdout unless the scan succeeds.
#
# Records are data. File names reach Git only as paths under docs/ai/. Record files are read
# through head -c 65536.

dcb_decide_is_unit() {
  case $1 in
    feat/?* | fix/?* | chore/?* | docs/?* | refactor/?* | test/?*) return 0 ;;
  esac
  return 1
}

# _dcb_decide_size FILE: print the byte size, or 65537 when larger than 64 KiB.
_dcb_decide_size() {
  head -c 65537 < "$1" | wc -c | tr -d ' '
}

# _dcb_decide_text FILE: print FILE with CR dropped, at most 64 KiB.
_dcb_decide_text() {
  head -c 65536 < "$1" | tr -d '\r'
}

# _dcb_decide_title TEXT: title from the first line of a record.
_dcb_decide_title() {
  printf '%s\n' "$1" | awk 'NR == 1 {
    sub(/^# /, "")
    sub(/^D-[0-9][0-9][0-9][0-9]: /, "")
    sub(/^Q-[0-9][0-9][0-9][0-9]: /, "")
    print
    exit
  }'
}

# _dcb_decide_field TEXT N: value of the Nth "- Field: value" line after the title.
_dcb_decide_field() {
  printf '%s\n' "$1" | awk -v n="$2" '
    NR == 1 { next }
    /^- / {
      i++
      if (i == n) {
        sub(/^- [^:]*: /, "")
        print
        exit
      }
    }
  '
}

# _dcb_decide_index_state FILE: print ok, no-table or missing.
_dcb_decide_index_state() {
  if [ ! -e "$1" ]; then
    printf 'missing\n'
    return 0
  fi
  [ -f "$1" ] && [ ! -L "$1" ] || {
    printf 'no-table\n'
    return 0
  }
  _dcb_decide_text "$1" | awk '
    function cells(line,    n, i, c, prev) {
      n = 0
      prev = ""
      for (i = 1; i <= length(line); i++) {
        c = substr(line, i, 1)
        if (c == "|" && prev != "\\") n++
        prev = c
      }
      return n - 1
    }
    /^\|/ {
      if (!header) { header = 1; next }
      if (!sep) {
        if ($0 ~ /^\|[-:| ]+\|$/) { sep = 1; next }
        bad = 1
        exit
      }
      if (cells($0) != 4) { bad = 1; exit }
      next
    }
    header && sep { exit }
    END {
      if (header && sep && !bad) print "ok"
      else print "no-table"
    }
  '
}

# _dcb_decide_collect_names ROOT REL KIND: print "KIND NNNN RELPATH" for each NNNN-*.md.
_dcb_decide_collect_names() {
  _cn_root=$1
  _cn_rel=$2
  _cn_kind=$3
  _cn_dir="$_cn_root/$_cn_rel"
  [ -d "$_cn_dir" ] || return 0
  for _cn_f in "$_cn_dir"/[0-9][0-9][0-9][0-9]-*.md; do
    [ -f "$_cn_f" ] || continue
    [ ! -L "$_cn_f" ] || continue
    _cn_base=${_cn_f##*/}
    _cn_n=${_cn_base%%-*}
    printf '%s %s %s/%s\n' "$_cn_kind" "$_cn_n" "$_cn_rel" "$_cn_base"
  done
}

# _dcb_decide_ref_names REF KIND PREFIX: print names from a Git tree.
_dcb_decide_ref_names() {
  _rn_ref=$1
  _rn_kind=$2
  _rn_prefix=$3
  dcb_git ls-tree -r --name-only "$_rn_ref" -- "$_rn_prefix" 2> /dev/null |
    while IFS= read -r _rn_path; do
      _rn_base=${_rn_path##*/}
      case $_rn_base in
        [0-9][0-9][0-9][0-9]-*.md)
          _rn_n=${_rn_base%%-*}
          printf '%s %s %s\n' "$_rn_kind" "$_rn_n" "$_rn_path"
          ;;
      esac
    done
}

# _dcb_decide_next FILE: highest NNNN in the second field, plus one, four digits.
_dcb_decide_next() {
  awk '
    { n = $2 + 0; if (n > max) max = n }
    END {
      max++
      printf "%04d\n", max
    }
  ' "$1"
}

dcb_decide_scan() (
  LC_ALL=C
  export LC_ALL
  _ds_op=decide
  [ "$#" -eq 1 ] || dcb_die "$_ds_op: usage: dcb_decide_scan ROOT"
  _ds_nl='
'

  dcb_git_use_worktree_environment
  _ds_root=$(dcb_physical_dir "$1") || dcb_die "$_ds_op: root must be a directory"
  dcb_git_has_worktree_marker "$_ds_root" || dcb_die "$_ds_op: root must be the repository top level"
  _ds_top=$(dcb_repo_root "$_ds_root") || exit 1
  [ "$_ds_top" = "$_ds_root" ] || dcb_die "$_ds_op: root must be the repository top level"

  for _ds_p in docs docs/ai docs/ai/policy.conf docs/ai/STATUS.md docs/ai/work \
    docs/ai/decisions docs/ai/questions docs/ai/decisions/README.md \
    docs/ai/questions/README.md docs/ai/decisions/_template.md \
    docs/ai/questions/_template.md; do
    if [ -L "$_ds_root/$_ds_p" ]; then
      dcb_log error "$_ds_op: $_ds_p is a symlink: run dcb-ai-setup"
      return 3
    fi
  done
  if [ ! -f "$_ds_root/docs/ai/policy.conf" ] || [ ! -f "$_ds_root/docs/ai/STATUS.md" ] ||
    [ ! -d "$_ds_root/docs/ai/work" ] || [ ! -d "$_ds_root/docs/ai/decisions" ] ||
    [ ! -d "$_ds_root/docs/ai/questions" ]; then
    dcb_log error "$_ds_op: no docs/ai record: run dcb-ai-setup"
    return 3
  fi

  for _ds_dir in docs/ai/decisions docs/ai/questions; do
    for _ds_f in "$_ds_root/$_ds_dir"/*; do
      [ -e "$_ds_f" ] || continue
      if [ -L "$_ds_f" ]; then
        dcb_log error "$_ds_op: ${_ds_f#"$_ds_root"/} is a symlink"
        return 3
      fi
      if [ -f "$_ds_f" ]; then
        _ds_sz=$(_dcb_decide_size "$_ds_f") || dcb_die "$_ds_op: cannot read a record"
        if [ "$_ds_sz" -gt 65536 ]; then
          dcb_log error "$_ds_op: a record is larger than 64 KiB"
          return 3
        fi
      fi
    done
  done

  _ds_policy="$_ds_root/docs/ai/policy.conf"
  dcb_git_setup "$_ds_op" "$_ds_policy" "$_ds_root"
  _ds_language=$(dcb_policy_get "$_ds_policy" language) || dcb_die "$_ds_op: cannot read the language"
  _ds_team=$(dcb_policy_get "$_ds_policy" team) || dcb_die "$_ds_op: cannot read the team"
  _ds_owner=$(dcb_policy_get "$_ds_policy" owner) || dcb_die "$_ds_op: cannot read the owner"
  if ! dcb_git_no_operation; then
    return 4
  fi
  GIT_OPTIONAL_LOCKS=0
  export GIT_OPTIONAL_LOCKS

  _ds_branch=
  _ds_rc=0
  _ds_head=$(dcb_git symbolic-ref --quiet --no-recurse HEAD) || _ds_rc=$?
  case $_ds_rc in
    0) case $_ds_head in refs/heads/?*) _ds_branch=${_ds_head#refs/heads/} ;; esac ;;
    1) ;;
    *) dcb_die "$_ds_op: cannot read HEAD" ;;
  esac
  if [ -z "$_ds_branch" ]; then
    _ds_role=detached
  else
    _ds_role=
    _ds_fold=$(dcb_git_fold "$_ds_branch") || dcb_die "$_ds_op: cannot compare branch names"
    _ds_int_fold=$(dcb_git_fold "$DCB_GIT_INTEGRATION") || dcb_die "$_ds_op: cannot compare branch names"
    _ds_prot_fold=$(dcb_git_fold "$DCB_GIT_PROTECTED") || dcb_die "$_ds_op: cannot compare branch names"
    if [ "$_ds_fold" = "$_ds_int_fold" ]; then
      _ds_role=integration
    else
      while IFS= read -r _ds_p; do
        [ "$_ds_fold" != "$_ds_p" ] || _ds_role=protected
      done << EOF_PROTECTED
$_ds_prot_fold
EOF_PROTECTED
    fi
    if [ -z "$_ds_role" ]; then
      if dcb_decide_is_unit "$_ds_branch"; then _ds_role=unit; else _ds_role=other; fi
    fi
  fi

  _ds_merged=no
  if [ "$_ds_role" = unit ]; then
    _ds_slug=$(dcb_slug "$_ds_branch") || dcb_die "$_ds_op: cannot compute a slug"
    _ds_state="docs/ai/work/$_ds_slug.md"
    _ds_tip=$(dcb_git rev-parse --verify HEAD) || dcb_die "$_ds_op: cannot read HEAD"
    _ds_irefs=$(dcb_git for-each-ref --format='%(refname)' "refs/heads/$DCB_GIT_INTEGRATION" "refs/remotes/*/$DCB_GIT_INTEGRATION") ||
      dcb_die "$_ds_op: cannot list integration refs"
    while IFS= read -r _ds_iref; do
      [ -n "$_ds_iref" ] || continue
      _ds_blob=$(dcb_git ls-tree -- "$_ds_iref" "$_ds_state") || continue
      case $_ds_blob in *' blob '*) ;; *) continue ;; esac
      if dcb_git merge-base --is-ancestor "$_ds_tip" "$_ds_iref"; then
        _ds_merged=yes
        break
      fi
    done << EOF_IREFS
$_ds_irefs
EOF_IREFS
  fi

  if [ -n "$(dcb_git status --porcelain=v1 --untracked-files=normal)" ]; then
    _ds_tree=dirty
  else
    _ds_tree=clean
  fi

  _ds_tmp=$(dcb_tmpdir) || dcb_die "$_ds_op: cannot create a temporary directory"
  trap 'rm -rf "$_ds_tmp"' EXIT
  : > "$_ds_tmp/dec"
  : > "$_ds_tmp/que"
  : > "$_ds_tmp/dupsrc"

  _dcb_decide_collect_names "$_ds_root" docs/ai/decisions decision |
    while IFS= read -r _ds_line; do
      printf '%s\n' "$_ds_line" >> "$_ds_tmp/dec"
      printf 'worktree %s\n' "$_ds_line" >> "$_ds_tmp/dupsrc"
    done
  _dcb_decide_collect_names "$_ds_root" docs/ai/questions question |
    while IFS= read -r _ds_line; do
      printf '%s\n' "$_ds_line" >> "$_ds_tmp/que"
      printf 'worktree %s\n' "$_ds_line" >> "$_ds_tmp/dupsrc"
    done

  _ds_refs=$(dcb_git for-each-ref --format='%(refname)' refs/heads refs/remotes) ||
    dcb_die "$_ds_op: cannot list refs"
  while IFS= read -r _ds_ref; do
    [ -n "$_ds_ref" ] || continue
    dcb_git rev-parse --verify --quiet "$_ds_ref^{commit}" > /dev/null || continue
    _dcb_decide_ref_names "$_ds_ref" decision docs/ai/decisions |
      while IFS= read -r _ds_line; do
        printf '%s\n' "$_ds_line" >> "$_ds_tmp/dec"
        printf '%s %s\n' "$_ds_ref" "$_ds_line" >> "$_ds_tmp/dupsrc"
      done
    _dcb_decide_ref_names "$_ds_ref" question docs/ai/questions |
      while IFS= read -r _ds_line; do
        printf '%s\n' "$_ds_line" >> "$_ds_tmp/que"
        printf '%s %s\n' "$_ds_ref" "$_ds_line" >> "$_ds_tmp/dupsrc"
      done
  done << EOF_REFS
$_ds_refs
EOF_REFS

  if [ -s "$_ds_tmp/dec" ]; then
    _ds_next_d=$(_dcb_decide_next "$_ds_tmp/dec")
  else
    _ds_next_d=0001
  fi
  if [ -s "$_ds_tmp/que" ]; then
    _ds_next_q=$(_dcb_decide_next "$_ds_tmp/que")
  else
    _ds_next_q=0001
  fi

  awk '
    {
      src = $1
      kind = $2
      n = $3
      path = $4
      key = src SUBSEP kind SUBSEP n
      if (seen[key SUBSEP path]) next
      seen[key SUBSEP path] = 1
      count[key]++
      if (count[key] == 1) first[key] = path
      else if (count[key] == 2) second[key] = path
      if (count[key] == 2) {
        dups[++nd] = kind " " n " " first[key] " " second[key]
      }
    }
    END {
      print nd + 0
      for (i = 1; i <= nd; i++) print dups[i]
    }
  ' "$_ds_tmp/dupsrc" > "$_ds_tmp/dups"
  _ds_dup_n=$(awk 'NR == 1 { print; exit }' "$_ds_tmp/dups")

  dcb_kv root "$_ds_root"
  dcb_kv branch "$_ds_branch"
  dcb_kv role "$_ds_role"
  dcb_kv merged "$_ds_merged"
  dcb_kv integration "$DCB_GIT_INTEGRATION"
  dcb_kv language "$_ds_language"
  dcb_kv team "$_ds_team"
  dcb_kv owner "$_ds_owner"
  dcb_kv tree "$_ds_tree"
  dcb_kv next_decision "$_ds_next_d"
  dcb_kv next_question "$_ds_next_q"
  dcb_kv duplicates "$_ds_dup_n"
  awk 'NR > 1 { printf "duplicate.%d=%s\n", NR - 1, $0 }' "$_ds_tmp/dups"

  _ds_i=0
  : > "$_ds_tmp/declist"
  _dcb_decide_collect_names "$_ds_root" docs/ai/decisions decision | sort > "$_ds_tmp/declist"
  _ds_dn=$(awk 'END { print NR + 0 }' "$_ds_tmp/declist")
  dcb_kv decisions "$_ds_dn"
  while IFS= read -r _ds_line; do
    [ -n "$_ds_line" ] || continue
    _ds_i=$((_ds_i + 1))
    _ds_n=$(printf '%s\n' "$_ds_line" | awk '{ print $2 }')
    _ds_rel=$(printf '%s\n' "$_ds_line" | awk '{ print $3 }')
    _ds_text=$(_dcb_decide_text "$_ds_root/$_ds_rel")
    dcb_kv "decision.$_ds_i.id" "D-$_ds_n"
    dcb_kv "decision.$_ds_i.path" "$_ds_rel"
    dcb_kv "decision.$_ds_i.title" "$(_dcb_decide_title "$_ds_text")"
    dcb_kv "decision.$_ds_i.status" "$(_dcb_decide_field "$_ds_text" 4)"
    dcb_kv "decision.$_ds_i.date" "$(_dcb_decide_field "$_ds_text" 2)"
  done < "$_ds_tmp/declist"

  _ds_i=0
  : > "$_ds_tmp/quelist"
  _dcb_decide_collect_names "$_ds_root" docs/ai/questions question | sort > "$_ds_tmp/quelist"
  _ds_qn=$(awk 'END { print NR + 0 }' "$_ds_tmp/quelist")
  dcb_kv questions "$_ds_qn"
  while IFS= read -r _ds_line; do
    [ -n "$_ds_line" ] || continue
    _ds_i=$((_ds_i + 1))
    _ds_n=$(printf '%s\n' "$_ds_line" | awk '{ print $2 }')
    _ds_rel=$(printf '%s\n' "$_ds_line" | awk '{ print $3 }')
    _ds_text=$(_dcb_decide_text "$_ds_root/$_ds_rel")
    dcb_kv "question.$_ds_i.id" "Q-$_ds_n"
    dcb_kv "question.$_ds_i.path" "$_ds_rel"
    dcb_kv "question.$_ds_i.title" "$(_dcb_decide_title "$_ds_text")"
    dcb_kv "question.$_ds_i.status" "$(_dcb_decide_field "$_ds_text" 3)"
    dcb_kv "question.$_ds_i.date" "$(_dcb_decide_field "$_ds_text" 2)"
    dcb_kv "question.$_ds_i.blocks" "$(_dcb_decide_field "$_ds_text" 4)"
  done < "$_ds_tmp/quelist"

  dcb_kv index_decisions "$(_dcb_decide_index_state "$_ds_root/docs/ai/decisions/README.md")"
  dcb_kv index_questions "$(_dcb_decide_index_state "$_ds_root/docs/ai/questions/README.md")"
)
