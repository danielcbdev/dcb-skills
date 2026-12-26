#!/bin/sh
# Draw a reference example of a skill with the real browser of this machine and check the PDF.
# Usage: sh tests/pdf-smoke.sh dcb-learn|dcb-architect
# DCB_SH is the shell that runs the scripts of the skill (default: sh).
# Works in a temporary Git repository whose path has a space; never writes in this checkout.
# Exit: 0 only when the drawing script reports a pdf= file that starts with %PDF-; 1 otherwise;
# 2 usage.
set -eu

case $0 in */*) here=${0%/*} ;; *) here=. ;; esac
root=$(CDPATH='' cd -- "$here/.." && pwd -P)
shell=${DCB_SH:-sh}

skill=${1:-}
case $skill in
  dcb-learn | dcb-architect) ;;
  *)
    printf '%s\n' 'usage: sh tests/pdf-smoke.sh dcb-learn|dcb-architect' >&2
    exit 2
    ;;
esac
scripts=$root/skills/$skill/scripts

# example FILE START: the first fenced block of FILE that has a line starting with START.
example() {
  awk -v start="$2" '
    /^```/ {
      if (inside && found) { printf "%s", text; exit }
      inside = !inside
      found = 0
      text = ""
      next
    }
    inside { text = text $0 "\n"; if (index($0, start) == 1) found = 1 }
  ' "$1"
}

tmp=$(mktemp -d "${TMPDIR:-/tmp}/dcb-smoke.XXXXXX")
trap 'rm -rf -- "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
repo="$tmp/a project"
mkdir "$repo"
git -C "$repo" init -q

case $skill in
  dcb-learn)
    mkdir "$repo/.dcb-learn"
    printf '*\n' > "$repo/.dcb-learn/.gitignore"
    example "$root/skills/$skill/references/formats.md" 'box |' > "$repo/.dcb-learn/map.txt"
    out=$("$shell" "$scripts/map.sh" "$repo")
    ;;
  dcb-architect)
    doc=docs/specs/design.md
    "$shell" "$scripts/draft.sh" "$repo" "$doc" --use change
    example "$root/skills/$skill/references/diagram.md" 'words |' > "$tmp/description"
    awk -v description="$tmp/description" '
      { print }
      $0 == "<!-- dcb-architect:map" { while ((getline line < description) > 0) print line }
    ' "$repo/$doc" > "$tmp/design"
    cat "$tmp/design" > "$repo/$doc"
    "$shell" "$scripts/draw.sh" "$repo" "$doc"
    out=$("$shell" "$scripts/draw.sh" "$repo" "$doc" --pdf)
    ;;
esac
printf '%s\n' "$out"

pdf=$(printf '%s\n' "$out" | sed -n 's/^pdf=//p')
if [ -z "$pdf" ] || [ ! -f "$pdf" ] || [ "$(head -n 1 "$pdf" | cut -c1-5)" != '%PDF-' ]; then
  printf 'pdf-smoke: %s: no PDF\n' "$skill" >&2
  exit 1
fi
printf 'pdf-smoke: %s: PDF made\n' "$skill"
