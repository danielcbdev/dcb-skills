#!/bin/sh
# stage.sh POLICY [--hooks-manager NAME] builds a private tree and prints its path on success.
# .dcb-manifest lists each artifact as "<ownership> <relative-path>" for apply.sh.
set -eu

case $0 in
  */*) _d=${0%/*} ;;
  *) _d=. ;;
esac
case $_d in
  /*) ;;
  *) _d=./$_d ;;
esac
script_dir=$(cd -- "$_d" && pwd -P)
DCB_LIB="$script_dir/lib"
# shellcheck source=lib/common.sh
# shellcheck disable=SC1091
. "$DCB_LIB/common.sh"
# shellcheck source=lib/policy.sh
# shellcheck disable=SC1091
. "$DCB_LIB/policy.sh"

LC_ALL=C
export LC_ALL
usage='stage: usage: stage.sh POLICY [--hooks-manager NAME]'
case $# in
  1) ;;
  3)
    [ "$2" = --hooks-manager ] || dcb_die "$usage"
    case $3 in
      '' | *[!a-z0-9-]*) dcb_die 'stage: invalid --hooks-manager name' ;;
    esac
    ;;
  *) dcb_die "$usage" ;;
esac
input=$1
shift

cleanup() {
  if [ -n "$work" ]; then rm -rf "$work"; fi
  if [ -n "$staging" ]; then rm -rf "$staging"; fi
}

# Resolve the physical parent before creating any directory. The sentinel keeps command
# substitution from hiding a newline at the end of the path (including through a symlink).
nl='
'
cr=$(printf '\r')
tmp_parent=${TMPDIR:-/tmp}
case $tmp_parent in
  /*) ;;
  *) tmp_parent=./$tmp_parent ;;
esac
tmp_parent=$(cd -- "$tmp_parent" && pwd -P && printf '.') || dcb_die 'stage: cannot enter TMPDIR'
TMPDIR=${tmp_parent%"$nl."}
case $TMPDIR in
  *"$nl"* | *"$cr"*) dcb_die 'stage: TMPDIR path must not contain a newline or carriage return' ;;
esac
# Check physical ancestors without relying on Git discovery. A .git file,
# directory or symlink marks a boundary without needing to read its contents.
ancestor=$(pwd -P && printf '.') || dcb_die 'stage: cannot resolve working directory'
ancestor=${ancestor%"$nl."}
while :; do
  case $TMPDIR in
    "$ancestor" | "${ancestor%/}"/*)
      marker="${ancestor%/}/.git"
      if [ -e "$marker" ] || [ -L "$marker" ]; then
        dcb_die 'stage: TMPDIR must be outside the project worktree'
      fi
      ;;
  esac
  [ "$ancestor" != / ] || break
  ancestor=${ancestor%/*}
  ancestor=${ancestor:-/}
done
export TMPDIR

staging=
work=
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
work=$(dcb_tmpdir) || exit 1
policy="$work/policy.conf"
if ! [ -f "$input" ] || ! cat < "$input" > "$policy"; then
  dcb_die 'stage: cannot read policy'
fi
dcb_policy_validate "$policy" || dcb_die 'stage: invalid policy'
mode=$(dcb_policy_get "$policy" mode)
agents=$(dcb_policy_list "$policy" agent)
lang=$(dcb_policy_get "$policy" language)
case $lang in
  pt | pt-*) template_lang=pt-BR ;;
  en*) template_lang=en ;;
  *)
    template_lang=en
    printf 'warn lang_fallback %s\n' "$lang" >&2
    ;;
esac

staging=$(dcb_tmpdir) || exit 1
staging_path=$(cd -- "$staging" && pwd -P) || exit 1
# Renderers and generators also use dcb_tmpdir. Their working files stay out of the stage.
TMPDIR=$work
templates="$script_dir/../templates"
plan="$work/plan"
artifacts="$work/artifacts"
: > "$plan"
: > "$artifacts"

# Whitespace cannot occur in a manifest path. Also reject alternate spellings that
# normalize to another path on Windows or when interpreted by the shell.
canonical_path() {
  case $2 in
    '' | *[!A-Za-z0-9._/-]*) return 1 ;;
  esac
  case /$2/ in
    *//* | *./*) return 1 ;;
  esac
  dcb_is_safe_path "$1" "$2"
}

check_output() {
  canonical_path "$staging" "$1" || dcb_die "stage: unsafe output path $1"
  case "${1%%/*}" in
    .[Dd][Cc][Bb]-* | .[Oo][Rr][Ii][Gg])
      dcb_die "stage: reserved output path $1"
      ;;
  esac
}

# Validate the complete template plan before writing any of its outputs.
check_output docs/ai/policy.conf
tab=$(printf '\t')
while IFS=" $tab" read -r template rel condition ownership extra || [ -n "$template" ]; do
  case $template in
    '' | '#'*) continue ;;
  esac
  [ -z "$extra" ] || dcb_die 'stage: invalid template manifest row'
  check_output "$rel"
  case $ownership in
    managed | seed | block) ;;
    *) dcb_die "stage: invalid ownership for $rel" ;;
  esac
  case $template in
    common:*) src="common/${template#common:}" ;;
    *) src="$template_lang/$template" ;;
  esac
  canonical_path "$templates" "$src" || dcb_die "stage: unsafe template path $src"
  case $condition in
    always) ;;
    build) [ "$mode" = build ] || continue ;;
    claude | codex | cursor)
      case "$nl$agents$nl" in
        *"$nl$condition$nl"*) ;;
        *) continue ;;
      esac
      ;;
    *) dcb_die "stage: invalid template condition for $rel" ;;
  esac
  [ -f "$templates/$src" ] || dcb_die "stage: missing template $src"
  printf '%s %s %s\n' "$src" "$rel" "$ownership" >> "$plan"
done < "$templates/manifest.txt"

for required in AGENTS.md docs/ai/README.md; do
  awk -v required="$required" '$2 == required { found = 1; exit } END { exit !found }' < "$plan" ||
    dcb_die "stage: required template output $required is missing from the selected manifest rows"
done

check_size() {
  size=$(wc -c < "$staging/$1")
  [ "$size" -le "$2" ] ||
    dcb_die "stage: $1 exceeds $2 bytes; shorten production/forbid_rule values in the policy"
}

while read -r src rel ownership; do
  case $rel in
    */*) mkdir -p "$staging/${rel%/*}" ;;
  esac
  case $src in
    common/*.sh)
      cp -p "$templates/$src" "$staging/$rel"
      chmod 0755 "$staging/$rel"
      ;;
    common/*) cp -p "$templates/$src" "$staging/$rel" ;;
    *) sh "$script_dir/render.sh" "$templates/$src" "$policy" < /dev/null > "$staging/$rel" ;;
  esac
  printf '%s %s\n' "$ownership" "$rel" >> "$artifacts"
  case $rel in
    AGENTS.md) check_size "$rel" 6144 ;;
    docs/ai/README.md) check_size "$rel" 8192 ;;
  esac
done < "$plan"

run_generator() {
  generator=$1
  shift
  rc=0
  sh "$script_dir/$generator" "$policy" "$staging" "$@" < /dev/null > "$work/facts" || rc=$?
  while IFS= read -r fact || [ -n "$fact" ]; do
    case $fact in
      'gap '* | 'skip '*)
        if printf '%s\n' "$fact" | grep -Eqx '(gap|skip) [a-z0-9-]+ [a-z0-9-]+'; then
          printf '%s\n' "$fact" >&2
        elif [ "$rc" -eq 0 ]; then
          dcb_die "stage: $generator returned an invalid fact"
        fi
        ;;
      'wrote '*)
        [ "$rc" -eq 0 ] || continue
        wrote=${fact#wrote }
        check_output "$wrote"
        [ -f "$staging/$wrote" ] || dcb_die "stage: $generator did not write $wrote"
        case $wrote in
          .cursorignore) owner=block ;;
          *) owner=managed ;;
        esac
        printf '%s %s\n' "$owner" "$wrote" >> "$artifacts"
        ;;
      *) [ "$rc" -ne 0 ] || dcb_die "stage: $generator returned an invalid fact" ;;
    esac
  done < "$work/facts"
  [ "$rc" -eq 0 ] || dcb_die "stage: $generator failed (status $rc)"
}

while IFS= read -r agent; do
  run_generator "gen-$agent.sh"
done <<EOF_AGENTS
$agents
EOF_AGENTS
run_generator gen-githooks.sh "$@"

check_output docs/ai/policy.conf
mkdir -p "$staging/docs/ai"
cp "$policy" "$staging/docs/ai/policy.conf"
printf '%s\n' 'managed docs/ai/policy.conf' >> "$artifacts"

# Duplicates are ambiguous, including case collisions on case-insensitive filesystems.
awk 'seen[tolower($2)]++ { exit 1 }' < "$artifacts" || dcb_die 'stage: duplicate artifact path'
[ ! -e "$staging/.dcb-manifest" ] && [ ! -L "$staging/.dcb-manifest" ] ||
  dcb_die 'stage: manifest path already exists'
sort -k 2,2 "$artifacts" > "$staging/.dcb-manifest"
printf '%s\n' "$staging_path"
staging=
