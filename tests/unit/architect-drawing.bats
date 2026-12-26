#!/usr/bin/env bats
# Unit tests for the marks of a change (scripts/lib/map.awk, shared with dcb-learn) and for the
# Mermaid text (scripts/lib/mermaid.awk).

load ../helpers/common
load ../helpers/architect

bats_require_minimum_version 1.5.0

setup() {
  DESC="$BATS_TEST_TMPDIR/map.txt"
  WORDS='words | Today | After | new | changed | removed'
}

# describe LINE...: write the description of the test.
describe() {
  printf '%s\n' "$@" > "$DESC"
}

page() {
  run --separate-stderr arch_page "${1:-$DESC}"
}

mermaid() {
  run --separate-stderr arch_mermaid "${1:-$DESC}"
}

# accepted: both drawings accept the description. Leaves the page in $output.
accepted() {
  mermaid
  [ "$status" -eq 0 ] || { echo "$output $stderr" >&2; return 1; }
  page
  [ "$status" -eq 0 ] || { echo "$output $stderr" >&2; return 1; }
}

# refused PROBLEM...: both drawings refuse the description, and print these problems and nothing
# else.
refused() {
  local want draw
  want="$(printf '%s\n' "$@" | awk '{ printf "problem.%d=%s\n", NR, $0 }')"
  for draw in page mermaid; do
    "$draw"
    [ "$status" -eq 5 ] && [ "$output" = "$want" ] || {
      printf '%s: status %s\nwant:\n%s\ngot:\n%s\n%s\n' "$draw" "$status" "$want" "$output" "$stderr" >&2
      return 1
    }
  done
}

# section N: page N of $output, the page of the last run.
section() {
  printf '%s\n' "$output" | awk -v want="$1" '/^<section>/ { n++ } n == want' | sed '/^<\/section>/q'
}

# holds TEXT / holds_not TEXT: the text on stdin has it, or does not.
holds() {
  local text
  text="$(cat)"
  case "$text" in *"$1"*) return 0 ;; esac
  printf 'missing: %s\nin:\n%s\n' "$1" "$text" >&2
  return 1
}

holds_not() {
  local text
  text="$(cat)"
  case "$text" in *"$1"*) printf 'unexpected: %s\nin:\n%s\n' "$1" "$text" >&2; return 1 ;; esac
}

# facts_of_page / facts_of_mermaid: what a drawing says, one fact per line, with the texts as in the
# description. In a flow Mermaid knows only persons and others, and the page draws one line for
# several steps.
facts_of_page() {
  LC_ALL=C awk '
    function plain(s) {
      gsub(/&lt;/, "<", s); gsub(/&gt;/, ">", s); gsub(/&quot;/, "\"", s); gsub(/&amp;/, "\\&", s)
      return s
    }
    # texts(class): the texts of a class on this line, joined with spaces.
    function texts(class,   s, out, start) {
      s = $0
      start = "<text class=\"" class "\""
      out = ""
      while (index(s, start)) {
        s = substr(s, index(s, start))
        sub(/^[^>]*>/, "", s)
        out = out (out == "" ? "" : " ") plain(substr(s, 1, index(s, "</text>") - 1))
      }
      return out
    }
    function first_class(   s) {
      s = $0
      sub(/^<[a-z]+ class="/, "", s)
      return substr(s, 1, index(s, "\"") - 1)
    }
    /^<h2>/ { p++; flow = 0; gsub(/<\/?h2>/, ""); print p " title " plain($0) }
    /class="b"/ { n = split(first_class(), c, " "); box[++boxes] = c[1]; print p " box " c[1] " mark=" (n > 1 ? c[2] : "") " " texts("t") " / " texts("n") }
    /class="w"/ { print p " word " first_class() " " texts("v") }
    /^<line/ { c1 = first_class(); sub(/^a ?/, "", c1); print p " line mark=" c1 (/dasharray/ ? " dashed" : "") }
    /class="h"/ { print p " arrow " texts("l") }
    /^<ol>/ { flow = 1; step = 0 }
    /^<li>/ {
      gsub(/<\/?li>/, "")
      if (!flow) { sub(/^<b>\?<\/b>/, "?"); print p " list " plain($0); next }
      step++
      if (i = index($0, " <b>?</b> ")) {
        print p " list ? " step ": " plain(substr($0, i + 10))
        $0 = substr($0, 1, i - 1) " ?"
      }
      print p " step " plain($0)
    }
  ' | awk '
    { line[NR] = $0 }
    $2 == "step" { flow[$1] = 1 }
    END {
      for (i = 1; i <= NR; i++) {
        split(line[i], f, " ")
        if (f[1] in flow && f[2] == "line") continue
        if (f[1] in flow && f[2] == "box" && f[3] != "person") sub(/box [a-z]+/, "box other", line[i])
        print line[i]
      }
    }' | LC_ALL=C sort
}

facts_of_mermaid() {
  LC_ALL=C awk '
    # plain(s, start): read start<decimal>; back.
    function plain(s, start,   out, n) {
      gsub(/<\/?span>/, "", s)
      gsub(/#8203;/, "", s)
      gsub(/<br\/>/, " ", s)
      out = ""
      while (match(s, start "[0-9]+;")) {
        n = substr(s, RSTART + length(start), RLENGTH - length(start) - 1) + 0
        out = out substr(s, 1, RSTART - 1) sprintf("%c", n)
        s = substr(s, RSTART + RLENGTH)
      }
      return out s
    }
    function quoted(   s) {
      s = substr($0, index($0, "\"") + 1)
      return substr(s, 1, index(s, "\"") - 1)
    }
    /^```mermaid$/ { fence = 1; next }
    /^```$/ { for (i = 0; i < arrows; i++) print p " line mark=" style[i] dash[i]; fence = arrows = 0; split("", style); next }
    !fence && /^\*\*/ { p++; print p " title " plain(substr($0, 3, length($0) - 4), "&#"); next }
    !fence && /^- / { sub(/^- /, ""); sub(/^\*\*\?\*\*/, "?"); print p " list " plain($0, "&#"); next }
    /^  b[0-9]+[\[(]/ {
      rest = $1
      sub(/^b[0-9]+/, "", rest)
      kind = (rest ~ /^\(\["/ ? "person" : rest ~ /^\["/ ? "part" : rest ~ /^\[\("/ ? "data" : "outside")
      mark = ""
      if (match($0, /:::[a-z]+$/)) mark = substr($0, RSTART + 3)
      n = split(quoted(), part, "<br/>")
      if (mark != "") {
        word = part[n--]
        print p " word " mark " " plain(substr(word, 2, length(word) - 2), "#")
      }
      print p " box " kind " mark=" mark " " plain(part[1], "#") " / " (n > 1 ? plain(part[2], "#") : "")
    }
    /^  (actor|participant) / { kind = ($1 == "actor" ? "person" : "other"); sub(/^  [a-z]+ b[0-9]+ as /, ""); print p " box " kind " mark= " plain($0, "#") " / " }
    /^  b[0-9]+ -(->|\.->)\|/ { dash[arrows++] = ($2 ~ /^-\./ ? " dashed" : ""); print p " arrow " plain(quoted(), "#") }
    /^  linkStyle / { sub(/^  linkStyle /, ""); split($1, which, ","); for (i in which) style[which[i]] = ($0 ~ /#15803d/ ? "new" : $0 ~ /#b45309/ ? "changed" : "removed") }
    /^  b[0-9]+-(-)?>>b[0-9]+: / { sub(/^[^:]*: /, ""); print p " step " plain($0, "#") }
  ' | LC_ALL=C sort
}

@test "drawing_of_learn_is_unchanged" {
  arch_awk "$ARCH_FIXTURES/plain.txt" -f "$DCB_REPO_ROOT/skills/dcb-learn/scripts/lib/map.awk" \
    > "$BATS_TEST_TMPDIR/plain.html"
  cmp "$BATS_TEST_TMPDIR/plain.html" "$ARCH_FIXTURES/plain.html"
}

@test "marks_make_two_pages" {
  page "$ARCH_FIXTURES/marked.txt"
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | sed -n 's/^<h2>\(.*\)<\/h2>$/\1/p')" = "Order e-mails · Today
Order e-mails · After the change
From the order to the e-mail" ]
  # Today is without the new items, and without the notes about the change.
  section 1 | holds '>Mail helper<'
  section 1 | holds_not '>E-mail queue<'
  section 1 | holds_not '>E-mail worker<'
  section 1 | holds_not '<li>An order no longer fails'
  [ "$(section 1 | grep -c '^<line')" -eq 6 ]
  # After is without the removed ones.
  section 2 | holds_not '>Mail helper<'
  section 2 | holds '>E-mail queue<'
  section 2 | holds '>E-mail worker<'
  section 2 | holds '<li>An order no longer fails'
  [ "$(section 2 | grep -c '^<line')" -eq 7 ]
  # The reason of an unsure arrow is under both pages, because both draw it.
  section 1 | holds '<li><b>?</b> E-mail company → Order service: The address'
  section 2 | holds '<li><b>?</b> E-mail company → Order service: The address'
  # A marked overview without a feature has its two pages too.
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | a | changed' 'box | a | part | 1 | 1 | A'
  accepted
  [ "$(printf '%s\n' "$output" | grep -c '^<section>')" -eq 2 ]
}

@test "marks_show_words_and_lines" {
  page "$ARCH_FIXTURES/marked.txt"
  [ "$status" -eq 0 ]
  # The box: its class, and a badge with the word.
  section 1 | holds '<g class="part removed"><rect class="b"'
  section 1 | grep -q '^<g class="removed"><rect class="w".*>removed</text></g>$'
  section 1 | holds '<g class="part changed"><rect class="b"'
  section 2 | holds '<g class="data new"><rect class="b"'
  section 2 | grep -q '^<g class="new"><rect class="w".*>new</text></g>$'
  [ "$(section 1 | grep -c 'class="w"')" -eq 2 ]
  [ "$(section 2 | grep -c 'class="w"')" -eq 3 ]
  # The arrow: its class, its arrowhead, and a further line in the label.
  section 1 | grep -q '^<line class="a removed".*marker-end="url(#m1-removed)"/>$'
  section 1 | holds '<marker id="m1-removed"'
  section 1 | holds '>(removed)</text>'
  section 2 | grep -q '^<line class="a new".*marker-end="url(#m2-new)"/>$'
  section 2 | holds '>(new)</text>'
  section 2 | holds '>(changed)</text>'
  # Color and thickness.
  printf '%s\n' "$output" | holds '.new .b,.a.new{stroke:#15803d;stroke-width:4}'
  printf '%s\n' "$output" | holds '.changed .b,.a.changed{stroke:#b45309;stroke-width:4}'
  printf '%s\n' "$output" | holds '.removed .b,.a.removed{stroke:#b91c1c;stroke-width:4}'
  # The words are the ones of the description. The flow has no marks.
  describe 'title | T' 'overview | O' 'words | Hoje | Depois | novo | mudou | <sai>' 'mark-box | b | removed' \
    'mark-arrow | a | b | removed' 'box | a | part | 1 | 1 | A' 'box | b | part | 2 | 1 | B' 'arrow | a | b | x' \
    'feature | F' 'box | b | part | 1 | 1 | B' 'step | b | b | S'
  accepted
  section 1 | holds '>&lt;sai&gt;</text>'
  section 1 | holds '>(&lt;sai&gt;)</text>'
  section 3 | holds_not 'removed'
}

@test "marks_badge_leaves_the_arrows_free" {
  local corner
  # An arrow that ends in the top right corner of the box: the badge goes to another one.
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | a | changed' 'box | a | part | 1 | 2 | A' \
    'box | b | part | 2 | 1 | B' 'arrow | b | a | x'
  accepted
  corner="$(section 1 | sed -n 's/^<g class="changed"><rect class="w" x="\([-0-9]*\).*/\1/p')"
  [ -n "$corner" ]
  # Box a goes from 10 to 156.
  [ "$corner" -lt 83 ]
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | a | changed' 'box | a | part | 1 | 2 | A' \
    'box | b | part | 2 | 2 | B' 'arrow | b | a | x'
  accepted
  corner="$(section 1 | sed -n 's/^<g class="changed"><rect class="w" x="\([-0-9]*\).*/\1/p')"
  [ "$corner" -gt 83 ]
}

@test "marks_today_uses_the_old_texts" {
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | a | changed | old note' 'mark-box | b | changed' \
    'mark-arrow | a | b | changed | old label' 'mark-arrow | b | a | changed' \
    'box | a | part | 1 | 1 | A | present note' 'box | b | part | 2 | 1 | B | same note' \
    'arrow | a | b | present label' 'arrow | b | a | same label'
  accepted
  section 1 | holds '>old note<'
  section 1 | holds '>old label<'
  section 1 | holds_not 'present'
  section 1 | holds '>same note<'
  section 1 | holds '>same label<'
  section 2 | holds '>present note<'
  section 2 | holds '>present label<'
  section 2 | holds_not 'old'
  section 2 | holds '>same note<'
  section 2 | holds '>same label<'
}

@test "marks_share_a_place" {
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | a | removed' 'mark-box | b | new' \
    'box | a | part | 1 | 1 | A' 'box | b | part | 1 | 1 | B' 'box | c | part | 2 | 1 | C'
  accepted
  section 1 | holds '>A<'
  section 1 | holds_not '>B<'
  section 2 | holds '>B<'
  section 2 | holds_not '>A<'
  # Any other pair meets on one of the pages. The refused box does not count as a box.
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | a | removed' 'mark-box | c | changed' \
    'box | a | part | 1 | 1 | A' 'box | b | part | 1 | 1 | B' 'box | c | part | 2 | 1 | C'
  refused 'line 7: two boxes at column 1, row 1'
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | b | new' \
    'box | a | part | 1 | 1 | A' 'box | b | part | 1 | 1 | B'
  refused 'line 4: unknown box: b' 'line 6: two boxes at column 1, row 1'
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | a | removed' 'mark-box | b | new' 'mark-box | c | new' \
    'box | a | part | 1 | 1 | A' 'box | b | part | 1 | 1 | B' 'box | c | part | 1 | 1 | C'
  refused 'line 6: unknown box: c' 'line 9: two boxes at column 1, row 1'
  # The marks are about the overview: in a flow, boxes with the same ids share nothing.
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | a | removed' 'mark-box | b | new' \
    'box | a | part | 1 | 1 | A' 'box | b | part | 1 | 1 | B' 'box | c | part | 2 | 1 | C' \
    'feature | F' 'box | a | part | 1 | 1 | A' 'box | b | part | 1 | 1 | B' 'step | a | a | S'
  refused 'line 11: two boxes at column 1, row 1'
}

@test "marks_arrow_follows_its_box" {
  local boxes='box | a | part | 1 | 1 | A
box | b | part | 2 | 1 | B
box | c | part | 3 | 1 | C'
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | b | new' "$boxes" 'arrow | a | b | x'
  refused 'line 8: the arrow from a to b must have the mark new, as the box b'
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | b | removed' "$boxes" 'arrow | b | c | x'
  refused 'line 8: the arrow from b to c must have the mark removed, as the box b'
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | b | new' 'mark-arrow | a | b | changed' "$boxes" 'arrow | a | b | x'
  refused 'line 9: the arrow from a to b must have the mark new, as the box b'
  # A new box and a removed one are never on the same page.
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | a | removed' 'mark-box | b | new' 'mark-arrow | a | b | new' \
    "$boxes" 'arrow | a | b | x'
  refused 'line 10: the arrow from a to b must have the mark removed, as the box a'
  # A changed box asks for nothing, and an arrow between two boxes that stay may have any mark.
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | b | changed' 'mark-arrow | b | c | new' "$boxes" \
    'arrow | a | b | x' 'arrow | b | c | y'
  accepted
}

@test "marks_refusals" {
  local long20=123456789012345678901 long10=12345678901 s58
  s58="$(printf '%058d' 0)"
  # The place of the lines.
  describe 'title | T' "$WORDS" 'overview | O' 'box | a | part | 1 | 1 | A'
  refused 'line 2: words outside a page'
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A' 'feature | F' "$WORDS" 'mark-box | a | new' \
    'mark-arrow | a | a | new' 'box | a | part | 1 | 1 | A' 'step | a | a | S'
  refused 'line 5: words belongs to the overview' 'line 6: mark-box belongs to the overview' \
    'line 7: mark-arrow belongs to the overview'
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A' "$WORDS" 'mark-box | a | new' 'mark-arrow | a | b | new'
  refused 'line 4: words must come before the first box' 'line 5: mark-box must come before the first box' \
    'line 6: mark-arrow must come before the first box'
  # The words.
  describe 'title | T' 'overview | O' 'mark-box | a | changed' 'mark-box | b | changed' "$WORDS" \
    'box | a | part | 1 | 1 | A' 'box | b | part | 2 | 1 | B'
  refused 'line 3: mark-box needs words before it'
  describe 'title | T' 'overview | O' 'mark-arrow | a | b | changed' 'box | a | part | 1 | 1 | A' \
    'box | b | part | 2 | 1 | B' 'arrow | a | b | x'
  refused 'line 3: mark-arrow needs words before it'
  describe 'title | T' 'overview | O' "$WORDS" "$WORDS" 'mark-box | a | changed' 'box | a | part | 1 | 1 | A'
  refused 'line 4: more than one words'
  describe 'title | T' 'overview | O' "$WORDS" 'box | a | part | 1 | 1 | A'
  refused 'line 3: words without a mark'
  describe 'title | T' 'overview | O' "words | $long20 | $long20 | $long10 | $long10 | $long10" 'mark-box | a | changed' \
    'box | a | part | 1 | 1 | A'
  refused 'line 3: word for today too long (20 characters)' 'line 3: word for after too long (20 characters)' \
    'line 3: word for new too long (10 characters)' 'line 3: word for changed too long (10 characters)' \
    'line 3: word for removed too long (10 characters)'
  describe 'title | T' 'overview | O' 'words | | After | new | changed |' 'mark-box | a | changed' 'box | a | part | 1 | 1 | A'
  refused 'line 3: empty word for today' 'line 3: empty word for removed'
  # The marks.
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | a | old' 'mark-arrow | a | b | old' 'box | a | part | 1 | 1 | A' \
    'box | b | part | 2 | 1 | B' 'arrow | a | b | x'
  refused 'line 4: the mark must be new, changed or removed' 'line 5: the mark must be new, changed or removed'
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | a | new | n' 'mark-box | b | removed | n' \
    'mark-arrow | c | d | new | n' 'mark-arrow | d | c | removed | n' 'box | a | part | 1 | 1 | A' \
    'box | b | part | 1 | 1 | B' 'box | c | part | 2 | 1 | C' 'box | d | part | 3 | 1 | D' 'arrow | c | d | x' 'arrow | d | c | x'
  refused 'line 4: only changed takes a text of today' 'line 5: only changed takes a text of today' \
    'line 6: only changed takes a text of today' 'line 7: only changed takes a text of today'
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | a | changed' 'mark-box | a | removed' 'mark-arrow | a | b | new' \
    'mark-arrow | a | b | new' 'box | a | part | 1 | 1 | A' 'box | b | part | 2 | 1 | B' 'arrow | a | b | x'
  refused 'line 5: a second mark for the box a' 'line 7: a second mark for the arrow from a to b'
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | z | new' 'mark-arrow | b | a | new' 'box | a | part | 1 | 1 | A' \
    'box | b | part | 2 | 1 | B' 'arrow | a | b | x' 'feature | F' 'box | z | part | 1 | 1 | Z' 'step | z | z | S'
  refused 'line 4: unknown box: z' 'line 5: no arrow from b to a'
  # The texts of today have the limits of the present ones.
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | a | changed | one two three four five six seven eight nine ten eleven twelve' \
    'mark-arrow | a | b | changed | one two three four five six seven' 'mark-arrow | b | a | changed | 12345678901234 1234567890123' \
    'box | a | part | 1 | 1 | A' 'box | b | part | 2 | 1 | B' 'arrow | a | b | x' 'arrow | b | a | x | unsure | Not found.'
  refused 'line 4: box note too long (2 lines of 24 characters)' 'line 5: arrow label too long (2 lines of 14 characters)' \
    'line 6: arrow label too long (2 lines of 14 characters)'
  # The number of fields.
  describe 'title | T' 'overview | O' 'words | Today | After | new | changed' 'words | 1 | 2 | 3 | 4 | 5 | 6' 'mark-box | a' \
    'mark-box | a | changed | n | n' 'mark-arrow | a | b' 'mark-arrow | a | b | changed | n | n' 'box | a | part | 1 | 1 | A'
  refused 'line 3: missing field in words' 'line 4: too many fields in words (a text cannot hold |)' \
    'line 5: missing field in mark-box' 'line 6: too many fields in mark-box (a text cannot hold |)' \
    'line 7: missing field in mark-arrow' 'line 8: too many fields in mark-arrow (a text cannot hold |)'
  # Each page keeps a box and a title that fits.
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | a | new' 'box | a | part | 1 | 1 | A'
  refused 'line 2: today needs a box that is not new'
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | a | removed' 'box | a | part | 1 | 1 | A'
  refused 'line 2: after needs a box that is not removed'
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | a | changed'
  refused 'line 2: page without boxes' 'line 4: unknown box: a'
  describe 'title | T' "overview | $s58" "$WORDS" 'mark-box | a | changed' 'box | a | part | 1 | 1 | A'
  refused 'line 2: page title too long (60 characters with the word for today or after)'
}

@test "marks_limits_count_per_page" {
  local c r edges plain
  plain="$(for r in 1 2 3; do for c in 1 2 3; do [ "$c$r" = 33 ] || echo "box | b$c$r | part | $c | $r | B"; done; done)"
  # 8 boxes that stay, a removed one and a new one: 10 lines, 9 on each page.
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | x | removed' 'mark-box | y | new' 'mark-box | z | new' "$plain" \
    'box | x | part | 3 | 3 | X' 'box | y | part | 3 | 3 | Y' 'box | z | part | 4 | 1 | Z'
  refused 'line 17: more than 9 boxes on this page'
  sed -e '/| z |/d' "$DESC" > "$DESC.fits"
  mv "$DESC.fits" "$DESC"
  accepted
  # 13 arrows that stay, a removed one and a new one.
  edges="$(for r in 1 2 3; do echo "arrow | b1$r | b2$r | x"; echo "arrow | b1$r | b0$r | x"; done
    for c in 0 1 2; do echo "arrow | b${c}1 | b${c}2 | x"; echo "arrow | b${c}2 | b${c}3 | x"; done; echo 'arrow | b21 | b11 | x')"
  plain="$(for r in 1 2 3; do for c in 0 1 2; do echo "box | b$c$r | part | $((c + 1)) | $r | B"; done; done)"
  describe 'title | T' 'overview | O' "$WORDS" 'mark-arrow | b22 | b12 | new' 'mark-arrow | b23 | b13 | removed' \
    'mark-arrow | b02 | b12 | removed' "$plain" "$edges" 'arrow | b22 | b12 | x' 'arrow | b23 | b13 | x' 'arrow | b02 | b12 | x'
  refused 'line 31: more than 14 arrows on this page'
  sed -e '/| b02 | b12 |/d' "$DESC" > "$DESC.fits"
  mv "$DESC.fits" "$DESC"
  accepted
  # The notes are only on the page of after, and a reason goes with its arrow.
  describe 'title | T' 'overview | O' "$WORDS" 'mark-arrow | a | b | removed' 'box | a | part | 1 | 1 | A' \
    'box | b | part | 2 | 1 | B' 'arrow | a | b | x | unsure | Not found.' "$(for r in 1 2 3 4 5 6 7 8 9 10; do echo 'note | N'; done)"
  accepted
  sed -e 's/| removed$/| changed/' "$DESC" > "$DESC.more"
  mv "$DESC.more" "$DESC"
  refused 'line 17: more than 10 sentences on this page'
}

@test "marks_crossing_counts_per_page" {
  # The new arrow passes where the removed box was.
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | b | removed' 'mark-arrow | a | c | new' \
    'box | a | part | 1 | 1 | A' 'box | b | part | 2 | 1 | B' 'box | c | part | 3 | 1 | C' 'arrow | a | c | x'
  accepted
}

@test "mermaid_same_boxes_and_arrows_as_the_page" {
  local f
  for f in marked hostile; do
    arch_page "$ARCH_FIXTURES/$f.txt" | facts_of_page > "$BATS_TEST_TMPDIR/$f.page"
    arch_mermaid "$ARCH_FIXTURES/$f.txt" | facts_of_mermaid > "$BATS_TEST_TMPDIR/$f.mermaid"
    diff "$BATS_TEST_TMPDIR/$f.page" "$BATS_TEST_TMPDIR/$f.mermaid"
  done
  # The facts are really there.
  output="$(cat "$BATS_TEST_TMPDIR/marked.mermaid")"
  need '1 title Order e-mails · Today'
  need '1 box part mark=changed Order service / saves the order and waits for the e-mail'
  need '2 box part mark=changed Order service / saves the order and answers at once'
  need '2 word new new'
  need '1 arrow sends the cart and waits (changed)'
  need '2 arrow reports errors ?'
  need '1 line mark=removed'
  need '1 line mark= dashed'
  need '3 box person mark= Customer / '
  need '3 step The company says that the e-mail was accepted. ?'
  output="$(cat "$BATS_TEST_TMPDIR/hostile.mermaid")"
  need '2 list <script>alert(1)</script>'
  need '2 list ? ação ç 注文 → 1. item: https://example.com www.example.com a@example.com'
  need '2 box part mark=new 1. item / ação ç 注文'
  need '2 word new fa:fa-car'
  need '3 title <script>alert(1)</script>'
  need '3 box person mark= "quoted" [a](b) / '
  need '2 box person mark= "quoted" [a](b) / `code` $$x$$ $x$'
  need '2 arrow $$x$$ $x$'
  need '5 title $$x$$ $x$ :id:'
  need '5 list ? 2: $$x$$ $x$'
}

@test "mermaid_expected_files" {
  local f
  for f in marked hostile; do
    mermaid "$ARCH_FIXTURES/$f.txt"
    [ "$status" -eq 0 ]
    printf '%s\n' "$output" | diff - "$ARCH_FIXTURES/$f.md"
  done
}

@test "mermaid_refuses_what_the_page_refuses" {
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A' 'box | b | part | 2 | 1 | B' \
    'box | c | part | 3 | 1 | C' 'arrow | a | c | x'
  refused 'line 6: the arrow from a to c crosses the box b: move a box'
  # Only the page of after has the box in the way.
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | b | new' 'box | a | part | 1 | 1 | A' \
    'box | b | part | 2 | 1 | B' 'box | c | part | 3 | 1 | C' 'arrow | a | c | x'
  refused 'line 8: the arrow from a to c crosses the box b: move a box'
  # Both pages have it: said once.
  describe 'title | T' 'overview | O' "$WORDS" 'mark-box | b | changed' 'box | a | part | 1 | 1 | A' \
    'box | b | part | 2 | 1 | B' 'box | c | part | 3 | 1 | C' 'arrow | a | c | x'
  refused 'line 8: the arrow from a to c crosses the box b: move a box'
}

@test "mermaid_format_prints_no_page" {
  DCB_MAP_FORMAT=mermaid run --separate-stderr arch_awk "$ARCH_FIXTURES/marked.txt" -f "$ARCH_DIR/scripts/lib/map.awk"
  [ "$status" -eq 0 ]
  [ -z "$output" ]
}

@test "mermaid_unsure" {
  describe 'title | T' 'overview | O' 'box | a | person | 1 | 1 | A' 'box | b | part | 2 | 1 | B' \
    'arrow | a | b | sure' 'arrow | b | a | maybe | unsure | Not found.' 'feature | F' 'box | a | person | 1 | 1 | A' \
    'box | b | part | 2 | 1 | B' 'step | a | b | Sure.' 'step | b | a | Maybe. | unsure | No test.'
  mermaid
  [ "$status" -eq 0 ]
  need '  b1 -->|"sure"| b2'
  need '  b2 -.->|"maybe ?"| b1'
  need '- **?** B → A: Not found&#46;'
  need '  b1->>b2: Sure.'
  need '  b2-->>b1: Maybe. ?'
  need '- **?** 2: No test&#46;'
}

@test "mermaid_escapes_every_ascii_sign" {
  local code sign in out
  code=33
  while [ "$code" -le 126 ]; do
    # shellcheck disable=SC2059
    sign="$(printf "\\$(printf %03o "$code")")"
    case "$sign" in
      [A-Za-z0-9] | '|') code=$((code + 1)); continue ;;
    esac
    in="a#$code;b"
    out="a&#$code;b"
    case "$sign" in . | , | - | _ | /) in="a${sign}b" ;; '$') in='a#36;#8203;b' ;; esac
    case "$sign" in ,) out="a,b" ;; '$' | : | @) out="a<span>&#$code;</span>b" ;; esac
    describe 'title | T' "overview | a${sign}b" "words | a${sign}b | After | a${sign}b | changed | removed" 'mark-box | b | new' \
      'mark-arrow | a | b | new' "box | a | person | 1 | 1 | a${sign}b | a${sign}b" 'box | b | part | 2 | 1 | B' \
      "arrow | a | b | a${sign}b | unsure | a${sign}b" "note | a${sign}b" "feature | a${sign}b" "box | a | part | 1 | 1 | a${sign}b" \
      "step | a | a | a${sign}b | unsure | a${sign}b"
    mermaid
    [ "$status" -eq 0 ]
    need "**$out · $out**"
    need "  b1([\"$in<br/>$in\"])"
    need "  b2[\"B<br/>($in)\"]:::new"
    need "  b1 -.->|\"$in ?<br/>($in)\"| b2"
    need "- $out"
    need "- **?** $out → B: $out"
    need "**$out**"
    need "  participant b1 as $in"
    need "  b1-->>b1: $in ?"
    need "- **?** 1: $out"
    code=$((code + 1))
  done
}

@test "mermaid_keeps_icon_names_as_text" {
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | fa:fa-car | fab:fa-x :fa-y' 'feature | F' 'box | a | part | 1 | 1 | A' \
    'step | a | a | fa:fa-car'
  mermaid
  [ "$status" -eq 0 ]
  need '  b1["fa#58;#8203;fa-car<br/>fab#58;#8203;fa-x #58;#8203;fa-y"]'
  need '  b1->>b1: fa#58;#8203;fa-car'
}

@test "mermaid_keeps_formulas_as_text" {
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | $$x^2$$ | $x$' 'feature | F' 'box | a | part | 1 | 1 | A' \
    'step | a | a | $$x$$'
  mermaid
  [ "$status" -eq 0 ]
  need '  b1["#36;#8203;#36;#8203;x#94;2#36;#8203;#36;#8203;<br/>#36;#8203;x#36;#8203;"]'
  need '  b1->>b1: #36;#8203;#36;#8203;x#36;#8203;#36;#8203;'
}

@test "mermaid_markdown_makes_no_link_emoji_or_formula" {
  local dot='<span>&#46;</span>' colon='<span>&#58;</span>' at='<span>&#64;</span>' dollar='<span>&#36;</span>'
  describe 'title | T' 'overview | www.example.com :id:' 'box | a | part | 1 | 1 | www.a.b' 'box | b | part | 2 | 1 | B' \
    'arrow | a | b | x | unsure | See WWW.example.com' \
    'note | https://example.com a@example.com' 'note | WWW.a.b wWw.c' 'note | awww.a wwww.b (www.c' 'note | www.www.d' \
    'note | ww.a www..b www' 'note | :id: $$x$$ $x$'
  mermaid
  [ "$status" -eq 0 ]
  need "**www${dot}example&#46;com ${colon}id${colon}**"
  need "- https${colon}&#47;&#47;example&#46;com a${at}example&#46;com"
  # The dot after www, in any case and wherever it stands. No other dot.
  need "- WWW${dot}a&#46;b wWw${dot}c"
  need "- awww${dot}a wwww${dot}b &#40;www${dot}c"
  need "- www${dot}www${dot}d"
  need "- ww&#46;a www${dot}&#46;b www"
  need "- ${colon}id${colon} ${dollar}${dollar}x${dollar}${dollar} ${dollar}x${dollar}"
  # The signs that the script writes itself stay as they are.
  need "- **?** www${dot}a&#46;b → B: See WWW${dot}example&#46;com"
}

@test "mermaid_wraps_long_sentences" {
  local wide word
  # 65 wide characters without a space: 130 columns. Breaks fall between characters.
  wide="$(printf '注%.0s' {1..30})"
  word="$(printf '%070d' 0)"
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A' 'feature | F' 'box | a | part | 1 | 1 | A' \
    'step | a | a | It adds a message with the number of the order, and does not wait for the e-mail to be sent.' \
    "step | a | a | $wide${wide}注文注文注" "step | a | a | See $word now." \
    'step | a | a | 123456789 123456789 123456789 123456789 123456789 1234567890 x'
  mermaid
  [ "$status" -eq 0 ]
  need '  b1->>b1: It adds a message with the number of the order, and does not<br/>wait for the e-mail to be sent.'
  need "  b1->>b1: $wide<br/>$wide<br/>注文注文注"
  need "  b1->>b1: See<br/>${word:0:60}<br/>${word:0:10} now."
  # Exactly 60 characters fit a line.
  need '  b1->>b1: 123456789 123456789 123456789 123456789 123456789 1234567890<br/>x'
}
