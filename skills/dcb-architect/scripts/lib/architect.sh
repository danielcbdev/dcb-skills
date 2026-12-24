# shellcheck shell=sh
# Shared functions of the dcb-architect scripts. Load common.sh, policy.sh, git-ops.sh,
# secret-paths.sh and learn.sh first, and call dcb_learn_open before any function here.
# Sourcing only defines functions and sets the folder of the skill for the functions of learn.sh.
# dcb_git_op is set by dcb_learn_open.
# shellcheck disable=SC2154

# Read by the functions of learn.sh. The folder holds no text that a script reads back.
# shellcheck disable=SC2034
DCB_LEARN_DIR=.dcb-architect
# shellcheck disable=SC2034
DCB_LEARN_TEXTS=
# shellcheck disable=SC2034
DCB_LEARN_FILES=".gitignore map.html map.pdf"

DCB_ARCH_RECORDS=

# _dcb_architect_policy: set DCB_ARCH_RECORDS=yes|no for docs/ai/policy.conf. Dies when the policy
# is there and is a symlink, is below one, is not a file or is invalid. Validated once.
_dcb_architect_policy() {
  [ -z "$DCB_ARCH_RECORDS" ] || return 0
  _da_policy=docs/ai/policy.conf
  if [ ! -L "$DCB_GIT_ROOT/$_da_policy" ] && [ ! -e "$DCB_GIT_ROOT/$_da_policy" ]; then
    DCB_ARCH_RECORDS=no
    return 0
  fi
  for _da_part in docs docs/ai "$_da_policy"; do
    [ ! -L "$DCB_GIT_ROOT/$_da_part" ] || dcb_die "$dcb_git_op: $_da_part is a symlink"
  done
  [ -f "$DCB_GIT_ROOT/$_da_policy" ] || dcb_die "$dcb_git_op: $_da_policy is not a regular file"
  dcb_policy_validate "$DCB_GIT_ROOT/$_da_policy" ||
    dcb_die "$dcb_git_op: invalid $_da_policy: fix it first"
  DCB_ARCH_RECORDS=yes
}

# dcb_architect_position: say whether the design document may be written here (spec 4.3).
# Sets DCB_ARCH_RECORDS (yes|no), DCB_ARCH_ROLE (unit|integration|protected|other|detached, or
# none without records), DCB_ARCH_MERGED (yes|no), DCB_ARCH_WRITE (yes|no) and DCB_ARCH_LANGUAGE
# (empty without records). Role and merged follow dcb-decide. Call it directly, not in $(...).
dcb_architect_position() {
  _dcb_architect_policy
  DCB_ARCH_ROLE=none
  DCB_ARCH_MERGED=no
  DCB_ARCH_WRITE=yes
  DCB_ARCH_LANGUAGE=
  [ "$DCB_ARCH_RECORDS" = yes ] || return 0

  _da_policy=$DCB_GIT_ROOT/docs/ai/policy.conf
  DCB_ARCH_LANGUAGE=$(dcb_policy_get "$_da_policy" language) ||
    dcb_die "$dcb_git_op: cannot read the language"
  _da_integration=$(dcb_policy_get "$_da_policy" integration_branch) ||
    dcb_die "$dcb_git_op: cannot read the integration branch"
  _da_protected=$(dcb_policy_list "$_da_policy" protected_branch) ||
    dcb_die "$dcb_git_op: cannot read the protected branches"

  _da_branch=
  _da_rc=0
  _da_ref=$(dcb_git symbolic-ref --quiet --no-recurse HEAD) || _da_rc=$?
  case $_da_rc in
    0) case $_da_ref in refs/heads/?*) _da_branch=${_da_ref#refs/heads/} ;; esac ;;
    1) ;;
    *) dcb_die "$dcb_git_op: cannot read HEAD" ;;
  esac

  if [ -z "$_da_branch" ]; then
    DCB_ARCH_ROLE=detached
  else
    _da_fold=$(dcb_git_fold "$_da_branch") || dcb_die "$dcb_git_op: cannot compare branch names"
    _da_integration_fold=$(dcb_git_fold "$_da_integration") ||
      dcb_die "$dcb_git_op: cannot compare branch names"
    _da_protected=$(dcb_git_fold "$_da_protected") || dcb_die "$dcb_git_op: cannot compare branch names"
    DCB_ARCH_ROLE=
    if [ "$_da_fold" = "$_da_integration_fold" ]; then
      DCB_ARCH_ROLE=integration
    else
      while IFS= read -r _da_name; do
        [ "$_da_fold" != "$_da_name" ] || DCB_ARCH_ROLE=protected
      done << EOF_PROTECTED
$_da_protected
EOF_PROTECTED
    fi
    if [ -z "$DCB_ARCH_ROLE" ]; then
      case $_da_branch in
        feat/?* | fix/?* | chore/?* | docs/?* | refactor/?* | test/?*) DCB_ARCH_ROLE=unit ;;
        *) DCB_ARCH_ROLE=other ;;
      esac
    fi
  fi

  # A unit is merged when an integration ref holds its state file and its tip. Without a commit
  # there is nothing to merge.
  if [ "$DCB_ARCH_ROLE" = unit ] && _da_tip=$(dcb_git rev-parse --verify --quiet 'HEAD^{commit}'); then
    _da_slug=$(dcb_slug "$_da_branch") || dcb_die "$dcb_git_op: cannot compute a slug"
    _da_refs=$(dcb_git for-each-ref --format='%(refname)' "refs/heads/$_da_integration" \
      "refs/remotes/*/$_da_integration") || dcb_die "$dcb_git_op: cannot list integration refs"
    while IFS= read -r _da_ref; do
      [ -n "$_da_ref" ] || continue
      _da_blob=$(dcb_git ls-tree -- "$_da_ref" "docs/ai/work/$_da_slug.md") || continue
      case $_da_blob in *' blob '*) ;; *) continue ;; esac
      if dcb_git merge-base --is-ancestor "$_da_tip" "$_da_ref"; then
        DCB_ARCH_MERGED=yes
        break
      fi
    done << EOF_REFS
$_da_refs
EOF_REFS
  fi

  if [ "$DCB_ARCH_ROLE" != unit ] || [ "$DCB_ARCH_MERGED" != no ]; then
    DCB_ARCH_WRITE=no
  fi
}

# dcb_architect_secrets TMP: write the secret path patterns of this project to TMP/secrets and the
# read exceptions to TMP/exceptions. Sets DCB_ARCH_SECRET_SOURCE (policy|base).
dcb_architect_secrets() {
  _dcb_architect_policy
  if [ "$DCB_ARCH_RECORDS" = yes ]; then
    DCB_ARCH_SECRET_SOURCE=policy
    dcb_policy_list "$DCB_GIT_ROOT/docs/ai/policy.conf" secret_path > "$1/secrets" ||
      dcb_die "$dcb_git_op: cannot read secret paths"
  else
    # Read by the callers.
    # shellcheck disable=SC2034
    DCB_ARCH_SECRET_SOURCE=base
    dcb_policy_base_secrets > "$1/secrets" || dcb_die "$dcb_git_op: cannot read secret paths"
  fi
  dcb_policy_read_exceptions > "$1/defaults" || dcb_die "$dcb_git_op: cannot read the read exceptions"
  dcb_effective_read_exceptions "$1/secrets" "$1/defaults" > "$1/exceptions" ||
    dcb_die "$dcb_git_op: cannot read the read exceptions"
}

# dcb_architect_head: read a document on stdin, without its CR, and print
# "STATUS USE DATE COMMIT OPEN", or "invalid" when its title or a line of its head is missing or
# has another value.
dcb_architect_head() {
  LC_ALL=C awk '
    # The title is the first line. Some editors put a UTF-8 BOM before it.
    NR == 1 { line = $0; sub(/^\357\273\277/, "", line); if (line ~ /^# [ \t]*[^ \t]/) titled = 1 }
    !mark { if (NR <= 12 && $0 == "<!-- dcb-architect:design -->") mark = NR; next }
    NR == mark + 1 {
      if ($0 == "- Status: draft") status = "draft"
      else if ($0 ~ /^- Status: approved [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) status = "approved"
    }
    NR == mark + 2 && $0 ~ /^- Use: (new|change|capacity)$/ { use = substr($0, 8) }
    NR == mark + 3 && $0 ~ /^- Date: [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/ { date = substr($0, 9) }
    NR == mark + 4 && /^- Read at: / {
      id = substr($0, 12)
      if (id == "none" || ((length(id) == 40 || length(id) == 64) && id !~ /[^0-9a-f]/)) commit = id
    }
    $0 == "<!-- dcb-architect:open -->" { listed = 1; next }
    listed && /^#/ { listed = 0 }
    listed && /^- \[ \] / { open++ }
    END {
      if (!titled || status == "" || use == "" || date == "" || commit == "") print "invalid"
      else printf "%s %s %s %s %d\n", status, use, date, commit, open
    }
  '
}
