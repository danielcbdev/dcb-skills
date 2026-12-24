# shellcheck shell=sh
# Shared functions of the dcb-learn scripts. Load common.sh, policy.sh, git-ops.sh and
# secret-paths.sh first. Sourcing only defines functions and constants.

# Files of the study folder. The first three are read or written as text.
DCB_LEARN_TEXTS="progress.md summary.md map.txt"
DCB_LEARN_FILES=".gitignore $DCB_LEARN_TEXTS summary-previous.md map.html map.pdf"
# The folder itself, at the root of the work tree.
DCB_LEARN_DIR=.dcb-learn
# The process of a browser that is still running. Empty from the start, so that dcb_learn_drop never
# ends the process of an inherited value.
DCB_LEARN_BROWSER_PID=

# dcb_learn_open ROOT OP: set the hardened Git context of dcb_git for a read-only use that does not
# need a policy (dcb_git_setup requires one). Inherited command-scope configuration is dropped.
# Sets DCB_GIT_ROOT. Dies when ROOT is not the top level of a work tree.
dcb_learn_open() {
  # Read by the messages of git-ops.sh.
  # shellcheck disable=SC2034
  dcb_git_op=$2
  dcb_git_use_worktree_environment
  unset GIT_INDEX_FILE GIT_IMPLICIT_WORK_TREE GIT_OBJECT_DIRECTORY GIT_ALTERNATE_OBJECT_DIRECTORIES
  unset GIT_NAMESPACE GIT_QUARANTINE_PATH GIT_CONFIG_PARAMETERS GIT_CONFIG_COUNT GIT_PREFIX
  unset GIT_INTERNAL_SUPER_PREFIX GIT_SHALLOW_FILE GIT_REPLACE_REF_BASE GIT_GRAFT_FILE
  unset GIT_ATTR_SOURCE GIT_LITERAL_PATHSPECS GIT_GLOB_PATHSPECS GIT_NOGLOB_PATHSPECS
  unset GIT_ICASE_PATHSPECS GIT_EXTERNAL_DIFF GIT_DIFF_OPTS
  GIT_NO_LAZY_FETCH=1
  GIT_NO_REPLACE_OBJECTS=1
  GIT_OPTIONAL_LOCKS=0
  LC_ALL=C
  export GIT_NO_LAZY_FETCH GIT_NO_REPLACE_OBJECTS GIT_OPTIONAL_LOCKS LC_ALL

  DCB_GIT_ROOT=$(dcb_physical_dir "$1" 2> /dev/null) || dcb_die "$2: root must be a directory"
  dcb_git_has_worktree_marker "$DCB_GIT_ROOT" ||
    dcb_die "$2: root must be the top level of a Git work tree"
  dcb_git_top=$(dcb_repo_root "$DCB_GIT_ROOT") || exit 1
  [ "$dcb_git_top" = "$DCB_GIT_ROOT" ] ||
    dcb_die "$2: root must be the top level of a Git work tree"
}

# dcb_learn_filter SECRETS EXCEPTIONS: read one path per line and print "S PATH" for a secret path
# or "- PATH" for any other. One awk process for the whole list: the per-path function
# dcb_is_secret_path is the reference and a unit test compares the answers. Patterns hold only
# letters, digits and - _ . / * (validated policy or the base list), so "*" is the only wildcard,
# and as in a shell pattern it also matches "/".
dcb_learn_filter() {
  [ -f "$1" ] && [ -r "$1" ] && [ -f "$2" ] && [ -r "$2" ] || return 1
  LC_ALL=C awk '
    function regex(p,   out, i, c) {
      out = ""
      for (i = 1; i <= length(p); i++) {
        c = substr(p, i, 1)
        if (c == "*") out = out ".*"
        else if (c == ".") out = out "[.]"
        else out = out c
      }
      return "^(.*/)?" out "$"
    }
    FILENAME == ARGV[1] {
      if ($0 == "") next
      secret[++ns] = regex($0)
      if (substr($0, 1, 3) == "**/") secret[++ns] = regex(substr($0, 4))
      next
    }
    FILENAME == ARGV[2] {
      if ($0 == "") next
      except[++ne] = regex($0)
      if (substr($0, 1, 3) == "**/") except[++ne] = regex(substr($0, 4))
      next
    }
    {
      hit = 0
      for (i = 1; i <= ns; i++) if ($0 ~ secret[i]) { hit = 1; break }
      if (hit) for (i = 1; i <= ne; i++) if ($0 ~ except[i]) { hit = 0; break }
      print (hit ? "S " : "- ") $0
    }
  ' "$1" "$2" -
}

# dcb_learn_study_state: print "absent", "present" or "unusable REASON" for DCB_LEARN_DIR in
# DCB_GIT_ROOT. Reasons: symlink, not-a-folder, foreign, tracked, oversized. Nothing is written.
dcb_learn_study_state() (
  dir=$DCB_GIT_ROOT/$DCB_LEARN_DIR
  if [ -L "$dir" ]; then
    printf '%s\n' 'unusable symlink'
    return 0
  fi
  tracked=$(dcb_git ls-files -- "$DCB_LEARN_DIR") || return 1
  if [ -n "$tracked" ]; then
    printf '%s\n' 'unusable tracked'
    return 0
  fi
  if [ ! -e "$dir" ]; then
    printf '%s\n' absent
    return 0
  fi
  if [ ! -d "$dir" ]; then
    printf '%s\n' 'unusable not-a-folder'
    return 0
  fi
  # An empty folder is what an interrupted study.sh leaves.
  content=$(ls -A -- "$dir") || return 1
  if [ -z "$content" ]; then
    printf '%s\n' absent
    return 0
  fi
  for name in $DCB_LEARN_FILES; do
    if [ -L "$dir/$name" ]; then
      printf '%s\n' 'unusable symlink'
      return 0
    fi
    if [ -e "$dir/$name" ] && [ ! -f "$dir/$name" ]; then
      printf '%s\n' 'unusable foreign'
      return 0
    fi
  done
  if [ ! -f "$dir/.gitignore" ] || [ "$(wc -c < "$dir/.gitignore")" -gt 3 ] ||
    [ "$(tr -d '\r' < "$dir/.gitignore")" != '*' ]; then
    printf '%s\n' 'unusable foreign'
    return 0
  fi
  for name in $DCB_LEARN_TEXTS; do
    if [ -f "$dir/$name" ] && [ "$(wc -c < "$dir/$name")" -gt 65536 ]; then
      printf '%s\n' 'unusable oversized'
      return 0
    fi
  done
  printf '%s\n' present
)

# dcb_learn_make_folder: create DCB_LEARN_DIR and the .gitignore that hides it from Git. Its state
# must be absent. Dies when something cannot be written; returns 1 when the new folder cannot be read.
dcb_learn_make_folder() {
  _dl_new=$DCB_GIT_ROOT/$DCB_LEARN_DIR
  # mkdir does not follow a symlink at the last component and fails if something appeared.
  [ -d "$_dl_new" ] || mkdir -- "$_dl_new" || dcb_die "$dcb_git_op: cannot create $DCB_LEARN_DIR"
  printf '*\n' > "$_dl_new/.gitignore" || dcb_die "$dcb_git_op: cannot write $DCB_LEARN_DIR/.gitignore"
  _dl_state=$(dcb_learn_study_state) || return 1
  [ "$_dl_state" = present ] || dcb_die "$dcb_git_op: the new folder is not usable: $_dl_state"
}

# dcb_learn_browsers OS: print the browsers that can convert a page, in order of preference, one
# per line: absolute paths for installed applications, plain names to look up on PATH.
dcb_learn_browsers() {
  case $1 in
    macos)
      for _dl_dir in /Applications "${HOME:-/nonexistent}/Applications"; do
        for _dl_app in 'Google Chrome' Chromium 'Microsoft Edge' 'Brave Browser'; do
          printf '%s/%s.app/Contents/MacOS/%s\n' "$_dl_dir" "$_dl_app" "$_dl_app"
        done
      done
      ;;
    windows)
      for _dl_dir in '/c/Program Files' '/c/Program Files (x86)' "${HOME:-/nonexistent}/AppData/Local"; do
        printf '%s/%s\n' "$_dl_dir" Google/Chrome/Application/chrome.exe
        printf '%s/%s\n' "$_dl_dir" Microsoft/Edge/Application/msedge.exe
        printf '%s/%s\n' "$_dl_dir" BraveSoftware/Brave-Browser/Application/brave.exe
        printf '%s/%s\n' "$_dl_dir" Chromium/Application/chrome.exe
      done
      return 0
      ;;
  esac
  printf '%s\n' google-chrome google-chrome-stable chromium chromium-browser microsoft-edge \
    microsoft-edge-stable brave-browser brave
}

# dcb_learn_find_browser OS: print the absolute path of the first browser that exists; 1 if none.
dcb_learn_find_browser() (
  list=$(dcb_learn_browsers "$1") || return 1
  while IFS= read -r candidate; do
    case $candidate in
      /*) ;;
      *) candidate=$(command -v "$candidate") || continue ;;
    esac
    case $candidate in
      /*)
        if [ -f "$candidate" ] && [ -x "$candidate" ]; then
          printf '%s\n' "$candidate"
          return 0
        fi
        ;;
    esac
  done << EOF_BROWSERS
$list
EOF_BROWSERS
  return 1
)

# dcb_learn_file_url PATH OS: print the file:// address of an absolute PATH, percent-encoded byte
# by byte. On Windows the browser needs the drive form (C:/dir), which pwd -W of Git Bash prints.
dcb_learn_file_url() (
  path=$1
  if [ "$2" = windows ]; then
    dir=$(cd -- "${path%/*}" && pwd -W) || return 1
    path=/$dir/${path##*/}
  fi
  printf 'file://'
  printf '%s' "$path" | LC_ALL=C od -An -v -tu1 | LC_ALL=C awk '
    {
      for (i = 1; i <= NF; i++) {
        b = $i + 0
        # Unreserved characters, "/" and ":" stay; everything else is encoded.
        if ((b >= 45 && b <= 58) || (b >= 65 && b <= 90) || (b >= 97 && b <= 122) || b == 95 || b == 126)
          printf "%c", b
        else
          printf "%%%02X", b
      }
    }
    END { print "" }'
)

# dcb_learn_print_pdf WORK LIMIT: convert WORK/map.html to WORK/map.pdf with an installed browser, in
# at most LIMIT seconds. Sets DCB_LEARN_PDF_REASON: empty when there is a PDF, otherwise no-browser,
# failed or timeout. While the browser runs, DCB_LEARN_BROWSER_PID is its process: the caller has
# dcb_learn_drop WORK in its EXIT trap. Call it directly, not in $(...).
#
# The browser is the only program started besides Git and the utilities of spec 02. It runs
# headless, with a profile of its own in WORK, without the user's keychain, and with flags that leave
# it without network. WORK is inside the project because some packaged browsers cannot read the
# system's temporary folder.
dcb_learn_print_pdf() {
  DCB_LEARN_PDF_REASON=
  _dl_os=$(dcb_os)
  if ! _dl_browser=$(dcb_learn_find_browser "$_dl_os"); then
    DCB_LEARN_PDF_REASON=no-browser
    return 0
  fi
  _dl_url=$(dcb_learn_file_url "$1/map.html" "$_dl_os") ||
    dcb_die "$dcb_git_op: cannot make the address of the page"
  "$_dl_browser" --headless --disable-gpu --no-first-run --no-default-browser-check \
    --user-data-dir="$1/profile" --use-mock-keychain --password-store=basic \
    --disable-extensions --disable-sync --disable-default-apps --disable-breakpad \
    --disable-background-networking --disable-component-update \
    --host-resolver-rules='MAP * ~NOTFOUND' --proxy-server=127.0.0.1:9 \
    --proxy-bypass-list='<-loopback>' \
    --no-pdf-header-footer --print-to-pdf="$1/map.pdf" "$_dl_url" \
    < /dev/null > /dev/null 2>&1 &
  DCB_LEARN_BROWSER_PID=$!
  _dl_waited=0
  while kill -0 "$DCB_LEARN_BROWSER_PID" 2> /dev/null; do
    if [ "$_dl_waited" -ge "$2" ]; then
      DCB_LEARN_PDF_REASON='timeout'
      kill "$DCB_LEARN_BROWSER_PID" 2> /dev/null || :
      sleep 1
      kill -9 "$DCB_LEARN_BROWSER_PID" 2> /dev/null || :
      break
    fi
    sleep 1
    _dl_waited=$((_dl_waited + 1))
  done
  _dl_rc=0
  wait "$DCB_LEARN_BROWSER_PID" 2> /dev/null || _dl_rc=$?
  DCB_LEARN_BROWSER_PID=
  [ -z "$DCB_LEARN_PDF_REASON" ] || return 0
  [ "$_dl_rc" -eq 0 ] && [ -f "$1/map.pdf" ] && [ ! -L "$1/map.pdf" ] &&
    [ "$(head -n 1 "$1/map.pdf" | cut -c1-5)" = '%PDF-' ] || DCB_LEARN_PDF_REASON=failed
}

# dcb_learn_drop WORK: end a browser that is still running and remove its folder. WORK is empty when
# there is no folder yet. Made for an EXIT trap: a failure here is not reported.
dcb_learn_drop() {
  if [ -n "$DCB_LEARN_BROWSER_PID" ]; then kill -9 "$DCB_LEARN_BROWSER_PID" 2> /dev/null || :; fi
  [ -n "$1" ] || return 0
  # A process that is still ending may add a file while the folder is being removed.
  rm -rf -- "$1" 2> /dev/null || { sleep 1; rm -rf -- "$1"; } || :
}
