#!/bin/sh
# Print what a design of this project needs to know, without writing in the project.
# Usage: scan.sh ROOT
# Output: KEY=VALUE lines. Files that match a secret path are listed by name and never opened.
# A repository without commits or files is not an error.
# Exit: 0 done; 1 invalid root or policy, or a Git failure; 2 usage; 4 a Git operation is in
# progress.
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

[ "$#" -eq 1 ] || dcb_die 'scan: usage: scan.sh ROOT' 2
dcb_learn_open "$1" scan
root=$DCB_GIT_ROOT

dcb_architect_position
if ! dcb_git_no_operation; then exit 4; fi

tmp=$(dcb_tmpdir) || dcb_die 'scan: cannot create a temporary directory'
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM
dcb_architect_secrets "$tmp"

# --- tracked files --------------------------------------------------------------------------------
# One path per line: a line break inside a name becomes "?", which no pattern can hold.
dcb_git ls-files -z > "$tmp/raw" || dcb_die 'scan: cannot list the tracked files'
tr '\n\000' '?\n' < "$tmp/raw" | sort -u > "$tmp/all"
dcb_learn_filter "$tmp/secrets" "$tmp/exceptions" < "$tmp/all" > "$tmp/marked" ||
  dcb_die 'scan: cannot check the secret paths'
sed -n 's/^S //p' "$tmp/marked" > "$tmp/secret"
sed -n 's/^- //p' "$tmp/marked" > "$tmp/files"

# --- design documents -----------------------------------------------------------------------------
# Tracked and untracked files that Git does not ignore. A name with a control character is left out,
# so that no other name stands for it. Secret paths and anything behind a symlink go before any file
# is opened.
dcb_git ls-files -z --cached --others --exclude-standard > "$tmp/raw" ||
  dcb_die 'scan: cannot list the files'
tr '\n\000' '\001\n' < "$tmp/raw" | awk '/[.]md$/ && !/[\001-\037\177]/' | sort -u > "$tmp/md"
dcb_learn_filter "$tmp/secrets" "$tmp/exceptions" < "$tmp/md" > "$tmp/marked" ||
  dcb_die 'scan: cannot check the secret paths'
sed -n 's/^- //p' "$tmp/marked" > "$tmp/list"
: > "$tmp/candidates"
while IFS= read -r path; do
  # Look for a symlink in the path and in every folder above it. dcb_is_safe_path would also refuse
  # names that a design can have, such as one with a backslash.
  part=$root
  rest=$path
  while [ -n "$rest" ]; do
    part=$part/${rest%%/*}
    [ ! -L "$part" ] || break
    case $rest in */*) rest=${rest#*/} ;; *) rest= ;; esac
  done
  if [ -z "$rest" ] && [ -f "$root/$path" ] && [ -r "$root/$path" ]; then
    printf '%s\n' "$path" >> "$tmp/candidates"
  fi
done < "$tmp/list"
# One process for all of them: the mark is in the first 12 lines.
DCB_ROOT=$root LC_ALL=C awk '
  {
    file = ENVIRON["DCB_ROOT"] "/" $0
    size = 0
    for (n = 1; n <= 12 && size <= 65536 && (getline line < file) > 0; n++) {
      size += length(line) + 1
      sub(/\r$/, "", line)
      if (line == "<!-- dcb-architect:design -->") {
        print
        break
      }
    }
    close(file)
  }
' "$tmp/candidates" > "$tmp/designs" || dcb_die 'scan: cannot read the documents'

# --- the repository -------------------------------------------------------------------------------
branch=$(dcb_git symbolic-ref --quiet --no-recurse HEAD) || branch=
head=$(dcb_git rev-parse --verify --quiet 'HEAD^{commit}') || head=
commit=
[ -z "$head" ] || commit=$(dcb_git rev-parse --short "$head") || dcb_die 'scan: cannot read HEAD'
status=$(dcb_git status --porcelain=v1 --untracked-files=normal) || dcb_die 'scan: cannot read the status'

# emit_list PLURAL SINGULAR MAX FILE: the total, then at most MAX items, control bytes as "?".
emit_list() {
  awk -v plural="$1" -v singular="$2" -v max="$3" '
    { gsub("[\001-\037\177]", "?") }
    { item[NR] = $0 }
    END {
      printf "%s=%d\n", plural, NR
      for (i = 1; i <= NR && i <= max; i++) printf "%s.%d=%s\n", singular, i, item[i]
    }
  ' < "$4"
}

dcb_kv root "$root"
dcb_kv branch "${branch#refs/heads/}"
dcb_kv head "$head"
dcb_kv commit "$commit"
if [ -n "$status" ]; then dcb_kv tree dirty; else dcb_kv tree clean; fi
dcb_kv records "$DCB_ARCH_RECORDS"
dcb_kv role "$DCB_ARCH_ROLE"
dcb_kv merged "$DCB_ARCH_MERGED"
dcb_kv write "$DCB_ARCH_WRITE"
dcb_kv language "$DCB_ARCH_LANGUAGE"
dcb_kv secret_source "$DCB_ARCH_SECRET_SOURCE"
dcb_kv secret_paths "$(tr '\n' ' ' < "$tmp/secrets" | sed 's/ $//')"
dcb_kv secret_exceptions "$(tr '\n' ' ' < "$tmp/exceptions" | sed 's/ $//')"
dcb_kv files "$(awk 'END { print NR }' "$tmp/files")"
awk '{ i = index($0, "/"); n[i ? substr($0, 1, i - 1) : "."]++ }
  END { for (f in n) printf "%d %s\n", n[f], f }' "$tmp/files" |
  sort -k1,1nr -k2 > "$tmp/folders"
emit_list folders folder 40 "$tmp/folders"
emit_list secrets secret 50 "$tmp/secret"
awk '/^docs\/ai\/decisions\/[0-9][0-9][0-9][0-9]-[^\/]*[.]md$/' "$tmp/files" > "$tmp/list"
emit_list decisions decision 50 "$tmp/list"
awk '/^docs\/ai\/questions\/[0-9][0-9][0-9][0-9]-[^\/]*[.]md$/' "$tmp/files" > "$tmp/list"
emit_list questions question 50 "$tmp/list"
awk '/^docs\/specs\/.*[.]md$/ && !/\/README[.]md$/' "$tmp/files" > "$tmp/list"
emit_list specs spec 50 "$tmp/list"
dcb_kv designs "$(awk 'END { print NR }' "$tmp/designs")"

# head_fields: read a document on stdin and print "STATUS USE COMMIT OPEN", or "invalid" when a
# line of its head is missing or has another value.
head_fields() {
  LC_ALL=C awk '
    !mark { if (NR <= 12 && $0 == "<!-- dcb-architect:design -->") mark = NR; next }
    NR == mark + 1 {
      if ($0 == "- Status: draft") status = "draft"
      else if ($0 ~ /^- Status: approved [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/) status = "approved"
    }
    NR == mark + 2 && $0 ~ /^- Use: (new|change|capacity)$/ { use = substr($0, 8) }
    NR == mark + 3 && $0 ~ /^- Date: [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]$/ { dated = 1 }
    NR == mark + 4 && /^- Read at: / {
      id = substr($0, 12)
      if (id == "none" || ((length(id) == 40 || length(id) == 64) && id !~ /[^0-9a-f]/)) commit = id
    }
    $0 == "<!-- dcb-architect:open -->" { listed = 1; next }
    listed && /^#/ { listed = 0 }
    listed && /^- \[ \] / { open++ }
    END {
      if (status == "" || use == "" || !dated || commit == "") print "invalid"
      else printf "%s %s %s %d\n", status, use, commit, open
    }
  '
}

# check_design PATH COMMIT: set $check, and write to $tmp/changed the files that differ between
# COMMIT and the work tree and that the document ($tmp/text) names.
check_design() {
  check=unknown
  : > "$tmp/changed"
  [ "$2" != none ] || return 0
  dcb_git cat-file -e "$2^{commit}" 2> /dev/null || return 0
  # git diff refreshes the index it reads, whatever GIT_OPTIONAL_LOCKS says: give it a copy. -p
  # keeps the time of the index, which tells Git which files to read again.
  if [ ! -f "$tmp/index" ]; then
    index=$(dcb_git rev-parse --path-format=absolute --git-path index) || dcb_die 'scan: cannot read the index'
    cp -p -- "$index" "$tmp/index" || dcb_die 'scan: cannot read the index'
  fi
  (
    GIT_INDEX_FILE=$tmp/index
    export GIT_INDEX_FILE
    dcb_git diff --name-only -z --no-ext-diff --no-textconv --no-renames --ignore-submodules=all "$2" --
  ) > "$tmp/raw" || return 0
  # A new file that Git does not track yet differs too.
  dcb_git ls-files -z --others --exclude-standard >> "$tmp/raw" || return 0
  tr '\n\000' '?\n' < "$tmp/raw" | sort -u > "$tmp/differ"
  # A path counts when it is in the text and is not part of a longer one. Outside ASCII, only the
  # punctuation of U+0080 to U+00BF and U+2000 to U+203F ends a path (quotes, dashes, spaces).
  DCB_DOCUMENT=$1 LC_ALL=C awk '
    function part(c) { return c ~ /^[A-Za-z0-9_\/-]$/ || c >= "\200" }
    # The bytes at AT are the start of such a punctuation mark.
    function mark(at) { return substr(text, at, 1) == "\302" || substr(text, at, 2) == "\342\200" }
    function starts(at,   c) {
      if (at == 1) return 1
      c = substr(text, at - 1, 1)
      if (c == ".") return 0
      if (!part(c)) return 1
      return (at > 2 && substr(text, at - 2, 1) == "\302") || (at > 3 && substr(text, at - 3, 2) == "\342\200")
    }
    # A dot ends a sentence, unless a name goes on after it.
    function ends(at,   c) {
      c = substr(text, at, 1)
      if (c == ".") return mark(at + 1) || !part(substr(text, at + 1, 1))
      return mark(at) || !part(c)
    }
    FILENAME == ARGV[1] { text = text $0 "\n"; next }
    $0 != "" && $0 != ENVIRON["DCB_DOCUMENT"] {
      from = 1
      while ((i = index(substr(text, from), $0)) > 0) {
        at = from + i - 1
        if (starts(at) && ends(at + length($0))) { print; break }
        from = at + 1
      }
    }
  ' "$tmp/text" "$tmp/differ" > "$tmp/changed" || dcb_die 'scan: cannot compare a document'
  if [ -s "$tmp/changed" ]; then check=changed; else check=same; fi
}

n=0
while IFS= read -r path; do
  n=$((n + 1))
  [ "$n" -le 20 ] || break
  dcb_kv "design.$n" "$path"
  size=$(head -c 65537 < "$root/$path" | wc -c) || dcb_die 'scan: cannot read a document'
  fields=invalid
  if [ "$size" -le 65536 ]; then
    head -c 65536 < "$root/$path" | tr -d '\r' > "$tmp/text" || dcb_die 'scan: cannot read a document'
    fields=$(head_fields < "$tmp/text") || dcb_die 'scan: cannot read a document'
  fi
  if [ "$fields" = invalid ]; then
    dcb_kv "design.$n.status" invalid
    continue
  fi
  read -r state use recorded open << EOF_FIELDS
$fields
EOF_FIELDS
  dcb_kv "design.$n.status" "$state"
  dcb_kv "design.$n.use" "$use"
  dcb_kv "design.$n.open" "$open"
  check_design "$path" "$recorded"
  dcb_kv "design.$n.check" "$check"
  awk -v n="$n" 'NR <= 10 { gsub("[\001-\037\177]", "?"); printf "design.%d.changed.%d=%s\n", n, NR, $0 }' "$tmp/changed"
done < "$tmp/designs"
