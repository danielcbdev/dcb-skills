#!/usr/bin/env bats
# Unit tests for dcb-architect's drawing (scripts/draw.sh): the Mermaid text inside the design
# document, and the page and the PDF in .dcb-architect/.

load ../helpers/common
load ../helpers/resume
load ../helpers/decide
load ../helpers/learn
load ../helpers/architect

bats_require_minimum_version 1.5.0

MAP='<!-- dcb-architect:map'
START='<!-- dcb-architect:diagram:start -->'
END='<!-- dcb-architect:diagram:end -->'
OPEN='<!-- dcb-architect:open -->'
COMMENT_END='a text cannot hold --> or --!>, which end the comment'

setup() {
  export DCB_UNAME=Linux DCB_LEARN_TIMEOUT=20
  learn_repo
  learn_tool_path
  SYSTEM_TMP="$BATS_TEST_TMPDIR/system-tmp"
  mkdir "$SYSTEM_TMP"
}

# draw ARG...: run draw.sh on $REPO. draw_in ROOT ARG...: on another folder. PATH holds only the
# utilities of spec 02 and the fake browser. No run leaves anything in the system's temporary folder.
draw() {
  draw_in "$REPO" "$@"
}

draw_in() {
  local sh_abs
  sh_abs="$(command -v "$DCB_SH")"
  TMPDIR="$SYSTEM_TMP" PATH="$LEARN_TOOLS" run --separate-stderr "$sh_abs" "$ARCH_DIR/scripts/draw.sh" "$@"
  [ -z "$(ls -A "$SYSTEM_TMP")" ] || { echo "left in the temporary folder" >&2; return 1; }
}

# browser BODY: install a fake browser named chromium, as in learn-map.bats. It writes its process
# to $BATS_TEST_TMPDIR/pid, and its body sees $pdf (the requested file).
browser() {
  cat > "$LEARN_TOOLS/chromium" << EOF
#!/bin/sh
echo \$\$ > "$BATS_TEST_TMPDIR/pid"
for a do case \$a in --print-to-pdf=*) pdf=\${a#*=} ;; --user-data-dir=*) mkdir -p "\${a#*=}/Default" ;; esac; done
$1
EOF
  chmod +x "$LEARN_TOOLS/chromium"
}

# design PATH [DESCRIPTION [COMMIT]]: a design with the description of a file and no drawing yet.
design() {
  arch_design "$1" "${3:-none}" || return 1
  {
    printf '%s\n' 'The need, in numbers.' '' "$MAP"
    cat "${2:-$ARCH_FIXTURES/plain.txt}"
    printf '%s\n' '-->' "$START" "$END" '' "$OPEN" '- [ ] The size of the queue'
  } >> "$REPO/$1"
}

# describe PATH LINE...: a design with these lines as its description.
describe() {
  local path="$1"
  shift
  printf '%s\n' "$@" > "$BATS_TEST_TMPDIR/description"
  design "$path" "$BATS_TEST_TMPDIR/description"
}

# with_drawing FILE DESCRIPTION: FILE with the Mermaid text of DESCRIPTION between its marks.
with_drawing() {
  arch_mermaid "$2" > "$BATS_TEST_TMPDIR/mermaid" || return 1
  awk -v start="$START" -v end="$END" -v mermaid="$BATS_TEST_TMPDIR/mermaid" '
    $0 == end { between = 0 }
    !between
    $0 == start { between = 1; while ((getline line < mermaid) > 0) print line }
  ' "$1"
}

# show: print the last run and fail.
show() {
  printf 'status %s\n%s\n%s\n' "$status" "$output" "$stderr" >&2
  return 1
}

# done_with LINE...: the last run ended well and printed draw=done and these lines, nothing else.
done_with() {
  [ "$status" -eq 0 ] && [ -z "$stderr" ] && [ "$output" = "$(printf '%s\n' draw=done "$@")" ] || show
}

# refuses LINES ARG...: draw.sh prints draw=refused and LINES, nothing else, and changes nothing.
refuses() {
  local before want="$1"
  shift
  before="$(learn_tree)"
  draw "$@" || return 1
  [ "$status" -eq 5 ] && [ -z "$stderr" ] && [ "$output" = "$(printf 'draw=refused\n%s' "$want")" ] || {
    printf '%s: want\n%s\n' "$*" "$want" >&2
    show
    return 1
  }
  [ "$(learn_tree)" = "$before" ]
}

# both REASON PATH: refused with and without --pdf.
both() {
  refuses "reason=$1" "$2" && refuses "reason=$1" "$2" --pdf
}

# folder: the names in .dcb-architect/. pdf_dir: that folder as the script prints it.
folder() {
  ls -A "$REPO/.dcb-architect" | LC_ALL=C sort | tr '\n' ' '
}

pdf_dir() {
  printf '%s/.dcb-architect' "$(cd "$REPO" && pwd -P)"
}

@test "draw_usage" {
  local before
  design x.md
  before="$(learn_tree)"
  usage() {
    draw_in "$@"
    [ "$status" -eq 2 ] && [ -z "$output" ] || show
  }
  usage
  usage "$REPO"
  usage "$REPO" --pdf
  usage "$REPO" --pdf x.md
  usage "$REPO" x.md --PDF
  usage "$REPO" x.md ''
  usage "$REPO" x.md --pdf more
  [ "$(learn_tree)" = "$before" ]
}

@test "draw_writes_the_block" {
  local name pages mode
  for name in plain marked hostile; do
    design "$name.md" "$ARCH_FIXTURES/$name.txt"
    chmod 640 "$REPO/$name.md"
    mode="$(ls -l "$REPO/$name.md" | cut -c1-10)"
    with_drawing "$REPO/$name.md" "$ARCH_FIXTURES/$name.txt" > "$BATS_TEST_TMPDIR/expected"
    pages="$(grep -c '^```mermaid$' "$BATS_TEST_TMPDIR/expected")"
    draw "$name.md"
    done_with "pages=$pages" mermaid=updated
    cmp "$REPO/$name.md" "$BATS_TEST_TMPDIR/expected"
    [ "$(ls -l "$REPO/$name.md" | cut -c1-10)" = "$mode" ]
  done
  # Between the marks there is the text that was seen on GitHub, and nothing else.
  awk -v start="$START" -v end="$END" '$0 == end { on = 0 } on; $0 == start { on = 1 }' "$REPO/marked.md" |
    cmp - "$ARCH_FIXTURES/marked.md"
  # Only the documents changed, and nothing is staged.
  [ "$(git -C "$REPO" status --porcelain)" = "$(printf '?? %s.md\n' hostile marked plain)" ]
  [ ! -e "$REPO/.dcb-architect" ]
  arch_script scan.sh "$REPO"
  need "designs=3"
  need "design.1.status=draft"
}

@test "draw_accepts_other_forms_of_the_path" {
  design 'docs/specs/my shop.md'
  draw './docs//specs/./my shop.md'
  done_with pages=2 mermaid=updated
  design -x.md
  draw -x.md
  done_with pages=2 mermaid=updated
}

@test "draw_again_is_same" {
  local before
  design x.md
  draw x.md
  done_with pages=2 mermaid=updated
  # The file is not written: its time stays.
  touch -t 202001020304 "$REPO/x.md"
  before="$(ls -l "$REPO/x.md"; cksum < "$REPO/x.md")"
  draw x.md
  done_with pages=2 mermaid=same
  [ "$(ls -l "$REPO/x.md"; cksum < "$REPO/x.md")" = "$before" ]

  # A change of the description changes the drawing, and only it.
  sed 's/^overview | The whole system$/overview | All of it/' "$REPO/x.md" > "$BATS_TEST_TMPDIR/new"
  cat "$BATS_TEST_TMPDIR/new" > "$REPO/x.md"
  draw x.md
  done_with pages=2 mermaid=updated
  sed 's/^\*\*The whole system\*\*$/**All of it**/' "$BATS_TEST_TMPDIR/new" | cmp - "$REPO/x.md"
}

@test "draw_changes_only_its_block" {
  local before="$BATS_TEST_TMPDIR/before" after="$BATS_TEST_TMPDIR/after"
  # Marks that are not alone on their line, other comments, code fences, bytes that are not UTF-8,
  # spaces at the end of a line, and text right next to the marks.
  {
    printf '\357\273\277# Shop  \n\n<!-- dcb-architect:design -->\n'
    printf '%s\n' '- Status: approved 2026-02-01' '- Use: change' '- Date: 2026-01-15' '- Read at: none' ''
    printf 'spaces   \t\n\n\nbytes \377\376 and a \r in the middle\n'
    printf '%s\n' '```' "  $START" "$END x" "x $MAP" "$MAP -->" '-->' '```' '<!--' 'a note' '-->' 'glued before'
    printf '%s\n' "$MAP"
    cat "$ARCH_FIXTURES/plain.txt"
    printf '%s\n' '-->' 'glued between' "$START"
  } > "$before"
  {
    printf '%s\n' "$END" 'glued after' '```mermaid' 'flowchart LR' '```' '<!-- another' 'note' '-->' ''
    printf 'spaces   \n\n\nno line break at the end  '
  } > "$after"
  {
    cat "$before"
    printf '%s\n' 'an old drawing' '```mermaid' '-->' '<!--' '' '```'
    cat "$after"
  } > "$REPO/x.md"
  draw x.md
  done_with pages=2 mermaid=updated
  { cat "$before"; arch_mermaid "$ARCH_FIXTURES/plain.txt"; cat "$after"; } | cmp - "$REPO/x.md"

  # The end mark is the last line, without a line break.
  { cat "$before"; printf '%s' "$END"; } > "$REPO/x.md"
  draw x.md
  done_with pages=2 mermaid=updated
  { cat "$before"; arch_mermaid "$ARCH_FIXTURES/plain.txt"; printf '%s' "$END"; } | cmp - "$REPO/x.md"
  draw x.md
  done_with pages=2 mermaid=same
}

@test "draw_keeps_crlf" {
  local lf="$BATS_TEST_TMPDIR/lf" cr
  cr="$(printf '\r')"
  crlf() {
    awk '{ printf "%s\r\n", $0 }' "$1"
  }
  design x.md
  cat "$REPO/x.md" > "$lf"
  with_drawing "$lf" "$ARCH_FIXTURES/plain.txt" > "$BATS_TEST_TMPDIR/drawn"

  crlf "$lf" > "$REPO/x.md"
  draw x.md
  done_with pages=2 mermaid=updated
  crlf "$BATS_TEST_TMPDIR/drawn" | cmp - "$REPO/x.md"
  draw x.md
  done_with pages=2 mermaid=same

  # The line of the start mark decides, and the other lines stay as they are.
  sed "s/^$START\$/&$cr/" "$lf" > "$REPO/x.md"
  draw x.md
  done_with pages=2 mermaid=updated
  awk -v start="$START" -v end="$END" '
    $0 == end { on = 0 }
    $0 == start { on = 1 }
    { printf "%s%s\n", $0, (on ? "\r" : "") }
  ' "$BATS_TEST_TMPDIR/drawn" | cmp - "$REPO/x.md"

  # Not with sed from a CRLF text: that of Git Bash drops the CR too.
  awk -v start="$START" '{ printf "%s%s\n", $0, ($0 == start ? "" : "\r") }' "$lf" > "$REPO/x.md"
  draw x.md
  done_with pages=2 mermaid=updated
  awk -v start="$START" -v end="$END" '
    $0 == end { on = 0 }
    $0 == start { on = 1 }
    { printf "%s%s\n", $0, (on ? "" : "\r") }
  ' "$BATS_TEST_TMPDIR/drawn" | cmp - "$REPO/x.md"
}

# The awk of Git Bash drops the CR of a line before the program sees it.
@test "draw_keeps_crlf_when_awk_drops_it" {
  local lf="$BATS_TEST_TMPDIR/lf" real
  real="$(command -v awk)"
  design x.md
  cat "$REPO/x.md" > "$lf"
  with_drawing "$lf" "$ARCH_FIXTURES/plain.txt" | awk '{ printf "%s\r\n", $0 }' > "$BATS_TEST_TMPDIR/drawn"
  awk '{ printf "%s\r\n", $0 }' "$lf" > "$REPO/x.md"
  rm "$LEARN_TOOLS/awk"
  cat > "$LEARN_TOOLS/awk" << EOF
#!/bin/sh
# Only a call whose last argument is the copy of the document reads it without its CR.
for last; do :; done
case \$last in
  */old)
    tr -d '\\r' < "\$last" > "\$last.read"
    n=\$#
    while [ "\$n" -gt 1 ]; do set -- "\$@" "\$1"; shift; n=\$((n - 1)); done
    shift
    exec "$real" "\$@" "\$last.read" ;;
esac
exec "$real" "\$@"
EOF
  chmod +x "$LEARN_TOOLS/awk"
  draw x.md
  done_with pages=2 mermaid=updated
  cmp "$BATS_TEST_TMPDIR/drawn" "$REPO/x.md"
}

@test "draw_refuses_damaged_marks" {
  local good="$BATS_TEST_TMPDIR/good" mark
  design x.md
  draw x.md
  cat "$REPO/x.md" > "$good"

  # damaged COMMAND...: the document that COMMAND makes from the good one is damaged.
  damaged() {
    "$@" < "$good" > "$REPO/x.md"
    if cmp -s "$good" "$REPO/x.md"; then
      echo "no change: $*" >&2
      return 1
    fi
    both damaged x.md || { echo "not damaged: $*" >&2; return 1; }
  }
  # again LINE: the document, then LINE in a code fence.
  again() {
    cat
    printf '%s\n' '' '```' "$1" '```'
  }
  # moved LINE BEFORE: LINE goes right before the line BEFORE.
  moved() {
    awk -v line="$1" -v before="$2" '$0 == line { next } $0 == before { print line } { print }'
  }

  for mark in "$MAP" "$START" "$END"; do
    damaged grep -v -x -F -e "$mark"
    damaged sed "s/^$mark\$/$mark x/"
    damaged sed "s/^$mark\$/x $mark/"
    damaged sed "s/^$mark\$/ $mark/"
    damaged sed "s/^$mark\$/$mark /"
    damaged again "$mark"
  done
  damaged again '<!-- dcb-architect:design -->'
  damaged again "$OPEN"

  # The end of the description is missing, or is that of a later comment.
  damaged grep -v -x -F -e '-->'
  later_comment() {
    grep -v -x -F -e '-->'
    printf '%s\n' '<!--' 'another' '-->'
  }
  damaged later_comment

  damaged moved "$END" "$START"
  damaged moved "$START" "$MAP"
  damaged moved "$START" 'title | Town Library'
  damaged moved "$OPEN" "$MAP"
  damaged moved "$OPEN" "$END"

  nul() {
    cat
    printf 'a\000b\n'
  }
  damaged nul

  # The open mark leaves the document at the approval.
  grep -v -x -F -e "$OPEN" "$good" > "$REPO/x.md"
  draw x.md
  done_with pages=2 mermaid=same
}

@test "draw_refuses_comment_end" {
  local want
  describe x.md 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A' 'note | one --> two' \
    '# --!> in a comment' ' -->' '--> ' 'note | three -- > four' 'note | <!-- five'
  want="$(printf 'problem.%s\n' "1=line 4: $COMMENT_END" "2=line 5: $COMMENT_END" "3=line 6: $COMMENT_END" \
    '4=line 6: unknown item: -->' "5=line 7: $COMMENT_END" '6=line 7: unknown item: -->')"
  refuses "$want" x.md
  refuses "$want" x.md --pdf
  describe x.md 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A' 'note | three -- > four' 'note | <!-- five'
  draw x.md
  done_with pages=1 mermaid=updated
}

@test "draw_problem_lines_count_inside_the_description" {
  local i
  describe x.md '# a comment' '' 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A' 'arrow | a | b | goes' \
    'note | -->' 'what | x'
  refuses "$(printf 'problem.%s\n' '1=line 6: unknown box: b' "2=line 7: $COMMENT_END" \
    '3=line 8: unknown item: what')" x.md

  # The description of a new document is empty.
  arch_script draft.sh "$REPO" new.md --use new
  [ "$status" -eq 0 ]
  refuses 'problem.1=line 1: no title' new.md
  refuses 'problem.1=line 1: no title' new.md --pdf

  # A description with CRLF has the same lines.
  describe x.md 'title | T' 'overview | O' 'what | x'
  awk '{ printf "%s\r\n", $0 }' "$REPO/x.md" > "$BATS_TEST_TMPDIR/crlf"
  cat "$BATS_TEST_TMPDIR/crlf" > "$REPO/x.md"
  refuses "$(printf 'problem.%s\n' '1=line 2: page without boxes' '2=line 3: unknown item: what')" x.md

  # At most 20, the first ones.
  set -- 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A'
  for i in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
    set -- "$@" 'note | -->' 'what | x'
  done
  describe x.md "$@"
  draw x.md
  [ "$status" -eq 5 ]
  [ "$(printf '%s\n' "$output" | grep -c '^problem\.')" -eq 20 ]
  need "problem.1=line 4: $COMMENT_END"
  need 'problem.20=line 23: unknown item: what'
}

@test "draw_refusals_change_nothing" {
  local round
  skip_on_windows
  mkdir "$BATS_TEST_TMPDIR/outside"
  design outside.md
  mv "$REPO/outside.md" "$BATS_TEST_TMPDIR/outside/x.md"
  ln -s "$BATS_TEST_TMPDIR/outside" "$REPO/away"
  ln -s "$BATS_TEST_TMPDIR/outside/x.md" "$REPO/link.md"
  design x.txt
  design .env.md
  design private/x.tmp.md
  printf '*.tmp.md\n' > "$REPO/.gitignore"
  mkdir "$REPO/folder.md"
  design large.md
  head -c 65536 /dev/zero | tr '\000' x >> "$REPO/large.md"
  design empty.md
  sed 's/^- Status: draft$/- Status: soon/' "$REPO/empty.md" > "$REPO/state.md"
  design damaged.md
  printf '%s\n' "$START" >> "$REPO/damaged.md"
  describe wrong.md 'title | T'

  # First without the folder of the PDF, which no refusal creates, then with an older PDF.
  for round in 1 2; do
    both unsafe ''
    both unsafe ../x.md
    both unsafe "$REPO/empty.md"
    both unsafe away/x.md
    both unsafe link.md
    both unsafe .dcb-architect/x.md
    both not-markdown x.txt
    both not-markdown empty.md/
    both secret .env.md
    both ignored private/x.tmp.md
    both missing gone.md
    both missing docs/gone.md
    both missing folder.md
    both oversized large.md
    both not-a-design README.md
    both not-a-design state.md
    both damaged damaged.md
    refuses 'problem.1=line 1: no overview' wrong.md
    refuses 'problem.1=line 1: no overview' wrong.md --pdf
    refuses 'reason=outdated' empty.md --pdf
    if [ "$round" -eq 1 ]; then
      [ ! -e "$REPO/.dcb-architect" ]
      mkdir "$REPO/.dcb-architect"
      printf '*\n' > "$REPO/.dcb-architect/.gitignore"
      printf 'old page\n' > "$REPO/.dcb-architect/map.html"
      printf 'old pdf\n' > "$REPO/.dcb-architect/map.pdf"
    fi
  done
  [ "$(cat "$REPO/.dcb-architect/map.pdf")" = 'old pdf' ]

  # A file that Git tracks is not ignored.
  learn_git add -f private/x.tmp.md
  draw private/x.tmp.md
  done_with pages=2 mermaid=updated
}

@test "draw_refuses_in_order" {
  # Each document has the problem of its name and at least one that comes later in the order.
  head -c 65537 /dev/zero | tr '\000' x > "$REPO/oversized.md"
  printf '%s\n' "$MAP" "$MAP" > "$REPO/head.md"
  describe damaged.md 'title | T'
  printf '%s\n' "$END" >> "$REPO/damaged.md"
  describe wrong.md 'title | T'
  design outdated.md
  printf 'mine\n' > "$REPO/.dcb-architect"
  both oversized oversized.md
  both not-a-design head.md
  both damaged damaged.md
  refuses 'problem.1=line 1: no overview' wrong.md --pdf
  refuses 'reason=outdated' outdated.md --pdf
  draw outdated.md
  refuses 'reason=not-a-folder' outdated.md --pdf
  # Only the PDF needs the folder.
  draw outdated.md
  done_with pages=2 mermaid=same
}

@test "draw_size_limit" {
  local room
  # The document has at most 64 KiB after the drawing too: scan.sh calls a larger one invalid.
  design x.md
  with_drawing "$REPO/x.md" "$ARCH_FIXTURES/plain.txt" > "$BATS_TEST_TMPDIR/drawn"
  room=$((65536 - $(wc -c < "$BATS_TEST_TMPDIR/drawn")))
  head -c "$((room + 1))" /dev/zero | tr '\000' x >> "$REPO/x.md"
  [ "$(wc -c < "$REPO/x.md")" -lt 65536 ]
  refuses 'reason=oversized' x.md
  refuses 'reason=outdated' x.md --pdf
  design x.md
  head -c "$room" /dev/zero | tr '\000' x >> "$REPO/x.md"
  draw x.md
  done_with pages=2 mermaid=updated
  [ "$(wc -c < "$REPO/x.md")" -eq 65536 ]
  draw x.md
  done_with pages=2 mermaid=same
  arch_script scan.sh "$REPO"
  need "design.1.status=draft"
}

@test "draw_needs_the_position" {
  decide_repo
  design x.md
  refuses 'reason=position' x.md
  # The position is checked before the path.
  refuses 'reason=position' ../x.md
  decide_unit feat/x
  draw x.md
  done_with pages=2 mermaid=updated
  resume_git add -A
  resume_git commit -q -m "docs: design"
  resume_merge feat/x
  git -C "$REPO" checkout -q feat/x
  refuses 'reason=position' x.md
}

@test "draw_pdf_in_any_position" {
  decide_repo
  decide_unit feat/x
  design x.md
  draw x.md
  resume_git add -A
  resume_git commit -q -m "docs: design"
  draws() {
    draw x.md --pdf
    done_with pages=2 "html=$(pdf_dir)/map.html" pdf=none pdf_reason=no-browser
  }
  draws
  # The integration branch, a merged unit and a detached HEAD.
  resume_merge feat/x
  draws
  git -C "$REPO" checkout -q feat/x
  draws
  git -C "$REPO" checkout -q --detach
  draws
  # The rules for the path stay.
  refuses 'reason=unsafe' docs/ai/STATUS.md --pdf
}

@test "draw_stops_without_writing" {
  decide_repo
  decide_unit feat/x
  design x.md
  draw x.md
  # stops STATUS ROOT ARG...: an error, with nothing on stdout and nothing changed.
  stops() {
    local want="$1" before
    shift
    before="$(learn_tree)"
    draw_in "$@"
    [ "$status" -eq "$want" ] && [ -z "$output" ] && [ -n "$stderr" ] && [ "$(learn_tree)" = "$before" ] || show
  }
  git -C "$REPO" rev-parse HEAD > "$REPO/.git/MERGE_HEAD"
  stops 4 "$REPO" x.md
  stops 4 "$REPO" x.md --pdf
  # Before the path.
  stops 4 "$REPO" ../x.txt
  printf 'nonsense\n' > "$REPO/docs/ai/policy.conf"
  stops 1 "$REPO" x.md
  stops 1 "$REPO" x.md --pdf
  stops 1 "$BATS_TEST_TMPDIR" x.md
  stops 1 "$REPO/docs" x.md --pdf
}

@test "draw_never_replaces_a_document_that_changed" {
  local real other="$BATS_TEST_TMPDIR/other" old="$BATS_TEST_TMPDIR/old"
  skip_on_windows
  mkdir "$other"
  real="$(command -v tail)"
  # race COMMAND: draw docs/x.md, with COMMAND run when the document was read and the new one is
  # being made.
  race() {
    rm -f "$LEARN_TOOLS/tail"
    # shellcheck disable=SC2016 # expanded by the fake
    printf '#!/bin/sh\n"%s" "$@"\n[ -e "${3%%old}new" ] || exit 0\nPATH=/usr/bin:/bin\ncd "%s"\n%s\n' \
      "$real" "$REPO" "$1" > "$LEARN_TOOLS/tail"
    chmod +x "$LEARN_TOOLS/tail"
    draw docs/x.md
    [ "$status" -eq 1 ] && [ -z "$output" ] || show
  }

  design docs/x.md
  cat "$REPO/docs/x.md" > "$old"
  race 'echo theirs >> docs/x.md'
  { cat "$old"; echo theirs; } | cmp - "$REPO/docs/x.md"

  # The same text behind a symlink: the file, then its folder.
  design docs/x.md
  race "mv docs/x.md '$other/x.md' && ln -s '$other/x.md' docs/x.md"
  [ -L "$REPO/docs/x.md" ]
  cmp "$other/x.md" "$old"
  rm "$REPO/docs/x.md"
  design docs/x.md
  race "mv docs/x.md '$other/x.md' && mv docs docs2 && ln -s '$other' docs"
  [ -L "$REPO/docs" ]
  cmp "$other/x.md" "$old"
}

# replacing_cp: a cp that replaces the file, as the one of busybox does: a new file, with another
# mode, and cut off from its hard links.
replacing_cp() {
  local real
  real="$(command -v cp)"
  rm -f "$LEARN_TOOLS/cp"
  printf '#!/bin/sh\nfor a do file=$a; done\nrm -f "$file"\nexec "%s" "$@"\n' "$real" > "$LEARN_TOOLS/cp"
  chmod +x "$LEARN_TOOLS/cp"
}

# broken_cat BODY: make the writes of x.md fail. draw.sh writes it with cat, from "new" and, to put
# the text back, from "old"; BODY writes to the document instead, and cat fails after it. It sees
# $from, $doc and $real (the real cat). Every such write is listed in $BATS_TEST_TMPDIR/writes.
broken_cat() {
  local real
  real="$(command -v cat)"
  rm -f "$LEARN_TOOLS/cat" "$BATS_TEST_TMPDIR/writes"
  cat > "$LEARN_TOOLS/cat" << EOF
#!/bin/sh
real="$real"
doc="$REPO/x.md"
from=\${1##*/}
case \$from in new | old) ;; *) exec "\$real" "\$@" ;; esac
echo "\$from" >> "$BATS_TEST_TMPDIR/writes"
$1
exit 1
EOF
  chmod +x "$LEARN_TOOLS/cat"
}

# writes: what the fake cat was asked to write into the document.
writes() {
  tr '\n' ' ' < "$BATS_TEST_TMPDIR/writes"
}

@test "draw_writes_in_place" {
  local link="$BATS_TEST_TMPDIR/link"
  design x.md
  chmod 640 "$REPO/x.md"
  ln "$REPO/x.md" "$link"
  with_drawing "$REPO/x.md" "$ARCH_FIXTURES/plain.txt" > "$BATS_TEST_TMPDIR/expected"
  replacing_cp
  draw x.md
  done_with pages=2 mermaid=updated
  cmp "$REPO/x.md" "$BATS_TEST_TMPDIR/expected"
  cmp "$link" "$BATS_TEST_TMPDIR/expected"
  # Git Bash shows the permissions of Windows, not those of chmod.
  case "$(uname -s)" in
    MINGW* | MSYS* | CYGWIN*) ;;
    *) [ "$(ls -l "$REPO/x.md" | cut -c1-10)" = -rw-r----- ] ;;
  esac
}

@test "draw_undoes_a_failed_write" {
  local old="$BATS_TEST_TMPDIR/old" link="$BATS_TEST_TMPDIR/link"
  design x.md
  cat "$REPO/x.md" > "$old"
  ln "$REPO/x.md" "$link"
  replacing_cp
  # unchanged: the document is as before, the message says so, and draw() found nothing left behind.
  unchanged() {
    draw x.md || return 1
    [ "$status" -eq 1 ] && [ -z "$output" ] || show || return 1
    case "$stderr" in *'draw: cannot write the document: it was not changed'*) ;; *) show || return 1 ;; esac
    cmp "$REPO/x.md" "$old" && cmp "$link" "$old"
  }

  # The first write stops halfway, as on a full disk, and the second one puts the text back.
  broken_cat '[ "$from" = new ] || exec "$real" "$@"; printf half'
  unchanged
  [ "$(writes)" = 'new old ' ]

  # A document that cannot be opened for writing is never touched.
  if [ "$(id -u)" -ne 0 ]; then
    broken_cat 'exec "$real" "$@"'
    chmod 444 "$REPO/x.md"
    unchanged
    [ ! -e "$BATS_TEST_TMPDIR/writes" ]
    chmod 644 "$REPO/x.md"
    draw x.md
    done_with pages=2 mermaid=updated
    [ "$(writes)" = 'new ' ]
  fi
}

@test "draw_keeps_the_text_of_a_damaged_document" {
  local old="$BATS_TEST_TMPDIR/old" body kept
  # The temporary folder has a relative name: the message has the full path anyway.
  cd "$BATS_TEST_TMPDIR"
  SYSTEM_TMP=system-tmp
  # Every write stops halfway, writes nothing, or leaves nothing that can be read.
  for body in 'printf half' ':' 'rm -f "$doc"'; do
    design x.md
    cat "$REPO/x.md" > "$old"
    broken_cat "$body"
    # It returns 1 because of what stays in the temporary folder.
    draw x.md 2> /dev/null || :
    [ "$status" -eq 1 ] && [ -z "$output" ] || show
    [ "$(writes)" = 'new old ' ]
    if cmp -s "$REPO/x.md" "$old"; then
      echo "the document is not damaged" >&2
      return 1
    fi
    kept="$(printf '%s\n' "$stderr" | sed -n 's/^.*draw: the document is damaged: its complete text is in //p')"
    case "$kept" in /*) ;; *) show ;; esac
    cmp "$kept" "$old"
    # Nothing else stays.
    [ "$(find "$SYSTEM_TMP" -type f | wc -l)" -eq 1 ]
    rm -r "${kept%/*}"
  done
}

@test "draw_pdf_page" {
  local commit
  # The commit does not exist here: its first 7 characters are those of the expected page.
  commit="abc1234$(printf '%033d' 0)"
  design x.md "$ARCH_FIXTURES/plain.txt" "$commit"
  draw x.md
  draw x.md --pdf
  done_with pages=2 "html=$(pdf_dir)/map.html" pdf=none pdf_reason=no-browser
  cmp "$REPO/.dcb-architect/map.html" "$ARCH_FIXTURES/plain.html"
  [ "$(folder)" = ".gitignore map.html " ]

  # A document with CRLF gives the same page.
  awk '{ printf "%s\r\n", $0 }' "$REPO/x.md" > "$BATS_TEST_TMPDIR/crlf"
  cat "$BATS_TEST_TMPDIR/crlf" > "$REPO/x.md"
  draw x.md --pdf
  done_with pages=2 "html=$(pdf_dir)/map.html" pdf=none pdf_reason=no-browser
  cmp "$REPO/.dcb-architect/map.html" "$ARCH_FIXTURES/plain.html"

  # An inherited format does not empty the page, which replaces the one before.
  design x.md "$ARCH_FIXTURES/marked.txt" "$commit"
  draw x.md
  DCB_MAP_FORMAT=mermaid draw x.md --pdf
  done_with pages=3 "html=$(pdf_dir)/map.html" pdf=none pdf_reason=no-browser
  arch_page "$ARCH_FIXTURES/marked.txt" | cmp - "$REPO/.dcb-architect/map.html"
}

@test "draw_pdf_refuses_outdated" {
  local good="$BATS_TEST_TMPDIR/good"
  design x.md
  refuses 'reason=outdated' x.md --pdf
  [ ! -e "$REPO/.dcb-architect" ]
  draw x.md
  browser 'printf "%%PDF-1.4\n" > "$pdf"'
  draw x.md --pdf
  need "pdf=$(pdf_dir)/map.pdf"
  cat "$REPO/x.md" > "$good"

  # outdated SED: the good document after SED is out of date, and the older PDF stays.
  outdated() {
    sed "$1" "$good" > "$REPO/x.md"
    if cmp -s "$good" "$REPO/x.md"; then
      echo "no change: $1" >&2
      return 1
    fi
    refuses 'reason=outdated' x.md --pdf || return 1
    [ -f "$REPO/.dcb-architect/map.pdf" ]
  }
  outdated 's/^note | Only/note | Now only/'
  outdated 's/^- Only the loan/- Now only the loan/'
  outdated "s/^$START\$/&\\
/"
  outdated "/^$START\$/,/^$END\$/{ /^  b1/d; }"
  outdated "/^$START\$/,/^$END\$/{ /^<!-- /!d; }"

  # Line endings are not a difference, and neither is the text outside the marks.
  awk '{ printf "%s\r\n", $0 } END { print "more" }' "$good" > "$REPO/x.md"
  draw x.md --pdf
  [ "$status" -eq 0 ] || show
  awk -v start="$START" '{ printf "%s%s\n", $0, (on ? "" : "\r") } $0 == start { on = 1 }' "$good" > "$REPO/x.md"
  draw x.md --pdf
  [ "$status" -eq 0 ] || show
}

@test "draw_pdf_leaves_the_document_alone" {
  local before
  design x.md
  draw x.md
  touch -t 202001020304 "$REPO/x.md"
  before="$(ls -l "$REPO/x.md"; cksum < "$REPO/x.md")"
  browser 'printf "%%PDF-1.4\n" > "$pdf"'
  draw x.md --pdf
  need "pdf=$(pdf_dir)/map.pdf"
  [ "$(ls -l "$REPO/x.md"; cksum < "$REPO/x.md")" = "$before" ]
}

@test "draw_pdf_footer" {
  local head short
  # footer COMMIT TEXT: the footers of a design read at COMMIT end with TEXT.
  footer() {
    design x.md "$ARCH_FIXTURES/plain.txt" "$1"
    draw x.md
    DCB_TODAY=2026-03-04 draw x.md --pdf
    [ "$status" -eq 0 ] || show || return 1
    [ "$(grep -c -x -F "<footer>Town Library · 2026-01-15$2</footer>" "$REPO/.dcb-architect/map.html")" -eq 2 ] || {
      grep '<footer>' "$REPO/.dcb-architect/map.html" >&2
      return 1
    }
  }
  # The commit that was read, not the current one, in the short form of this repository.
  head="$(git -C "$REPO" rev-parse HEAD)"
  learn_git commit -q --allow-empty -m "feat: later"
  git -C "$REPO" config core.abbrev 11
  short="$(git -C "$REPO" rev-parse --short "$head")"
  [ "${#short}" -eq 11 ]
  footer "$head" " · $short"
  footer 0123456789012345678901234567890123456789 ' · 0123456'
  footer "$(printf '%064d' 7)" ' · 0000000'
  footer none ''
}

@test "draw_pdf_folder_is_invisible_to_git" {
  local index
  printf '!.dcb-architect\n!*.pdf\n' > "$REPO/.gitignore"
  design x.md
  draw x.md
  learn_git add -A
  learn_git commit -q -m "docs: design"
  index="$(git -C "$REPO" ls-files -s)"
  browser 'printf "%%PDF-1.4\n" > "$pdf"'
  draw x.md --pdf
  need "pdf=$(pdf_dir)/map.pdf"
  [ "$(folder)" = ".gitignore map.html map.pdf " ]
  [ "$(cat "$REPO/.dcb-architect/.gitignore")" = '*' ]
  [ -z "$(git -C "$REPO" status --porcelain)" ]
  git -C "$REPO" add -A
  [ "$(git -C "$REPO" ls-files -s)" = "$index" ]
}

@test "draw_pdf_folder_refusals" {
  local dir="$REPO/.dcb-architect" outside="$BATS_TEST_TMPDIR/outside"
  skip_on_windows
  design x.md
  draw x.md
  browser 'printf "%%PDF-1.4\n" > "$pdf"'
  mkdir "$outside"
  printf '*\n' > "$outside/.gitignore"

  ln -s "$outside" "$dir"
  refuses 'reason=symlink' x.md --pdf
  rm "$dir"
  ln -s "$BATS_TEST_TMPDIR/nowhere" "$dir"
  refuses 'reason=symlink' x.md --pdf
  rm "$dir"
  printf 'x\n' > "$dir"
  refuses 'reason=not-a-folder' x.md --pdf
  rm "$dir"
  mkdir "$dir"
  printf 'mine\n' > "$dir/map.pdf"
  refuses 'reason=foreign' x.md --pdf
  printf '*\n' > "$dir/.gitignore"
  learn_git add -f .dcb-architect/map.pdf
  refuses 'reason=tracked' x.md --pdf
  learn_git rm -q --cached .dcb-architect/map.pdf
  rm "$dir/map.pdf"
  ln -s "$outside/map.pdf" "$dir/map.pdf"
  refuses 'reason=symlink' x.md --pdf
  [ "$(ls -A "$outside")" = .gitignore ]
  [ ! -e "$BATS_TEST_TMPDIR/pid" ]

  # An empty folder is what an interrupted run leaves.
  rm "$dir/map.pdf" "$dir/.gitignore"
  draw x.md --pdf
  need "pdf=$(pdf_dir)/map.pdf"
  [ "$(folder)" = ".gitignore map.html map.pdf " ]
}

@test "draw_pdf_browser" {
  local start body
  design x.md
  draw x.md

  # Writes: the new PDF replaces the old one, and the leftovers of an earlier run go away.
  mkdir -p "$REPO/.dcb-architect/tmp.abc123/profile"
  printf '*\n' > "$REPO/.dcb-architect/.gitignore"
  printf 'old\n' > "$REPO/.dcb-architect/map.pdf"
  browser 'printf "%%PDF-1.4\nnew\n" > "$pdf"'
  draw x.md --pdf
  done_with pages=2 "html=$(pdf_dir)/map.html" "pdf=$(pdf_dir)/map.pdf" pdf_reason=
  [ "$(sed -n 2p "$REPO/.dcb-architect/map.pdf")" = new ]
  [ "$(folder)" = ".gitignore map.html map.pdf " ]

  # Fails, or writes something else: no old PDF stays next to a newer page.
  for body in 'printf "%%PDF-1.4\n" > "$pdf"; exit 3' 'printf "no pdf\n" > "$pdf"' 'exit 0'; do
    printf 'old\n' > "$REPO/.dcb-architect/map.pdf"
    browser "$body"
    draw x.md --pdf
    done_with pages=2 "html=$(pdf_dir)/map.html" pdf=none pdf_reason=failed
    [ "$(folder)" = ".gitignore map.html " ]
  done

  # Hangs, and ignores the polite signal too.
  printf 'old\n' > "$REPO/.dcb-architect/map.pdf"
  browser "trap '' TERM; while :; do sleep 1; done"
  start=$SECONDS
  DCB_LEARN_TIMEOUT=2 draw x.md --pdf
  done_with pages=2 "html=$(pdf_dir)/map.html" pdf=none pdf_reason=timeout
  [ "$((SECONDS - start))" -lt 15 ]
  ! kill -0 "$(cat "$BATS_TEST_TMPDIR/pid")" 2> /dev/null || false
  [ "$(folder)" = ".gitignore map.html " ]

  # None.
  printf 'old\n' > "$REPO/.dcb-architect/map.pdf"
  rm "$LEARN_TOOLS/chromium"
  draw x.md --pdf
  done_with pages=2 "html=$(pdf_dir)/map.html" pdf=none pdf_reason=no-browser
  [ "$(folder)" = ".gitignore map.html " ]
}

@test "draw_pdf_signal_leaves_nothing" {
  local sh_abs script rc=0 i
  sh_abs="$(command -v "$DCB_SH")"
  design x.md
  draw x.md
  mkdir "$REPO/.dcb-architect"
  printf '*\n' > "$REPO/.dcb-architect/.gitignore"
  printf 'old\n' > "$REPO/.dcb-architect/map.pdf"
  browser "trap '' TERM; while :; do sleep 1; done"
  TMPDIR="$SYSTEM_TMP" PATH="$LEARN_TOOLS" "$sh_abs" "$ARCH_DIR/scripts/draw.sh" "$REPO" x.md --pdf \
    > /dev/null 2>&1 3>&- &
  script=$!
  for i in 1 2 3 4 5 6 7 8 9 10; do
    [ ! -s "$BATS_TEST_TMPDIR/pid" ] || break
    sleep 1
  done
  kill "$script"
  wait "$script" || rc=$?
  [ "$rc" -eq 1 ]
  ! kill -0 "$(cat "$BATS_TEST_TMPDIR/pid")" 2> /dev/null || false
  [ "$(folder)" = ".gitignore map.html " ]
  [ -z "$(ls -A "$SYSTEM_TMP")" ]
}

@test "draw_pdf_timeout_value_is_checked" {
  local value
  design x.md
  draw x.md
  for value in soon 0 301 1000; do
    DCB_LEARN_TIMEOUT=$value draw x.md --pdf
    [ "$status" -eq 1 ] && [ -z "$output" ] || show
    [ ! -e "$REPO/.dcb-architect" ]
    # Only the browser has a time limit.
    DCB_LEARN_TIMEOUT=$value draw x.md
    done_with pages=2 mermaid=same
  done
}
