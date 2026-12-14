#!/bin/sh
# Plan or apply the generated artifact manifest without overwriting user-managed files.
set -eu

# Keep a sentinel after pwd so command substitution preserves the exact physical path.
# The line-oriented staging and plan interfaces cannot represent embedded newlines.
physical_dir() (
  resolved=$(CDPATH='' cd -- "$1" && pwd -P && printf '.') || return 1
  newline='
'
  resolved=${resolved%?}
  resolved=${resolved%"$newline"}
  case $resolved in
    *"$newline"*) return 1 ;;
  esac
  printf '%s\n' "$resolved"
)

case $0 in
  */*) script_dir=${0%/*} ;;
  *) script_dir=. ;;
esac
script_dir=$(physical_dir "$script_dir") || exit 1
DCB_LIB="$script_dir/lib"
export DCB_LIB
# shellcheck source=lib/common.sh
# shellcheck disable=SC1091
. "$DCB_LIB/common.sh"
# shellcheck source=lib/policy.sh
# shellcheck disable=SC1091
. "$DCB_LIB/policy.sh"
# shellcheck source=lib/secret-paths.sh
# shellcheck disable=SC1091
. "$DCB_LIB/secret-paths.sh"

LC_ALL=C
export LC_ALL
path_os=$(dcb_os)
umask 077

usage='apply: usage: apply.sh --plan STAGING ROOT | apply.sh STAGING ROOT [--enable-hooks]'
preview=no
enable_hooks=no
if [ "${1:-}" = --plan ]; then
  preview=yes
  shift
fi
case $# in
  2) ;;
  3)
    [ "$preview" = no ] && [ "$3" = --enable-hooks ] || dcb_die "$usage"
    enable_hooks=yes
    ;;
  *) dcb_die "$usage" ;;
esac

unsafe() {
  printf 'unsafe %s\n' "$1"
  exit 1
}

stage=$(physical_dir "$1") || dcb_die 'apply: staging must be a directory'
root=$(physical_dir "$2") || dcb_die 'apply: root must be a directory'
case "$stage/" in "$root/"*) dcb_die 'apply: staging must be outside the repository' ;; esac
case "$root/" in "$stage/"*) dcb_die 'apply: root must be outside staging' ;; esac
[ "$root" != / ] || dcb_die 'apply: staging must be outside the repository'

# Use the supplied worktree, even when invoked from a Git hook or another repository.
unset GIT_DIR GIT_WORK_TREE GIT_COMMON_DIR GIT_CONFIG
git_root=$(dcb_repo_root "$root") || exit 1
[ "$git_root" = "$root" ] || dcb_die 'apply: root must be the repository top level'
apply_git() {
  git -c core.fsmonitor=false -c safe.bareRepository=explicit -C "$root" "$@"
}

work=
cleanup() {
  if [ -n "$work" ]; then
    rm -rf -- "$work"
  fi
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
work=$(mktemp -d "$stage/.dcb-apply.XXXXXX") || dcb_die 'apply: cannot create private work directory'

manifest=.dcb-manifest
policy=docs/ai/policy.conf
dcb_is_artifact_file "$stage" "$manifest" && [ -f "$stage/$manifest" ] || unsafe "$manifest"
dcb_is_artifact_file "$stage" "$policy" && [ -f "$stage/$policy" ] || unsafe "$policy"

# Even on a case-sensitive filesystem, do not introduce a spelling that aliases an
# existing component on another supported filesystem.
destination_matches_case() (
  prefix="$1"
  remaining="$2"
  patterns=$(printf '%s\n' "$2" | awk '{
    for (i = 1; i <= length($0); i++) {
      c = substr($0, i, 1)
      if (c ~ /[A-Za-z]/) printf "[%s%s]", tolower(c), toupper(c)
      else printf "%s", c
    }
  }') || return 1
  IFS=''
  while [ -d "$prefix" ]; do
    component=${remaining%%/*}
    pattern=${patterns%%/*}
    if [ "$path_os" = windows ]; then
      # Git Bash can stat NAME.exe through NAME. The wildcard always enumerates
      # actual directory entries, even when the component contains no letters.
      [ -r "$prefix" ] || return 1
      literal=no
      alias_entry=no
      # shellcheck disable=SC2086,SC2231
      for match in "$prefix"/$pattern*; do
        leaf=${match##*/}
        # The case-folded pattern comes from the validated component.
        # shellcheck disable=SC2254
        case $leaf in
          $pattern)
            [ "$leaf" = "$component" ] || return 1
            literal=yes
            ;;
          $pattern.[Ee][Xx][Ee]) alias_entry=yes ;;
        esac
      done
      [ "$literal:$alias_entry" != no:yes ] || return 1
    else
      # The unquoted pattern is built only from a validated relative path.
      # shellcheck disable=SC2086
      for match in "$prefix"/$pattern; do
        if [ -e "$match" ] || [ -L "$match" ]; then
          [ "${match##*/}" = "$component" ] || return 1
        fi
      done
    fi
    [ "$remaining" != "$component" ] || break
    prefix="$prefix/$component"
    remaining=${remaining#*/}
    patterns=${patterns#*/}
  done
)

while IFS= read -r row || [ -n "$row" ]; do
  case $row in *' '*) ;; *) dcb_die 'apply: invalid manifest row' ;; esac
  owner=${row%% *}
  rel=${row#* }
  # Exactly one space separates ownership from a canonical path.
  case $owner in
    managed | seed | block) ;;
    *) dcb_die 'apply: invalid manifest ownership' ;;
  esac
  case $owner:$rel in
    block:.cursorignore | block:.gitattributes) ;;
    block:* | *:.cursorignore | *:.gitattributes) unsafe "$rel" ;;
  esac
  case "${rel%%/*}" in .[Dd][Cc][Bb]-* | .[Oo][Rr][Ii][Gg]) unsafe "$rel" ;; esac
  dcb_is_artifact_file "$stage" "$rel" && [ -f "$stage/$rel" ] || unsafe "$rel"
  dcb_is_artifact_file "$root" "$rel" || unsafe "$rel"
  destination_matches_case "$root" "$rel" || unsafe "$rel"
done < "$stage/$manifest"

# Check files and directory prefixes together. This also covers a proposed path that would
# alias an artifact or directory on a case-insensitive worktree.
check_collisions() {
  conflict=$(awk '
    {
      count = split($2, parts, "/")
      prefix = ""
      for (i = 1; i <= count; i++) {
        prefix = prefix (i == 1 ? "" : "/") parts[i]
        key = tolower(prefix)
        kind = (i == count ? "file" : "dir")
        if (key in seen && (seen[key] != prefix || types[key] != kind || kind == "file")) {
          print $2
          exit
        }
        seen[key] = prefix
        types[key] = kind
      }
    }
  ' "$1") || dcb_die 'apply: cannot check path collisions'
  [ -z "$conflict" ] || unsafe "$conflict"
}
check_collisions "$stage/$manifest"
sort -k 2,2 "$stage/$manifest" > "$work/manifest" || dcb_die 'apply: cannot sort manifest'
grep -qxF "managed $policy" "$work/manifest" || dcb_die 'apply: policy missing from manifest'
cp "$stage/$policy" "$work/policy" || dcb_die 'apply: cannot copy staged policy'
dcb_policy_validate "$work/policy" || dcb_die 'apply: invalid staged policy'
dcb_policy_list "$work/policy" secret_path > "$work/secrets" || dcb_die 'apply: cannot load secret paths'
dcb_policy_read_exceptions > "$work/default-exceptions" || dcb_die 'apply: cannot load read exceptions'
dcb_effective_read_exceptions "$work/secrets" "$work/default-exceptions" > "$work/exceptions" ||
  dcb_die 'apply: cannot prepare read exceptions'

can_read_original() {
  secret_rc=0
  dcb_is_secret_path "$1" "$work/secrets" "$work/exceptions" || secret_rc=$?
  case $secret_rc in
    0) unsafe "$1" ;;
    1) ;;
    *) dcb_die 'apply: cannot check secret paths' ;;
  esac
}

{
  IFS= read -r begin && IFS= read -r end && [ -n "$begin" ] && [ -n "$end" ] && [ "$begin" != "$end" ]
} < "$script_dir/data/block-markers.txt" || dcb_die 'apply: cannot load block markers'

# Return the byte offsets [start, stop), file length, and whether the file ends in LF.
# Use byte values so NUL, CRLF and incomplete final lines outside the block are preserved.
block_offsets() {
  od -An -v -tu1 < "$1" > "$work/bytes" || return 1
  awk -v begin="$begin" -v end="$end" '
    function marker(terminated, text) {
      text = line
      if (terminated) sub(/\r$/, "", text)
      if (text == begin) {
        if (present) bad = 1
        present = 1
        start = offset
      } else if (text == end) {
        if (present != 1 || stopped) bad = 1
        stopped = 1
        stop = bytes
      }
      offset = bytes
      line = ""
    }
    BEGIN { longest = (length(begin) > length(end) ? length(begin) : length(end)) + 1 }
    {
      for (i = 1; i <= NF; i++) {
        bytes++
        last = $i
        if (last == 10) marker(1)
        else if (length(line) <= longest) line = line (last == 0 ? "|" : sprintf("%c", last))
      }
    }
    END {
      if (bytes > offset) marker(0)
      if (bad || present != stopped) exit 1
      printf "%d %d %d %d\n", (present ? start : -1), (present ? stop : -1), bytes, (last == 10)
    }
  ' "$work/bytes"
}

same_file() {
  compare_rc=0
  cmp -s "$1" "$2" || compare_rc=$?
  case $compare_rc in
    0 | 1) return "$compare_rc" ;;
    *) dcb_die "apply: cannot compare $rel" ;;
  esac
}

prepare_block() (
  rel="$1"
  current="$2"
  staged="$stage/$1"
  block_offsets "$staged" > "$work/offsets" || dcb_die "apply: malformed staged block $rel"
  read -r a b length lf < "$work/offsets"
  [ "$a" -eq 0 ] && [ "$b" -eq "$length" ] && [ "$lf" -eq 1 ] ||
    dcb_die "apply: malformed staged block $rel"
  [ -f "$current" ] || return 0

  block_offsets "$current" > "$work/offsets" || dcb_die "apply: malformed original block $rel"
  read -r a b length lf < "$work/offsets"
  {
    if [ "$a" -ge 0 ]; then
      dd bs=1 count="$a" < "$current" 2> /dev/null || return 1
      cat "$staged" || return 1
      dd bs=1 skip="$b" < "$current" 2> /dev/null || return 1
    elif [ "$rel" = .cursorignore ]; then
      cat "$staged" "$current" || return 1
    else
      cat "$current" || return 1
      if [ "$length" -gt 0 ] && [ "$lf" -eq 0 ]; then printf '\n'; fi
      cat "$staged" || return 1
    fi
  } > "$work/$rel.block"
)

cp "$work/manifest" "$work/paths" || dcb_die 'apply: cannot prepare destination list'
pending_hooks=no
while read -r owner rel; do
  staged="$stage/$rel"
  current="$root/$rel"
  if [ "$owner" = block ]; then
    [ ! -e "$current" ] || can_read_original "$rel"
    prepare_block "$rel" "$current" || dcb_die "apply: cannot prepare block $rel"
  fi

  if [ ! -e "$current" ]; then
    class=create
  elif [ "$owner" = seed ]; then
    class=keep
  elif [ "$owner" = block ]; then
    if same_file "$work/$rel.block" "$current"; then class=unchanged; else class=block; fi
  else
    can_read_original "$rel"
    if same_file "$staged" "$current"; then
      class=unchanged
    else
      case $rel in AGENTS.md | CLAUDE.md) class=migrate ;; *) class=merge ;; esac
    fi
  fi

  case $class in
    block | migrate | merge)
      case "${rel%%/*}" in
        .[Hh][Oo][Oo][Kk][Ss][Pp][Aa][Tt][Hh] | .[Hh][Oo][Oo][Kk][Ss]-[Ee][Nn][Aa][Bb][Ll][Ee][Dd]) unsafe "$rel" ;;
      esac
      ;;
  esac
  case $class in
    migrate | merge)
      proposal="$rel.dcb-new"
      dcb_is_artifact_file "$root" "$proposal" || unsafe "$proposal"
      destination_matches_case "$root" "$proposal" || unsafe "$proposal"
      [ ! -e "$root/$proposal" ] || dcb_die "apply: proposal already exists: $proposal"
      printf 'proposal %s\n' "$proposal" >> "$work/paths"
      case $rel in .githooks/*) pending_hooks=yes ;; esac
      ;;
  esac
  printf '%s %s\n' "$class" "$rel" >> "$work/plan"
done < "$work/manifest"
[ -f "$work/plan" ] || dcb_die 'apply: empty manifest'
check_collisions "$work/paths"

if [ "$preview" = yes ]; then
  cat "$work/plan"
  exit
fi

orig="$stage/.orig"
dcb_is_safe_path "$stage" .orig && [ ! -e "$orig" ] || unsafe .orig
completed="$stage/.dcb-applied"
dcb_is_artifact_file "$stage" .dcb-applied && [ ! -e "$completed" ] || unsafe .dcb-applied

# Some systems provide only the ln applet. Check its exact-target option privately.
if dcb_has_cmd link; then
  publisher='link'
else
  : > "$work/link-source"
  ln -T "$work/link-source" "$work/link-target" 2> /dev/null ||
    dcb_die 'apply: exact-target publication requires link or ln -T'
  publisher='ln'
fi

publish_new_file() {
  case $publisher in
    link) link "$1" "$2" ;;
    ln) ln -T "$1" "$2" ;;
  esac
}

capture_hookspath() {
  config_rc=0
  apply_git config --get core.hooksPath > "$1" 2> "$work/git-error" || config_rc=$?
  case $config_rc in
    0) ;;
    1) [ ! -s "$work/git-error" ] || return 1 ;;
    *) return 1 ;;
  esac
}

# Git invokes a hook by name. Checking those names directly also works in a
# searchable directory that does not allow enumeration.
git_hooks='applypatch-msg pre-applypatch post-applypatch pre-commit pre-merge-commit
prepare-commit-msg commit-msg post-commit pre-rebase post-checkout post-merge pre-push
pre-receive update proc-receive post-receive post-update reference-transaction push-to-checkout
pre-auto-gc post-rewrite sendemail-validate fsmonitor-watchman p4-changelist p4-prepare-changelist
p4-post-changelist p4-pre-submit post-index-change'

hooks_dir_clear() {
  [ -e "$1" ] || return 0
  hook_os=$(dcb_os)
  if ! [ -d "$1" ] || { [ "$hook_os" != windows ] && ! [ -x "$1" ]; }; then
    dcb_log warn 'apply: cannot inspect Git hooks directory'
    return 1
  fi
  for hook_name in $git_hooks; do
    # Git for Windows also resolves the .exe suffix. It may see a hook even when
    # the shell does not report Unix execute bits. Keep the exemption for the
    # three generated filenames exact so it cannot hide a possible fallback.
    if [ "$hook_os" = windows ] && [ -f "$1/$hook_name.exe" ]; then
      hook_name="$hook_name.exe"
    else
      case $2:$hook_name in
        additional:pre-commit | additional:pre-push | additional:pre-merge-commit) continue ;;
      esac
      # Both file tests follow symlinks, just as Git does when running its hooks.
      [ -f "$1/$hook_name" ] || continue
      [ "$hook_os" = windows ] || [ -x "$1/$hook_name" ] || continue
    fi
    if [ "$2" = additional ]; then
      dcb_log warn "apply: additional executable Git hook $hook_name leaves current configuration in place"
    fi
    return 1
  done
  return 0
}

default_hooks_clear() {
  path=$(apply_git rev-parse --git-path hooks 2> "$work/git-error") ||
    dcb_die 'apply: cannot determine default hooks directory'
  # An explicitly empty core.hooksPath causes Git to search the worktree root.
  if [ -s "$1" ]; then
    path=$root
  else
    case $path in /* | [A-Za-z]:/*) ;; *) path="$root/$path" ;; esac
  fi
  hooks_dir_clear "$path" default
}

local_hookspath_can_take_effect() {
  scope_rc=0
  apply_git config --show-scope --get core.hooksPath > "$work/git-scope" 2> "$work/git-error" || scope_rc=$?
  case $scope_rc in
    0)
      tab=$(printf '\t')
      IFS="$tab" read -r scope _scope_value < "$work/git-scope" ||
        dcb_die 'apply: cannot read effective core.hooksPath scope'
      case $scope in
        local | global | system) return 0 ;;
        worktree | command)
          dcb_log warn "apply: $scope configuration overrides local Git hooks"
          return 1
          ;;
        *) dcb_die 'apply: unknown effective core.hooksPath scope' ;;
      esac
      ;;
    1) [ ! -s "$work/git-error" ] && return 0 ;;
  esac
  dcb_die 'apply: cannot determine effective core.hooksPath scope'
}

no_pending_hook_proposals() {
  [ ! -d "$root/.githooks" ] && return 0
  find "$root/.githooks" -name '*.dcb-new' -print > "$work/pending" ||
    dcb_die 'apply: cannot check for pending hook proposals'
  [ ! -s "$work/pending" ]
}

hooks_match() {
  mode=$(dcb_os)
  for name in pre-commit pre-push pre-merge-commit dcb-protected-branches dcb-secret-paths dcb-secret-exceptions; do
    grep -qxF "managed .githooks/$name" "$work/manifest" || return 1
    dcb_is_artifact_file "$stage" ".githooks/$name" || return 1
    cmp -s "$generated/.githooks/$name" "$stage/.githooks/$name" || return 1
    case $mode:$name in
      windows:* | *:dcb-*) ;;
      *) [ -x "$stage/.githooks/$name" ] || return 1 ;;
    esac
    if [ "$1" = required ] || [ -e "$root/.githooks/$name" ]; then
      dcb_is_artifact_file "$root" ".githooks/$name" || return 1
      [ -f "$root/.githooks/$name" ] || return 1
      can_read_original ".githooks/$name"
      cmp -s "$generated/.githooks/$name" "$root/.githooks/$name" || return 1
      case $mode:$name in
        windows:* | *:dcb-*) ;;
        *) [ -x "$root/.githooks/$name" ] || return 1 ;;
      esac
    fi
  done
}

hooks_ready() {
  generated="$work/expected-hooks"
  [ "$(dcb_policy_get "$work/policy" git_hooks)" = yes ] && [ "$pending_hooks" = no ] || return 1
  no_pending_hook_proposals || return 1
  mkdir "$generated" || dcb_die 'apply: cannot prepare hook verification'
  TMPDIR="$work" sh "$script_dir/gen-githooks.sh" "$work/policy" "$generated" > /dev/null ||
    dcb_die 'apply: cannot reconstruct generated hooks for verification'
  hooks_match optional && hooks_dir_clear "$root/.githooks" additional
}

capture_hookspath "$work/hookspath" || dcb_die 'apply: cannot read effective core.hooksPath'
activate=no
if [ "$enable_hooks" = yes ]; then
  # No value occupies zero bytes if absent, or one LF if explicitly empty.
  # Avoid command substitution here because it strips meaningful newlines in the value.
  printf '\n' > "$work/empty-value"
  if { [ ! -s "$work/hookspath" ] || cmp -s "$work/empty-value" "$work/hookspath"; } &&
     local_hookspath_can_take_effect && default_hooks_clear "$work/hookspath" && hooks_ready; then
    activate=yes
  else
    dcb_log info 'apply: preserving current Git hooks configuration'
  fi
fi

mkdir "$orig" || dcb_die 'apply: cannot create originals directory'
dcb_is_artifact_file "$stage" .orig/.hookspath || unsafe .orig/.hookspath
cp "$work/hookspath" "$orig/.hookspath" || dcb_die 'apply: cannot save core.hooksPath'
while read -r class rel; do
  case $class:$rel in
    block:* | merge:* | migrate:* | unchanged:.cursorignore | unchanged:.gitattributes)
      dcb_is_artifact_file "$root" "$rel" && [ -f "$root/$rel" ] || unsafe "$rel"
      destination_matches_case "$root" "$rel" || unsafe "$rel"
      can_read_original "$rel"
      dcb_is_artifact_file "$stage" ".orig/$rel" || unsafe ".orig/$rel"
      case $rel in
        */*) mkdir -p "$orig/${rel%/*}" || dcb_die "apply: cannot prepare original for $rel" ;;
      esac
      ;;
    *) continue ;;
  esac
  cp -p "$root/$rel" "$orig/$rel" || dcb_die "apply: cannot save original for $rel"
  if [ "$class" = block ]; then
    # Use the same bytes for preparation and the later stale-target check.
    prepare_block "$rel" "$orig/$rel" || dcb_die "apply: cannot prepare block $rel"
  fi
done < "$work/plan"

write_artifact() (
  dest="$1"
  from="$2"
  replace="$3"
  adjacent=
  trap 'if [ -n "$adjacent" ]; then rm -rf -- "$adjacent"; fi' EXIT

  dcb_is_artifact_file "$root" "$dest" || unsafe "$dest"
  destination_matches_case "$root" "$dest" || unsafe "$dest"
  parent=$root
  cd -- "$parent" || dcb_die "apply: cannot open repository root"
  [ "$(physical_dir .)" = "$parent" ] || unsafe "$dest"
  remaining=$dest
  # Traverse using single components from a pinned directory. A symlink substituted before
  # cd cannot redirect the following mkdir or publication.
  while [ "${remaining#*/}" != "$remaining" ]; do
    component=${remaining%%/*}
    [ -d "./$component" ] || mkdir "./$component" || dcb_die "apply: cannot create parent for $dest"
    [ ! -L "./$component" ] || unsafe "$dest"
    cd -- "./$component" || dcb_die "apply: cannot open parent for $dest"
    parent="$parent/$component"
    [ "$(physical_dir .)" = "$parent" ] || unsafe "$dest"
    remaining=${remaining#*/}
  done
  adjacent=$(mktemp -d './.dcb-apply.XXXXXX') || dcb_die "apply: cannot prepare $dest"
  if [ "$replace" = yes ]; then
    mode_from_file "$from" || dcb_die "apply: cannot read file mode for $dest"
    cat "$work/$dest.block" > "$adjacent/file" || dcb_die "apply: cannot write block for $dest"
    chmod "$file_mode" "$adjacent/file" || dcb_die "apply: cannot preserve mode for $dest"
  else
    cp -p "$from" "$adjacent/file" || dcb_die "apply: cannot copy staged content for $dest"
  fi
  [ "$(physical_dir .)" = "$parent" ] && [ "$(physical_dir "$parent")" = "$parent" ] || unsafe "$dest"
  dcb_is_artifact_file "$root" "$dest" || unsafe "$dest"
  if [ "$path_os" = windows ]; then destination_matches_case "$root" "$dest" || unsafe "$dest"; fi
  if [ "$replace" = yes ]; then
    same_file "$orig/$dest" "./${dest##*/}" || dcb_die "apply: original changed for $dest"
    mv -f "$adjacent/file" "./${dest##*/}" || dcb_die "apply: cannot replace block $dest"
  else
    [ ! -e "./${dest##*/}" ] || dcb_die "apply: destination exists: $dest"
    # Hard-link publication is an atomic no-clobber operation on the target filesystem.
    publish_new_file "$adjacent/file" "./${dest##*/}" || dcb_die "apply: cannot create $dest"
  fi
)

mode_from_file() {
  # Convert the POSIX ls permission field to a numeric mode, including special bits.
  info=$(ls -ld "$1") || return 1
  file_mode=$(printf '%s\n' "$info" | awk '
    {
      rights = substr($1, 2, 9)
      for (i = 0; i < 3; i++) {
        r = substr(rights, i * 3 + 1, 1)
        w = substr(rights, i * 3 + 2, 1)
        x = substr(rights, i * 3 + 3, 1)
        ordinary[i] = (r == "r" ? 4 : 0) + (w == "w" ? 2 : 0) + (x ~ /[xst]/ ? 1 : 0)
        if (x ~ /[sStT]/) special += 2 ^ (2 - i)
      }
      printf "%d%d%d%d\n", special, ordinary[0], ordinary[1], ordinary[2]
    }
  ') || return 1
}

while read -r class rel; do
  case $class in
    create)
      write_artifact "$rel" "$stage/$rel" no
      action=created
      ;;
    unchanged) action=unchanged ;;
    keep) action=kept ;;
    block)
      write_artifact "$rel" "$orig/$rel" yes
      action=block-updated
      ;;
    merge | migrate)
      write_artifact "$rel.dcb-new" "$stage/$rel" no
      rel="$rel.dcb-new"
      action=proposed
      ;;
  esac
  printf '%s %s\n' "$action" "$rel"
done < "$work/plan"

if [ "$activate" = yes ]; then
  capture_hookspath "$work/hookspath.now" || dcb_die 'apply: cannot recheck core.hooksPath'
  if cmp -s "$work/hookspath" "$work/hookspath.now" && default_hooks_clear "$work/hookspath.now" &&
     local_hookspath_can_take_effect && no_pending_hook_proposals && hooks_match required &&
     hooks_dir_clear "$root/.githooks" additional; then
    dcb_is_artifact_file "$stage" .orig/.hooks-enabled && [ ! -e "$orig/.hooks-enabled" ] ||
      unsafe .orig/.hooks-enabled
    apply_git config --local core.hooksPath .githooks || dcb_die 'apply: cannot enable Git hooks'
    printf '%s\n' .githooks > "$work/hookspath.expected"
    capture_hookspath "$work/hookspath.effective" || dcb_die 'apply: cannot confirm effective core.hooksPath'
    cmp -s "$work/hookspath.expected" "$work/hookspath.effective" ||
      dcb_die 'apply: local core.hooksPath was written but the effective value is still overridden'
    (set -C; : > "$orig/.hooks-enabled") || dcb_die 'apply: cannot record hook activation'
    printf 'hooks-enabled .githooks\n'
  else
    dcb_log info 'apply: preserving Git hooks configuration after recheck'
  fi
fi

# Verification uses this inventory to distinguish paths that needed an
# original snapshot from creations and unchanged files. Publish it last.
dcb_is_artifact_file "$stage" .dcb-applied || unsafe .dcb-applied
publish_new_file "$work/plan" "$completed" || dcb_die 'apply: cannot record completed publication'
