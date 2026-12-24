#!/bin/sh
# Draw .dcb-learn/map.txt as map.html and, with an installed browser, as map.pdf.
# Usage: map.sh ROOT
# Output: map=done, pages=, html=, pdf=<path>|none, pdf_reason=no-browser|failed|timeout; or
# map=refused with reason= or problem.<i>=line <n>: <text>.
# Exit: 0 done, also without a PDF; 1 error; 2 usage; 5 refused, with nothing changed.
#
# The browser is the only program started besides Git and the utilities of spec 02. It runs
# headless, with a profile of its own that is deleted afterwards, without the user's keychain, and
# with flags that leave it without network. DCB_LEARN_TIMEOUT is its time limit in seconds (1 to
# 300, default 30).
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

# The page and the browser's profile are made in a private folder of the study. It is inside the
# project because some packaged browsers cannot read the system's temporary folder.
browser_pid=
work=
drawn=
# shellcheck disable=SC2317,SC2329
clean() {
  if [ -n "$browser_pid" ]; then kill -9 "$browser_pid" 2> /dev/null || :; fi
  [ -z "$drawn" ] || rm -rf -- "$drawn" || :
  [ -n "$work" ] || return 0
  # A process that is still ending may add a file while the folder is being removed.
  rm -rf -- "$work" 2> /dev/null || { sleep 1; rm -rf -- "$work"; } || :
}
trap clean EXIT
trap 'exit 1' HUP INT TERM

commit=$(dcb_git rev-parse --verify --quiet --short 'HEAD^{commit}') || commit=
today=${DCB_TODAY:-$(date +%Y-%m-%d)}
drawn=$(dcb_tmpdir) || dcb_die 'map: cannot create a temporary directory'
rc=0
DCB_MAP_DATE=$today DCB_MAP_COMMIT=$commit awk -f "$DCB_LIB/map.awk" < "$dir/map.txt" > "$drawn/map.html" || rc=$?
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

os=$(dcb_os)
reason=
if browser=$(dcb_learn_find_browser "$os"); then
  url=$(dcb_learn_file_url "$work/map.html" "$os") || dcb_die 'map: cannot make the address of the page'
  "$browser" --headless --disable-gpu --no-first-run --no-default-browser-check \
    --user-data-dir="$work/profile" --use-mock-keychain --password-store=basic \
    --disable-extensions --disable-sync --disable-default-apps --disable-breakpad \
    --disable-background-networking --disable-component-update \
    --host-resolver-rules='MAP * ~NOTFOUND' --proxy-server=127.0.0.1:9 \
    --proxy-bypass-list='<-loopback>' \
    --no-pdf-header-footer --print-to-pdf="$work/map.pdf" "$url" \
    < /dev/null > /dev/null 2>&1 &
  browser_pid=$!
  waited=0
  while kill -0 "$browser_pid" 2> /dev/null; do
    if [ "$waited" -ge "$limit" ]; then
      reason='timeout'
      kill "$browser_pid" 2> /dev/null || :
      sleep 1
      kill -9 "$browser_pid" 2> /dev/null || :
      break
    fi
    sleep 1
    waited=$((waited + 1))
  done
  rc=0
  wait "$browser_pid" 2> /dev/null || rc=$?
  browser_pid=
  if [ -z "$reason" ]; then
    if [ "$rc" -eq 0 ] && [ -f "$work/map.pdf" ] && [ ! -L "$work/map.pdf" ] &&
      [ "$(head -n 1 "$work/map.pdf" | cut -c1-5)" = '%PDF-' ]; then
      mv -f -- "$work/map.pdf" "$dir/map.pdf"
    else
      reason=failed
    fi
  fi
else
  reason=no-browser
fi

dcb_kv map 'done'
dcb_kv pages "$(grep -c '^<section>' "$dir/map.html")"
dcb_kv html "$dir/map.html"
if [ -z "$reason" ]; then dcb_kv pdf "$dir/map.pdf"; else dcb_kv pdf none; fi
dcb_kv pdf_reason "$reason"
