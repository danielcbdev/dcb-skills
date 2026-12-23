# shellcheck shell=sh
# Shared branch/commit policy checks and Git invocation. Load common.sh and policy.sh first.

dcb_git() {
  git -c core.fsmonitor=false -c safe.bareRepository=explicit -C "$DCB_GIT_ROOT" "$@"
}

# Retain effective system, global, local, worktree and command configuration.
dcb_git_use_worktree_environment() {
  unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_CONFIG
  dcb_git_clear_traces
}

dcb_git_clear_traces() {
  unset GIT_TRACE GIT_TRACE_PACK_ACCESS GIT_TRACE_PACKET GIT_TRACE_PACKFILE
  unset GIT_TRACE_PERFORMANCE GIT_TRACE_SETUP GIT_TRACE_SHALLOW GIT_TRACE_REFS
  unset GIT_TRACE_FSMONITOR GIT_TRACE2 GIT_TRACE2_EVENT GIT_TRACE2_PERF
}

dcb_git_has_worktree_marker() {
  [ ! -L "$1/.git" ] && { [ -d "$1/.git" ] || [ -f "$1/.git" ]; }
}

# dcb_git_setup OP POLICY ROOT: validate the inputs and set the shared Git context.
dcb_git_setup() {
  dcb_git_op="$1"
  # Command-scope configuration can select the effective project hooks. Accept
  # only the transport keys that callers may supply for their network commands
  # and core.quotePath, output quoting that an agent may set in its shell.
  # Check key names alone. The local commands below do not use those values.
  count=${GIT_CONFIG_COUNT:-0}
  case $count in
    *[!0-9]* | ?????*) dcb_die "$1: invalid inherited command-scope Git configuration" ;;
  esac
  [ -z "${GIT_CONFIG_PARAMETERS:-}" ] ||
    dcb_die "$1: inherited command-scope Git configuration: GIT_CONFIG_PARAMETERS"
  [ -z "${GIT_CONFIG:-}" ] || dcb_die "$1: inherited Git configuration file override"
  if [ "$count" -ne 0 ]; then
    # Name the refused key so that nobody has to list the environment to find it.
    # Its middle part can be a URL with credentials: print "*" in its place.
    refused=$(LC_ALL=C awk -v count="$count" 'BEGIN {
      for (i = 0; i < count; i++) {
        key = tolower(ENVIRON["GIT_CONFIG_KEY_" i])
        if (key == "core.quotepath" || key ~ /^(http|credential)\.[^[:cntrl:]]+$/) continue
        n = split(key, part, ".")
        if (key ~ /[[:cntrl:]]/ || n < 2 || part[1] !~ /^[a-z0-9-]+$/ || part[n] !~ /^[a-z][a-z0-9-]*$/)
          print "unrecognized key"
        else
          print part[1] (n > 2 ? ".*." : ".") part[n]
        exit 1
      }
    }') || dcb_die "$1: inherited command-scope Git configuration: $refused"
    index=0
    while [ "$index" -lt "$count" ]; do
      unset "GIT_CONFIG_KEY_$index" "GIT_CONFIG_VALUE_$index"
      index=$((index + 1))
    done
  fi

  # An enclosing Git command or hook may export repository-local overrides. The
  # physical ROOT given to this invocation selects the repository and worktree.
  unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_INDEX_FILE GIT_IMPLICIT_WORK_TREE
  unset GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES GIT_NAMESPACE GIT_QUARANTINE_PATH
  unset GIT_CONFIG GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT GIT_PREFIX GIT_INTERNAL_SUPER_PREFIX
  unset GIT_SHALLOW_FILE GIT_REPLACE_REF_BASE GIT_GRAFT_FILE GIT_ATTR_SOURCE
  unset GIT_LITERAL_PATHSPECS GIT_GLOB_PATHSPECS GIT_NOGLOB_PATHSPECS GIT_ICASE_PATHSPECS
  dcb_git_clear_traces
  GIT_NO_LAZY_FETCH=1
  GIT_NO_REPLACE_OBJECTS=1
  LC_ALL=C
  export GIT_NO_LAZY_FETCH GIT_NO_REPLACE_OBJECTS LC_ALL

  DCB_GIT_ROOT=$(dcb_physical_dir "$3") || dcb_die "$1: root must be a directory"
  # Check for a worktree marker before running Git and discovering a parent repository.
  dcb_git_has_worktree_marker "$DCB_GIT_ROOT" ||
    dcb_die "$1: root must be the repository top level"
  dcb_git_top=$(dcb_repo_root "$DCB_GIT_ROOT") || exit 1
  [ "$dcb_git_top" = "$DCB_GIT_ROOT" ] || dcb_die "$1: root must be the repository top level"

  [ -f "$2" ] && [ ! -L "$2" ] || dcb_die "$1: policy must be a regular file"
  dcb_policy_validate "$2" || dcb_die "$1: invalid policy"
  DCB_GIT_INTEGRATION=$(dcb_policy_get "$2" integration_branch) ||
    dcb_die "$1: cannot read integration branch"
  DCB_GIT_PROTECTED=$(dcb_policy_list "$2" protected_branch) ||
    dcb_die "$1: cannot read protected branches"
  [ -n "$DCB_GIT_INTEGRATION" ] && [ -n "$DCB_GIT_PROTECTED" ] ||
    dcb_die "$1: missing branch policy"
}

dcb_git_fold() {
  printf '%s\n' "$1" | tr '[:upper:]' '[:lower:]'
}

dcb_git_require_topic() (
  candidate=$(dcb_git_fold "$1") || dcb_die "$dcb_git_op: cannot compare branch names"
  integration=$(dcb_git_fold "$DCB_GIT_INTEGRATION") || dcb_die "$dcb_git_op: cannot compare branch names"
  [ "$candidate" != "$integration" ] || dcb_die "$dcb_git_op: integration branch: $1"
  protected=$(dcb_git_fold "$DCB_GIT_PROTECTED") || dcb_die "$dcb_git_op: cannot compare branch names"
  while IFS= read -r branch; do
    [ "$candidate" != "$branch" ] || dcb_die "$dcb_git_op: protected branch: $1"
  done <<EOF_BRANCHES
$protected
EOF_BRANCHES
)

dcb_git_no_operation() (
  for marker in MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD rebase-apply rebase-merge sequencer BISECT_START; do
    path=$(dcb_git rev-parse --path-format=absolute --git-path "$marker") ||
      dcb_die "$dcb_git_op: cannot inspect Git worktree operation"
    [ ! -e "$path" ] && [ ! -L "$path" ] ||
      dcb_die "$dcb_git_op: Git worktree operation in progress ($marker)"
  done
)

# Read an exact local branch ref and require a commit, with no DWIM resolution.
# Return 1 for an absent ref or 2 for a failed or invalid lookup.
dcb_git_branch_commit() (
  full_ref="refs/heads/$1"
  rc=0
  dcb_git symbolic-ref --quiet --no-recurse "$full_ref" > /dev/null || rc=$?
  [ "$rc" -eq 1 ] || return 2
  rc=0
  dcb_git show-ref --verify --quiet "$full_ref" || rc=$?
  case $rc in
    0) ;;
    1)
      # Git versions predating show-ref --exists may return 1 for a broken
      # loose ref as well as for an absent name.
      ref_path=$(dcb_git rev-parse --path-format=absolute --git-path "$full_ref") || return 2
      [ ! -e "$ref_path" ] && [ ! -L "$ref_path" ] || return 2
      return 1
      ;;
    *) return 2 ;;
  esac
  object=$(dcb_git show-ref --verify --hash "$full_ref") || return 2
  type=$(dcb_git cat-file -t "$object") || return 2
  [ "$type" = commit ] || return 2
  printf '%s\n' "$object"
)

# --local writes to the common repository config, including from a linked worktree.
# Resolve only the common directory so a symlink at the config or lock leaf can
# be detected before Git opens the path for writing.
dcb_git_safe_local_config() (
  common_dir=$(dcb_git rev-parse --path-format=absolute --git-common-dir && printf '.') || return 1
  newline='
'
  common_dir=${common_dir%"$newline."}
  cr=$(printf '\r')
  case $common_dir in
    *"$newline"* | *"$cr"*) return 1 ;;
    /* | [A-Za-z]:/*) ;;
    *) return 1 ;;
  esac
  parent=$(dcb_physical_dir "$common_dir") || return 1
  dcb_is_artifact_file "$parent" config &&
    dcb_is_artifact_file "$parent" config.lock &&
    [ ! -e "$parent/config.lock" ] || return 1
  os=$(dcb_os)
  if [ "$os" = windows ]; then
    dcb_artifact_spelling "$parent" config "$os" &&
      dcb_artifact_spelling "$parent" config.lock "$os"
  fi
)
