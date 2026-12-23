#!/bin/sh
# Number, create and update decision and question records. Never stages or commits.
# Usage: record.sh ROOT --request FILE
# FILE holds headers, then --- separated title and sections (see the plan).
# Stdout: record=done + id= + path= + index= | record=refused + reason= (+ path=).
# Reasons: role, merged, no-table, decided-by, email, not-accepted, not-open, missing,
#   exists, overflow, unsafe.
# Exit: 0 done; 1 error; 2 usage; 3 not set up, or a symlinked record; 4 Git operation
#   in progress; 5 refused.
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
# shellcheck source=lib/decide.sh
# shellcheck disable=SC1091
. "$DCB_LIB/decide.sh"

LC_ALL=C
export LC_ALL

usage() {
  dcb_die 'record: usage: record.sh ROOT --request FILE' 2
}

refuse() {
  dcb_log error "record: $2"
  dcb_kv record refused
  dcb_kv reason "$1"
  [ "$#" -lt 3 ] || dcb_kv path "$3"
  exit 5
}

scan_get() {
  printf '%s\n' "$scan" | awk -v k="$1=" 'index($0, k) == 1 { print substr($0, length(k) + 1); exit }'
}

# one_line TEXT: newlines to spaces, trim.
one_line() {
  printf '%s' "$1" | tr '\n' ' ' | sed 's/^[[:space:]]*//;s/[[:space:]]*$//'
}

# topic_slug TITLE: file topic from the title.
topic_slug() {
  _ts=$(printf '%s' "$1" | tr '\n' ' ' | tr '[:upper:]' '[:lower:]' |
    LC_ALL=C tr -c 'a-z0-9._-' '-' | sed 's/--*/-/g; s/^-//; s/-$//')
  [ -n "$_ts" ] || _ts=record
  printf '%s\n' "$_ts"
}

[ "$#" -ge 1 ] || usage
root=$1
shift
request=
while [ "$#" -gt 0 ]; do
  case $1 in
    --request)
      [ "$#" -ge 2 ] || usage
      request=$2
      shift 2
      ;;
    *) usage ;;
  esac
done
[ -n "$request" ] || usage
[ -f "$request" ] && [ ! -L "$request" ] || usage
req_size=$(head -c 65537 < "$request" | wc -c | tr -d ' ')
[ "$req_size" -le 65536 ] || usage

today=${DCB_TODAY:-}
if [ -z "$today" ]; then
  today=$(date +%Y-%m-%d) || dcb_die 'record: cannot read the date'
fi
case $today in
  [0-9][0-9][0-9][0-9]-[0-9][0-9]-[0-9][0-9]) ;;
  *) dcb_die 'record: invalid date (DCB_TODAY must be YYYY-MM-DD)' ;;
esac

tmp=
cleanup() {
  [ -z "$tmp" ] || rm -rf "$tmp"
}
trap cleanup EXIT
trap 'exit 1' HUP INT TERM
tmp=$(dcb_tmpdir) || dcb_die 'record: cannot create a temporary directory'

# Parse the request: headers, then --- sections.
awk '
  BEGIN { part = 0; headers = 1 }
  {
    line = $0
    sub(/\r$/, "", line)
    if (headers) {
      if (line == "---") { headers = 0; part = 1; next }
      print line > hdr
      next
    }
    if (line == "---") { part++; next }
    print line > (sec part)
  }
' hdr="$tmp/headers" sec="$tmp/sec" "$request"

[ -f "$tmp/headers" ] || usage
action=
decided_by=
replaces=
answers=
blocks=
while IFS= read -r line || [ -n "$line" ]; do
  [ -n "$line" ] || continue
  key=${line%%:*}
  val=${line#*:}
  val=$(printf '%s' "$val" | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')
  case $key in
    action) action=$val ;;
    decided-by) decided_by=$val ;;
    replaces) replaces=$val ;;
    answers) answers=$val ;;
    blocks) blocks=$val ;;
    *) usage ;;
  esac
done < "$tmp/headers"

case $action in
  decision | supersede | answer)
    [ -f "$tmp/sec1" ] && [ -f "$tmp/sec2" ] && [ -f "$tmp/sec3" ] && [ -f "$tmp/sec4" ] || usage
    [ ! -f "$tmp/sec5" ] || usage
    kind=decision
    ;;
  question)
    [ -f "$tmp/sec1" ] && [ -f "$tmp/sec2" ] && [ -f "$tmp/sec3" ] && [ -f "$tmp/sec4" ] &&
      [ -f "$tmp/sec5" ] || usage
    [ ! -f "$tmp/sec6" ] || usage
    kind=question
    case $blocks in yes | no) ;; *) usage ;; esac
    ;;
  *) usage ;;
esac
[ "$action" != supersede ] || [ -n "$replaces" ] || usage
[ "$action" != answer ] || [ -n "$answers" ] || usage

title=$(one_line "$(cat "$tmp/sec1")")
[ -n "$title" ] || usage

rc=0
scan=$(dcb_decide_scan "$root") || rc=$?
case $rc in
  0) ;;
  3 | 4) exit "$rc" ;;
  *) exit 1 ;;
esac

root=$(scan_get root)
[ "$(scan_get role)" = unit ] ||
  refuse role 'the current branch is not a unit of work: nothing written'
[ "$(scan_get merged)" = no ] ||
  refuse merged 'the current unit looks merged: nothing written'

team=$(scan_get team)
owner=$(scan_get owner)
if [ "$kind" = decision ]; then
  if [ "$team" = solo ]; then
    decided_by=$owner
  else
    [ -n "$decided_by" ] || refuse decided-by 'team projects need the person who decided'
    case $decided_by in
      *@*) refuse email 'Decided by is a name or a role, never an e-mail address' ;;
    esac
  fi
fi

if [ "$kind" = decision ]; then
  index_state=$(scan_get index_decisions)
  next=$(scan_get next_decision)
  folder=docs/ai/decisions
  prefix=D
else
  index_state=$(scan_get index_questions)
  next=$(scan_get next_question)
  folder=docs/ai/questions
  prefix=Q
fi
[ "$index_state" = ok ] || refuse no-table 'the index has no usable table: nothing written'
case $next in
  [0-9][0-9][0-9][0-9]) ;;
  *) refuse overflow 'the next number is past 9999: nothing written' ;;
esac
[ "$next" -le 9999 ] || refuse overflow 'the next number is past 9999: nothing written'

# Replace / answer targets must be present, unique and in the right status.
old_path=
old_index=
if [ "$action" = supersede ]; then
  case $replaces in
    D-[0-9][0-9][0-9][0-9]) ;;
    *) usage ;;
  esac
  old_n=${replaces#D-}
  old_count=0
  for f in "$root/docs/ai/decisions/$old_n"-*.md; do
    [ -f "$f" ] && [ ! -L "$f" ] || continue
    old_count=$((old_count + 1))
    old_path=$f
  done
  [ "$old_count" -eq 1 ] || refuse missing "no unique accepted decision $replaces on this branch"
  old_status=$(_dcb_decide_field "$(_dcb_decide_text "$old_path")" 4)
  [ "$old_status" = accepted ] || refuse not-accepted "$replaces is not accepted"
  old_index="$root/docs/ai/decisions/README.md"
fi
if [ "$action" = answer ]; then
  case $answers in
    Q-[0-9][0-9][0-9][0-9]) ;;
    *) usage ;;
  esac
  old_n=${answers#Q-}
  old_count=0
  for f in "$root/docs/ai/questions/$old_n"-*.md; do
    [ -f "$f" ] && [ ! -L "$f" ] || continue
    old_count=$((old_count + 1))
    old_path=$f
  done
  [ "$old_count" -eq 1 ] || refuse missing "no unique open question $answers on this branch"
  old_status=$(_dcb_decide_field "$(_dcb_decide_text "$old_path")" 3)
  [ "$old_status" = open ] || refuse not-open "$answers is not open"
  old_index="$root/docs/ai/questions/README.md"
fi

topic=$(topic_slug "$title")
rel="$folder/$next-$topic.md"
[ ! -e "$root/$rel" ] || refuse exists "the file already exists: $rel" "$rel"
dcb_is_safe_path "$root" "$rel" || refuse unsafe "unsafe path: $rel" "$rel"
dcb_is_safe_path "$root" "$folder/README.md" || refuse unsafe 'unsafe index path'
dcb_is_safe_path "$root" "$folder/_template.md" || refuse unsafe 'unsafe template path'
[ -f "$root/$folder/_template.md" ] && [ ! -L "$root/$folder/_template.md" ] ||
  dcb_die 'record: template is not a regular file'
[ -f "$root/$folder/README.md" ] && [ ! -L "$root/$folder/README.md" ] ||
  dcb_die 'record: index is not a regular file'

id="$prefix-$next"
# Fill the template by position: title, field lines, section bodies.
awk -v id="$id" -v title="$title" -v today="$today" -v decided="$decided_by" \
  -v status="$([ "$kind" = decision ] && printf accepted || printf open)" \
  -v blocks="$blocks" -v kind="$kind" \
  -v s1="$tmp/sec2" -v s2="$tmp/sec3" -v s3="$tmp/sec4" -v s4="$tmp/sec5" '
  function body(file,    line, first) {
    first = 1
    while ((getline line < file) > 0) {
      sub(/\r$/, "", line)
      print line
      first = 0
    }
    close(file)
  }
  BEGIN { fields = 0; sections = 0; skip = 0 }
  NR == 1 {
    print "# " id ": " title
    next
  }
  /^- / {
    fields++
    if (kind == "decision") {
      if (fields == 1) { print "- ID: " id; next }
      if (fields == 2) { print "- Date: " today; next }
      if (fields == 3) { print "- Decided by: " decided; next }
      if (fields == 4) { print "- Status: " status; next }
    } else {
      if (fields == 1) { print "- ID: " id; next }
      if (fields == 2) { print "- Date: " today; next }
      if (fields == 3) { print "- Status: " status; next }
      if (fields == 4) { print "- Blocks: " blocks; next }
    }
    print
    next
  }
  /^## / {
    sections++
    skip = 1
    print
    if (sections == 1) body(s1)
    else if (sections == 2) body(s2)
    else if (sections == 3) body(s3)
    else if (sections == 4) body(s4)
    next
  }
  skip { next }
  { print }
' "$root/$folder/_template.md" > "$tmp/new-record"

# Index: append a row, keep every other byte. Detect CRLF from the first line.
index_file="$root/$folder/README.md"
crlf=0
first_line=$(head -n 1 "$index_file" | tr -d '\n')
case $first_line in
  *"$(printf '\r')") crlf=1 ;;
esac
cell_title=$(dcb_md_escape "$title")
if [ "$kind" = decision ]; then
  row="| [$id]($next-$topic.md) | $cell_title | accepted | $today |"
else
  row="| [$id]($next-$topic.md) | $cell_title | open | $today |"
fi
printf '%s\n' "$row" > "$tmp/row"
awk -v crlf="$crlf" -v rowfile="$tmp/row" '
  BEGIN {
    header = 0; sep = 0; inserted = 0
    if ((getline row < rowfile) <= 0) row = ""
    close(rowfile)
  }
  {
    line = $0
    sub(/\r$/, "", line)
    print $0
    if (line ~ /^\|/) {
      if (!header) { header = 1; next }
      if (!sep) { sep = 1; next }
      next
    }
    if (sep && !inserted) {
      if (crlf) printf "%s\r\n", row
      else print row
      inserted = 1
    }
  }
  END {
    if (sep && !inserted) {
      if (crlf) printf "%s\r\n", row
      else print row
    }
  }
' "$index_file" > "$tmp/new-index"

# Prepare status updates for the old record and its index row.
if [ -n "$old_path" ]; then
  if [ "$action" = supersede ]; then
    new_status="superseded by $id"
    field_n=4
    old_id=$replaces
  else
    new_status="answered ($id)"
    field_n=3
    old_id=$answers
  fi
  awk -v n="$field_n" -v st="$new_status" '
    /^- / {
      i++
      if (i == n) { print "- Status: " st; next }
    }
    { print }
  ' "$old_path" > "$tmp/old-record"
  awk -v id="$old_id" -v st="$new_status" '
    BEGIN { header = 0; sep = 0 }
    {
      raw = $0
      line = $0
      cr = 0
      if (line ~ /\r$/) { cr = 1; sub(/\r$/, "", line) }
      if (line ~ /^\|/) {
        if (!header) { header = 1; print raw; next }
        if (!sep) { sep = 1; print raw; next }
        if (index(line, id) > 0) {
          # Replace the third cell (Status), keep the rest of the line as written except that cell.
          n = split(line, dummy, "|")
          # Rebuild from the original line: find the pipes.
          out = ""
          cell = 0
          buf = ""
          prev = ""
          for (i = 1; i <= length(line); i++) {
            c = substr(line, i, 1)
            if (c == "|" && prev != "\\") {
              cell++
              if (cell == 3) out = out "| " st " "
              else if (cell == 1) out = out "|"
              else out = out "|" buf
              buf = ""
            } else buf = buf c
            prev = c
          }
          out = out "|"
          if (cr) printf "%s\r\n", out
          else print out
          next
        }
      }
      print raw
    }
  ' "$( [ "$action" = supersede ] && printf '%s' "$tmp/new-index" || printf '%s' "$old_index" )" > "$tmp/old-index"
  if [ "$action" = supersede ]; then
    cp "$tmp/old-index" "$tmp/new-index"
  fi
fi

# Write only after every file is ready.
cp "$tmp/new-record" "$root/$rel" || dcb_die 'record: cannot write the new record'
cp "$tmp/new-index" "$index_file" || dcb_die 'record: cannot write the index'
if [ -n "$old_path" ]; then
  cp "$tmp/old-record" "$old_path" || dcb_die 'record: cannot update the old record'
  if [ "$action" = answer ]; then
    cp "$tmp/old-index" "$old_index" || dcb_die 'record: cannot update the question index'
  fi
fi

dcb_kv record 'done'
dcb_kv id "$id"
dcb_kv path "$rel"
dcb_kv index "$folder/README.md"
