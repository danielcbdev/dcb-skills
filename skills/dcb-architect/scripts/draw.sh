#!/bin/sh
# Check the description of the diagram in a design document and draw it: as Mermaid text between the
# diagram marks of the document or, with --pdf, as a page and a PDF in .dcb-architect/.
# Usage: draw.sh ROOT PATH [--pdf]
# PATH is relative to ROOT. Without --pdf only the text between the marks changes; with it, the
# document stays as it is. Never stages or commits.
# Output: draw=done, pages= and mermaid=updated|same; with --pdf draw=done, pages=, html=,
# pdf=<path>|none and pdf_reason=no-browser|failed|timeout. Or draw=refused, and reason= or
# problem.<i>=line <n>: <text>, with lines counted inside the description.
# Reasons: position (only without --pdf), unsafe, not-markdown, secret, ignored, missing, oversized,
# not-a-design, damaged; only with --pdf: outdated, symlink, not-a-folder, foreign, tracked.
# Exit: 0 done, also without a PDF; 1 invalid root or policy, or a failure; 2 usage; 4 a Git
# operation is in progress; 5 refused, with nothing changed. When a failed write leaves the document
# damaged, stderr has the path of its complete text, which stays in the temporary folder.
#
# DCB_LEARN_TIMEOUT is the time limit of the browser in seconds (1 to 300, default 30). How it runs,
# without network, is in dcb_learn_print_pdf (lib/learn.sh).
set -eu

case $0 in */*) script_dir=${0%/*} ;; *) script_dir=. ;; esac
DCB_LIB=$(CDPATH='' cd -- "$script_dir/lib" && pwd -P) || exit 1
# shellcheck source=lib/common.sh
# shellcheck disable=SC1091
. "$DCB_LIB/common.sh"
# shellcheck source=lib/policy.sh
# shellcheck disable=SC1091
. "$DCB_LIB/policy.sh"
# shellcheck source=lib/git-ops.sh
# shellcheck disable=SC1091
. "$DCB_LIB/git-ops.sh"
# shellcheck source=lib/secret-paths.sh
# shellcheck disable=SC1091
. "$DCB_LIB/secret-paths.sh"
# shellcheck source=lib/learn.sh
# shellcheck disable=SC1091
. "$DCB_LIB/learn.sh"
# shellcheck source=lib/architect.sh
# shellcheck disable=SC1091
. "$DCB_LIB/architect.sh"

usage() {
  dcb_die 'draw: usage: draw.sh ROOT PATH [--pdf]' 2
}

# refuse REASON: report and stop. Nothing in the project has changed before any call.
refuse() {
  dcb_kv draw refused
  dcb_kv reason "$1"
  exit 5
}

pdf=no
case $# in
  2) [ "$2" != --pdf ] || usage ;;
  3)
    [ "$3" = --pdf ] || usage
    pdf=yes
    ;;
  *) usage ;;
esac
path=$2
limit=${DCB_LEARN_TIMEOUT:-30}
if [ "$pdf" = yes ]; then
  case $limit in *[!0-9]* | ????*) limit=0 ;; esac
  [ "$limit" -ge 1 ] && [ "$limit" -le 300 ] || dcb_die 'draw: DCB_LEARN_TIMEOUT must be 1 to 300 seconds'
fi
dcb_learn_open "$1" draw
root=$DCB_GIT_ROOT

dcb_architect_position
if ! dcb_git_no_operation; then exit 4; fi
# The PDF is made from the document at any time, and Git never sees it.
[ "$pdf" = yes ] || [ "$DCB_ARCH_WRITE" = yes ] || refuse position

tmp=
work=
# shellcheck disable=SC2317,SC2329
clean() {
  [ -z "$tmp" ] || rm -rf -- "$tmp" || :
  dcb_learn_drop "$work"
}
trap clean EXIT
trap 'exit 1' HUP INT TERM
tmp=$(dcb_tmpdir) || dcb_die 'draw: cannot create a temporary directory'

# --- the document ---------------------------------------------------------------------------------
# It is read once: everything below works on that copy.
reason=$(dcb_architect_path_reason "$path" "$tmp") || exit 1
[ -z "$reason" ] || refuse "$reason"
file=$root/$(dcb_architect_normal_path "$path")
[ -f "$file" ] || refuse missing
head -c 65537 < "$file" > "$tmp/old" || dcb_die 'draw: cannot read the document'
size=$(wc -c < "$tmp/old")
[ "$size" -le 65536 ] || refuse oversized
# Without its NUL bytes, which not every awk can read. A document that has one is damaged.
fields=$(tr -d '\r\000' < "$tmp/old" | dcb_architect_head) || dcb_die 'draw: cannot read the document'
[ "$fields" != invalid ] || refuse not-a-design
[ "$(tr -d '\000' < "$tmp/old" | wc -c)" -eq "$size" ] || refuse damaged

# The line of each mark. A mark counts only when it is alone on its line, wherever that is. The
# description ends at the first "-->" after its mark; any other comment may end like that too. The
# open mark leaves the document at the approval.
lines=$(awk '
  function mark(name) {
    at[name] = NR
    times[name]++
  }
  { sub(/\r$/, "") }
  $0 == "<!-- dcb-architect:design -->" { mark("design") }
  $0 == "<!-- dcb-architect:map" { mark("map") }
  $0 == "-->" && times["map"] && !times["stop"] { mark("stop") }
  $0 == "<!-- dcb-architect:diagram:start -->" { mark("start") }
  $0 == "<!-- dcb-architect:diagram:end -->" { mark("end") }
  $0 == "<!-- dcb-architect:open -->" { mark("open") }
  END {
    n = split("design map stop start end", name, " ")
    for (i = 1; i <= n; i++)
      if (times[name[i]] != 1 || (i > 1 && at[name[i]] < at[name[i - 1]])) damaged = 1
    if (times["open"] > 1 || (times["open"] && at["open"] < at["end"])) damaged = 1
    if (damaged) print "damaged"
    else print at["map"], at["stop"], at["start"], at["end"]
  }
' "$tmp/old") || dcb_die 'draw: cannot read the document'
[ "$lines" != damaged ] || refuse damaged
read -r map stop start end << EOF_LINES
$lines
EOF_LINES
# 1 when the start mark ends in CRLF. Not asked to awk: the one of Git Bash drops the CR of a line
# before the program sees it.
crlf=$(tail -n "+$start" "$tmp/old" | head -n 1 | tr -dc '\r' | wc -c)

# --- the drawing ----------------------------------------------------------------------------------
awk -v after="$map" -v before="$stop" 'NR > after && NR < before' "$tmp/old" > "$tmp/description" ||
  dcb_die 'draw: cannot read the description'
rc=0
DCB_MAP_FORMAT=mermaid awk -f "$DCB_LIB/map.awk" -f "$DCB_LIB/mermaid.awk" \
  < "$tmp/description" > "$tmp/drawing" || rc=$?
[ "$rc" -eq 0 ] || [ "$rc" -eq 5 ] || dcb_die 'draw: cannot draw the description'
# The description is inside a comment, which map.awk does not know: a browser ends one at "--!>" too.
# These problems and those of map.awk are one list, by line.
{
  awk 'index($0, "-->") || index($0, "--!>") { print NR ": a text cannot hold --> or --!>, which end the comment" }' \
    "$tmp/description"
  [ "$rc" -eq 0 ] || sed 's/^problem\.[0-9]*=line //' "$tmp/drawing"
} | sort -n | awk 'NR <= 20 { printf "problem.%d=line %s\n", NR, $0 }' > "$tmp/problems"
if [ "$rc" -ne 0 ] || [ -s "$tmp/problems" ]; then
  dcb_kv draw refused
  cat "$tmp/problems"
  exit 5
fi
# The title of a page is its only line that starts with "**".
pages=$(grep -c '^[*][*]' "$tmp/drawing") || dcb_die 'draw: cannot count the pages'

# --- the document again ---------------------------------------------------------------------------
if [ "$pdf" = no ]; then
  {
    head -n "$start" "$tmp/old" &&
      if [ "$crlf" -eq 1 ]; then awk '{ printf "%s\r\n", $0 }' "$tmp/drawing"; else cat "$tmp/drawing"; fi &&
      tail -n "+$end" "$tmp/old"
  } > "$tmp/new" || dcb_die 'draw: cannot make the new document'
  # scan.sh calls a larger document invalid.
  [ "$(wc -c < "$tmp/new")" -le 65536 ] || refuse oversized
  mermaid=same
  if ! cmp -s "$tmp/old" "$tmp/new"; then
    mermaid=updated
    # Somebody may have edited or replaced the document since it was read. A signal from here on would
    # leave half a document, which Git may not have yet.
    trap '' HUP INT TERM
    reason=$(dcb_architect_path_reason "$path" "$tmp") || exit 1
    if [ -n "$reason" ] || [ ! -f "$file" ] || ! cmp -s "$tmp/old" "$file"; then
      dcb_die 'draw: the document changed in the meantime: nothing was written'
    fi
    # Written in place, which keeps the permissions and the hard links of the document. The cp of
    # busybox makes a new file instead.
    if ! cat "$tmp/new" > "$file"; then
      { cat "$tmp/old" > "$file"; } 2> /dev/null || :
      if cmp -s "$tmp/old" "$file"; then
        dcb_die 'draw: cannot write the document: it was not changed, and you can try again'
      fi
      # $tmp/old is the only complete text now, and clean must not remove it.
      kept=$tmp
      tmp=
      for part in "$kept"/*; do
        [ "$part" = "$kept/old" ] || rm -f -- "$part" || :
      done
      # TMPDIR may be relative.
      full=$(CDPATH='' cd -- "$kept" && pwd -P) || full=$kept
      dcb_die "draw: the document is damaged: its complete text is in $full/old"
    fi
  fi
  dcb_kv draw 'done'
  dcb_kv pages "$pages"
  dcb_kv mermaid "$mermaid"
  exit 0
fi

# --- the PDF --------------------------------------------------------------------------------------
awk -v after="$start" -v before="$end" 'NR > after && NR < before { sub(/\r$/, ""); print }' "$tmp/old" |
  cmp -s - "$tmp/drawing" || refuse outdated
state=$(dcb_learn_study_state) || dcb_die 'draw: cannot read .dcb-architect'
case $state in unusable*) refuse "${state#* }" ;; esac

read -r _ _ date recorded _ << EOF_FIELDS
$fields
EOF_FIELDS
commit=
if [ "$recorded" != none ]; then
  # The commit may be gone after a rebase.
  commit=$(dcb_git rev-parse --verify --quiet --short "$recorded^{commit}") ||
    commit=$(printf '%s\n' "$recorded" | cut -c1-7)
fi
# An inherited DCB_MAP_FORMAT would give an empty page.
DCB_MAP_FORMAT='' DCB_MAP_DATE=$date DCB_MAP_COMMIT=$commit \
  awk -f "$DCB_LIB/map.awk" < "$tmp/description" > "$tmp/map.html" || dcb_die 'draw: cannot draw the page'

dir=$root/$DCB_LEARN_DIR
[ "$state" = present ] || dcb_learn_make_folder || dcb_die 'draw: cannot read .dcb-architect'
for old in "$dir"/tmp.??????; do
  if [ -d "$old" ] && [ ! -L "$old" ]; then rm -rf -- "$old"; fi
done
work=$(mktemp -d "$dir/tmp.XXXXXX") || dcb_die 'draw: cannot create a folder in .dcb-architect'
cp -- "$tmp/map.html" "$work/map.html"
cp -- "$tmp/map.html" "$work/page.html"
# From here an old PDF would not match the page.
rm -f -- "$dir/map.pdf"
mv -f -- "$work/page.html" "$dir/map.html"

dcb_learn_print_pdf "$work" "$limit"
if [ -z "$DCB_LEARN_PDF_REASON" ]; then mv -f -- "$work/map.pdf" "$dir/map.pdf"; fi

dcb_kv draw 'done'
dcb_kv pages "$pages"
dcb_kv html "$dir/map.html"
if [ -z "$DCB_LEARN_PDF_REASON" ]; then dcb_kv pdf "$dir/map.pdf"; else dcb_kv pdf none; fi
dcb_kv pdf_reason "$DCB_LEARN_PDF_REASON"
