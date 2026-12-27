#!/bin/sh
# Draw .dcb-learn/map.txt as map.html and, with an installed browser, as map.pdf.
# Usage: map.sh ROOT
# Output: map=done, pages=, html=, pdf=<path>|none, pdf_reason=no-browser|failed|timeout; or
# map=refused with reason= or problem.<i>=line <n>: <text>.
# Exit: 0 done, also without a PDF; 1 error; 2 usage; 5 refused, with nothing changed.
#
# DCB_LEARN_TIMEOUT is the time limit of the browser in seconds (1 to 300, default 30). How it runs,
# without network, is in dcb_learn_print_pdf (lib/learn.sh).
set -eu

case $0 in */*) script_dir=${0%/*} ;; *) script_dir=. ;; esac
DCB_LIB=$(CDPATH='' cd -- "$script_dir/lib" && pwd -P) || exit 1
# shellcheck source=lib/common.sh
# shellcheck disable=SC1091
. "$DCB_LIB/common.sh"
# shellcheck source=lib/git-ops.sh
# shellcheck disable=SC1091
. "$DCB_LIB/git-ops.sh"
# shellcheck source=lib/learn.sh
# shellcheck disable=SC1091
. "$DCB_LIB/learn.sh"

[ "$#" -eq 1 ] || dcb_die 'map: usage: map.sh ROOT' 2
limit=${DCB_LEARN_TIMEOUT:-30}
case $limit in '' | *[!0-9]* | ????*) limit=0 ;; esac
[ "$limit" -ge 1 ] && [ "$limit" -le 300 ] || dcb_die 'map: DCB_LEARN_TIMEOUT must be 1 to 300 seconds'
dcb_learn_open "$1" map
dir=$DCB_GIT_ROOT/.dcb-learn

# refuse REASON: report and stop. Nothing has been written before any call.
refuse() {
  dcb_kv map refused
  dcb_kv reason "$1"
  exit 5
}

state=$(dcb_learn_study_state) || dcb_die 'map: cannot read the study folder'
case $state in
  absent) refuse absent ;;
  unusable*) refuse "${state#* }" ;;
esac
[ -f "$dir/map.txt" ] || refuse missing

# The page and the browser's profile are made in a private folder of the study.
work=
drawn=
# shellcheck disable=SC2317,SC2329
clean() {
  [ -z "$drawn" ] || rm -rf -- "$drawn" || :
  dcb_learn_drop "$work"
}
trap clean EXIT
trap 'exit 1' HUP INT TERM

commit=$(dcb_git rev-parse --verify --quiet --short 'HEAD^{commit}') || commit=
today=${DCB_TODAY:-$(date +%Y-%m-%d)}
drawn=$(dcb_tmpdir) || dcb_die 'map: cannot create a temporary directory'
rc=0
# An inherited DCB_MAP_FORMAT would give an empty page.
DCB_MAP_FORMAT='' DCB_MAP_DATE=$today DCB_MAP_COMMIT=$commit \
  awk -f "$DCB_LIB/map.awk" < "$dir/map.txt" > "$drawn/map.html" || rc=$?
if [ "$rc" -eq 5 ]; then
  dcb_kv map refused
  cat "$drawn/map.html"
fi
if [ "$rc" -ne 0 ]; then
  [ "$rc" -eq 5 ] || dcb_die 'map: cannot draw the description'
  exit 5
fi

for old in "$dir"/tmp.??????; do
  if [ -d "$old" ] && [ ! -L "$old" ]; then rm -rf -- "$old"; fi
done
work=$(mktemp -d "$dir/tmp.XXXXXX") || dcb_die 'map: cannot create a folder in .dcb-learn'
mv -- "$drawn/map.html" "$work/map.html"
rmdir -- "$drawn"
drawn=

# From here an old PDF would not match the page.
rm -f -- "$dir/map.pdf"
cp -- "$work/map.html" "$work/page.html"
mv -f -- "$work/page.html" "$dir/map.html"

dcb_learn_print_pdf "$work" "$limit"
if [ -z "$DCB_LEARN_PDF_REASON" ]; then mv -f -- "$work/map.pdf" "$dir/map.pdf"; fi

dcb_kv map 'done'
dcb_kv pages "$(grep -c '^<section>' "$dir/map.html")"
dcb_kv html "$dir/map.html"
if [ -z "$DCB_LEARN_PDF_REASON" ]; then dcb_kv pdf "$dir/map.pdf"; else dcb_kv pdf none; fi
dcb_kv pdf_reason "$DCB_LEARN_PDF_REASON"
