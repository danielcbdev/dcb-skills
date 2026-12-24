#!/usr/bin/env bats
# Unit tests for dcb-learn's diagram (scripts/map.sh, scripts/lib/map.awk).

load ../helpers/common
load ../helpers/learn

bats_require_minimum_version 1.5.0

setup() {
  learn_repo
  learn_study
  learn_tool_path
  STUDY="$(cd "$REPO" && pwd -P)/.dcb-learn"
  export DCB_UNAME=Linux DCB_TODAY=2026-01-15 DCB_LEARN_TIMEOUT=20
}

# map: run map.sh with a PATH that holds only the utilities of spec 02 and the fake browser.
map() {
  local sh_abs
  sh_abs="$(command -v "$DCB_SH")"
  PATH="$LEARN_TOOLS" run --separate-stderr "$sh_abs" "$LEARN_DIR/scripts/map.sh" "${1:-$REPO}"
}

# browser BODY: install a fake browser named chromium. It records its arguments in
# $BATS_TEST_TMPDIR/args, and its body sees $pdf (the requested file).
browser() {
  cat > "$LEARN_TOOLS/chromium" << EOF
#!/bin/sh
printf '%s\n' "\$@" > "$BATS_TEST_TMPDIR/args"
for a do case \$a in --print-to-pdf=*) pdf=\${a#*=} ;; --user-data-dir=*) mkdir -p "\${a#*=}/Default" ;; esac; done
$1
EOF
  chmod +x "$LEARN_TOOLS/chromium"
}

# describe LINE...: write map.txt.
describe() {
  printf '%s\n' "$@" > "$STUDY/map.txt"
}

sample() {
  cat > "$STUDY/map.txt" << 'EOF'
# The shop
title | Example shop

overview | Overview
box | customer | person | 1 | 1 | Customer | buys
box | site | part | 2 | 1 | Site | shows products
box | api | part | 3 | 1 | Order service | receives orders
box | db | data | 3 | 2 | Database
box | mail | outside | 4 | 1 | E-mail service
arrow | customer | site | chooses
arrow | site | api | sends the order
arrow | api | db | saves
arrow | api | mail | tells the customer | unsure | The address of the service was not found.
note | The order service is the only part that writes in the database.

feature | Refund of an order
box | site | part | 1 | 1 | Site
box | api | part | 2 | 1 | Order service
box | db | data | 3 | 1 | Database
step | site | api | The customer asks for the refund.
step | api | api | The service checks the 30 days.
step | api | db | The order becomes refunded.
step | api | site | The site shows the answer.
step | site | api | The site confirms. | unsure | No test covers it.
EOF
}

html() {
  cat "$STUDY/map.html"
}

# problem TEXT: the last run was refused, and TEXT is one of the problems.
problem() {
  [ "$status" -eq 5 ] || { echo "status $status: $output $stderr" >&2; return 1; }
  need "map=refused" || return 1
  printf '%s\n' "$output" | grep '^problem\.[0-9]*=' | grep -q -F -e "$1" || {
    echo "missing problem: $1" >&2
    echo "$output" >&2
    return 1
  }
}

@test "map_usage" {
  learn_script map.sh
  [ "$status" -eq 2 ]
  learn_script map.sh a b
  [ "$status" -eq 2 ]
}

@test "map_draws_pages" {
  sample
  map
  [ "$status" -eq 0 ]
  need "map=done"
  need "pages=2"
  need "html=$STUDY/map.html"
  need "pdf=none"
  need "pdf_reason=no-browser"
  [ "$(html | grep -c '<section>')" -eq 2 ]
  [ "$(html | grep -o '<rect class="b"' | wc -l)" -eq 8 ]
  html | grep -q '<h2>Refund of an order</h2>'
  html | grep -q '>Order service<'
  html | grep -q 'The order service is the only part that writes in the database.'
  html | head -1 | grep -q '^<!DOCTYPE html>'
  # Nothing else appears in the folder, and Git sees nothing.
  [ "$(ls -A "$STUDY" | LC_ALL=C sort | tr '\n' ' ')" = ".gitignore map.html map.txt " ]
  [ -z "$(git -C "$REPO" status --porcelain)" ]
}

@test "map_escapes_text" {
  describe 'title | A & B "shop" <b>' 'overview | <script>alert(1)</script>' \
    "box | a | part | 1 | 1 | <img src=x> | it's & <i>" 'box | b | part | 2 | 1 | B' \
    'arrow | a | b | <a&b>' 'note | </section><script>x</script>'
  map
  [ "$status" -eq 0 ]
  ! html | grep -i -q -e '<script' -e '<img' -e '<i>' -e '<b>' || false
  html | grep -q -F '&lt;script&gt;alert(1)&lt;/script&gt;'
  html | grep -q -F 'A &amp; B &quot;shop&quot; &lt;b&gt;'
  html | grep -q -F '&lt;a&amp;b&gt;'
}

@test "map_has_no_script_or_outside_address" {
  sample
  map
  [ "$status" -eq 0 ]
  html | grep -q -F "default-src 'none'; style-src 'unsafe-inline'"
  ! html | grep -i -q -e 'http:' -e 'https:' -e 'src=' -e 'href' -e '@import' -e 'url(//' -e 'javascript' || false
}

@test "map_footer" {
  sample
  map
  html | grep -q -F "<footer>Example shop · 2026-01-15 · $(git -C "$REPO" rev-parse --short HEAD)</footer>"
  [ "$(html | grep -c '<footer>')" -eq 2 ]
}

@test "map_unsure_is_dashed_and_explained" {
  sample
  map
  # One dashed line per page: the unsure arrow, and no line of the refund, whose arrow also has a
  # confirmed step.
  [ "$(html | grep -c 'stroke-dasharray')" -eq 1 ]
  html | grep -q -F 'Order service → E-mail service: The address of the service was not found.'
  html | grep -q -F '>1, 5?<'
  html | grep -q -F '<li>The site confirms. <b>?</b> No test covers it.</li>'
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A' 'feature | F' \
    'box | a | part | 1 | 1 | A' 'box | b | part | 2 | 1 | B' 'step | a | b | Maybe. | unsure | Not found.'
  map
  [ "$status" -eq 0 ]
  [ "$(html | grep -c 'stroke-dasharray')" -eq 1 ]
  html | grep -q -F '>1?<'
}

@test "map_step_numbers_and_inner_steps" {
  sample
  map
  html | grep -q -F '>2<'
  html | grep -q -F '>3<'
  html | grep -q -F '>4<'
  html | grep -q '<li>The service checks the 30 days.</li>'
  [ "$(html | grep -c '<ol>')" -eq 1 ]
}

@test "map_opposite_arrows_do_not_overlap" {
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A' 'box | b | part | 2 | 1 | B' \
    'arrow | a | b | asks' 'arrow | b | a | answers'
  map
  [ "$status" -eq 0 ]
  # Two horizontal lines at different heights.
  [ "$(html | sed -n 's/.*<line [^>]*y1="\([0-9.]*\)".*/\1/p' | sort -u | wc -l)" -eq 2 ]
}

@test "map_counts_characters" {
  # 15 accented characters fit a line of 15; 16 do not. Wide characters count as two.
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | ááááááááááááááá ééééééééééééééé'
  map
  [ "$status" -eq 0 ]
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | áááááááááááááááá'
  map
  problem 'line 3: box name too long'
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | 注文サービス'
  map
  [ "$status" -eq 0 ]
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | 注文サービス注文'
  map
  problem 'line 3: box name too long'
}

@test "map_refuses_page_order" {
  describe 'overview | O' 'box | a | part | 1 | 1 | A'
  map
  problem 'line 1: the title must come first'
  describe 'title | T' 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A'
  map
  problem 'line 2: more than one title'
  describe 'title | T' 'feature | F' 'box | a | part | 1 | 1 | A' 'step | a | a | S'
  map
  problem 'line 2: the first page must be the overview'
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A' 'overview | O' 'box | a | part | 1 | 1 | A'
  map
  problem 'line 4: more than one overview'
  describe 'title | T'
  map
  problem 'line 1: no overview'
  describe '# nothing'
  map
  problem 'line 1: no title'
  : > "$STUDY/map.txt"
  map
  problem 'line 1: no title'
  describe 'title | T' 'box | a | part | 1 | 1 | A' 'overview | O'
  map
  problem 'line 2: box outside a page'
  problem 'line 3: page without boxes'
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A' 'feature | F' 'box | a | part | 1 | 1 | A'
  map
  problem 'line 4: feature without steps'
}

@test "map_refuses_too_much" {
  local i
  {
    printf '%s\n' 'title | T' 'overview | O'
    for i in 1 2 3 4 5; do echo "box | a$i | part | $i | 1 | A"; echo "box | b$i | part | $i | 2 | B"; done
  } > "$STUDY/map.txt"
  map
  problem 'line 12: more than 9 boxes'
  {
    printf '%s\n' 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A'
    for i in 1 2 3 4 5 6 7; do printf 'feature | F\nbox | a | part | 1 | 1 | A\nstep | a | a | S\n'; done
  } > "$STUDY/map.txt"
  map
  problem 'line 22: more than 6 feature pages'
  {
    printf '%s\n' 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A'
    for i in 1 2 3 4 5 6 7 8 9 10 11; do echo 'note | N'; done
  } > "$STUDY/map.txt"
  map
  problem 'line 14: more than 10 sentences'
  {
    printf '%s\n' 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A' 'feature | F' 'box | a | part | 1 | 1 | A'
    for i in 1 2 3 4 5 6 7 8 9 10 11; do echo 'step | a | a | S'; done
  } > "$STUDY/map.txt"
  map
  problem 'line 16: more than 10 steps'
}

@test "map_refuses_boxes" {
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A' 'box | b | part | 1 | 1 | B' \
    'box | a | part | 2 | 1 | C' 'box | C D | part | 3 | 1 | D' 'box | e | thing | 3 | 1 | E' \
    'box | f | part | 6 | 1 | F' 'box | g | part | 1 | 4 | G' 'box | h | part | 1' 'box | i | part | 2 | 2 |' \
    'box | j | part | 2 | 3 | J | n | extra' 'box | k | part | one | 1 | K'
  map
  problem 'line 4: two boxes at column 1, row 1'
  problem 'line 5: two boxes with the id a'
  problem 'line 6: the id'
  problem 'line 7: the kind must be person, part, data or outside'
  problem 'line 8: the column must be 1 to 5'
  problem 'line 9: the row must be 1 to 3'
  problem 'line 10: missing field'
  problem 'line 11: empty box name'
  problem 'line 12: too many fields'
  problem 'line 13: the column must be 1 to 5'
}

@test "map_refuses_arrows" {
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A' 'box | b | part | 2 | 1 | B' \
    'box | c | part | 3 | 1 | C' 'arrow | a | nowhere | x' 'arrow | a | a | x' 'arrow | a | b | x | maybe' \
    'arrow | a | b | x | unsure' 'step | a | b | x' 'arrow | a | b | one' 'arrow | a | b | two'
  map
  problem 'line 6: unknown box: nowhere'
  problem 'line 7: an arrow needs two different boxes'
  problem 'line 8: expected unsure'
  problem 'line 9: missing reason'
  problem 'line 10: step belongs to a feature page'
  problem 'line 12: a second arrow from a to b'
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A' 'feature | F' 'box | a | part | 1 | 1 | A' \
    'arrow | a | a | x' 'note | n' 'step | a | a | S' 'step | a | a | S | unsure'
  map
  problem 'line 9: missing reason'
  problem 'line 6: arrow belongs to the overview'
  problem 'line 7: note belongs to the overview'
}

@test "map_refuses_arrow_across_a_box" {
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A' 'box | b | part | 2 | 1 | B' \
    'box | c | part | 3 | 1 | C' 'arrow | a | c | x'
  map
  problem 'line 6: the arrow from a to c crosses the box b'
  # Vertical and diagonal.
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A' 'box | b | part | 1 | 2 | B' \
    'box | c | part | 1 | 3 | C' 'arrow | c | a | x'
  map
  problem 'crosses the box b'
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A' 'box | b | part | 2 | 2 | B' \
    'box | c | part | 3 | 3 | C' 'arrow | a | c | x'
  map
  problem 'crosses the box b'
  # Around it is fine.
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A' 'box | b | part | 2 | 1 | B' \
    'box | c | part | 3 | 2 | C' 'arrow | a | c | x'
  map
  [ "$status" -eq 0 ]
  # A feature page follows the same rule.
  describe 'title | T' 'overview | O' 'box | a | part | 1 | 1 | A' 'feature | F' 'box | a | part | 1 | 1 | A' \
    'box | b | part | 2 | 1 | B' 'box | c | part | 3 | 1 | C' 'step | a | c | S'
  map
  problem 'line 8: the arrow from a to c crosses the box b'
}

@test "map_refuses_long_text" {
  local s61 s131
  s61="$(printf '%061d' 0)"
  s131="$(printf '%0131d' 0)"
  describe "title | $s61" "overview | $s61" 'box | a | part | 1 | 1 | one two three four five six seven' \
    'box | b | part | 2 | 1 | B | one two three four five six seven eight nine ten eleven twelve' \
    'arrow | a | b | one two three four five six seven' "note | $s131"
  map
  problem 'line 1: title too long'
  problem 'line 2: page title too long'
  problem 'line 3: box name too long'
  problem 'line 4: box note too long'
  problem 'line 5: arrow label too long'
  problem 'line 6: sentence too long'
}

@test "map_refuses_control_and_invisible_characters" {
  printf 'title | T\noverview | O\nbox | a | part | 1 | 1 | A\033[31m\n' > "$STUDY/map.txt"
  map
  problem 'line 3: control character'
  printf 'title | T\noverview | O\nbox | a | part | 1 | 1 | A\342\200\256B\n' > "$STUDY/map.txt"
  map
  problem 'line 3: control character'
  printf 'title | T\noverview | O\nwhat | a\n' > "$STUDY/map.txt"
  map
  problem 'line 3: unknown item: what'
}

@test "map_refusal_changes_nothing" {
  local before
  sample
  printf 'old html\n' > "$STUDY/map.html"
  printf 'old pdf\n' > "$STUDY/map.pdf"
  printf 'arrow | site | nowhere | x\n' >> "$STUDY/map.txt"
  browser 'printf "%%PDF-1.4\n" > "$pdf"'
  before="$(learn_tree)"
  map
  [ "$status" -eq 5 ]
  [ "$before" = "$(learn_tree)" ]
  [ ! -e "$BATS_TEST_TMPDIR/args" ]
}

@test "map_accepts_crlf" {
  sample
  { printf '\357\273\277'; awk '{ printf "%s\r\n", $0 }' "$STUDY/map.txt"; } > "$BATS_TEST_TMPDIR/m"
  map
  html > "$BATS_TEST_TMPDIR/lf.html"
  cat "$BATS_TEST_TMPDIR/m" > "$STUDY/map.txt"
  map
  [ "$status" -eq 0 ]
  html | cmp - "$BATS_TEST_TMPDIR/lf.html"
}

@test "map_missing_oversized_symlink" {
  skip_on_windows
  map
  [ "$status" -eq 5 ]
  need "reason=missing"
  dd if=/dev/zero of="$STUDY/map.txt" bs=1024 count=65 2> /dev/null
  map
  [ "$status" -eq 5 ]
  need "reason=oversized"
  rm "$STUDY/map.txt"
  ln -s "$REPO/README.md" "$STUDY/map.txt"
  map
  [ "$status" -eq 5 ]
  need "reason=symlink"
  rm "$STUDY/map.txt"
  sample
  ln -s "$BATS_TEST_TMPDIR/target" "$STUDY/map.html"
  map
  [ "$status" -eq 5 ]
  need "reason=symlink"
  [ ! -e "$BATS_TEST_TMPDIR/target" ]
  rm -r "$STUDY"
  map
  [ "$status" -eq 5 ]
  need "reason=absent"
}

@test "map_browser_writes_pdf" {
  sample
  browser 'printf "%%PDF-1.4\nnew\n" > "$pdf"'
  printf 'old\n' > "$STUDY/map.pdf"
  map
  [ "$status" -eq 0 ]
  need "pdf=$STUDY/map.pdf"
  need "pdf_reason="
  [ "$(sed -n 2p "$STUDY/map.pdf")" = new ]
  [ "$(ls -A "$STUDY" | LC_ALL=C sort | tr '\n' ' ')" = ".gitignore map.html map.pdf map.txt " ]
}

@test "map_browser_fails" {
  sample
  printf 'old\n' > "$STUDY/map.pdf"
  browser 'printf "%%PDF-1.4\n" > "$pdf"; exit 3'
  map
  [ "$status" -eq 0 ]
  need "map=done"
  need "pdf=none"
  need "pdf_reason=failed"
  [ ! -e "$STUDY/map.pdf" ]
  [ -s "$STUDY/map.html" ]
}

@test "map_browser_writes_garbage" {
  sample
  printf 'old\n' > "$STUDY/map.pdf"
  browser 'printf "not a pdf\n" > "$pdf"'
  map
  need "pdf_reason=failed"
  [ ! -e "$STUDY/map.pdf" ]
  browser 'exit 0'
  map
  need "pdf_reason=failed"
  [ ! -e "$STUDY/map.pdf" ]
}

@test "map_browser_hangs" {
  local pid start
  sample
  printf 'old\n' > "$STUDY/map.pdf"
  # Ignores the polite signal too.
  browser "trap '' TERM; echo \$\$ > '$BATS_TEST_TMPDIR/pid'; while :; do sleep 1; done"
  start=$SECONDS
  DCB_LEARN_TIMEOUT=2 map
  [ "$status" -eq 0 ]
  need "pdf_reason=timeout"
  [ "$((SECONDS - start))" -lt 15 ]
  [ ! -e "$STUDY/map.pdf" ]
  pid="$(cat "$BATS_TEST_TMPDIR/pid")"
  ! kill -0 "$pid" 2> /dev/null || false
  [ "$(ls -A "$STUDY" | LC_ALL=C sort | tr '\n' ' ')" = ".gitignore map.html map.txt " ]
}

@test "map_browser_flags" {
  sample
  browser 'printf "%%PDF-1.4\n" > "$pdf"'
  map
  [ "$status" -eq 0 ]
  output="$(cat "$BATS_TEST_TMPDIR/args")"
  need "--headless"
  need "--host-resolver-rules=MAP * ~NOTFOUND"
  need "--proxy-server=127.0.0.1:9"
  need "--proxy-bypass-list=<-loopback>"
  need "--disable-background-networking"
  need "--disable-component-update"
  need "--disable-sync"
  need "--disable-extensions"
  need "--use-mock-keychain"
  need "--password-store=basic"
  need "--no-first-run"
  lack_re '^--no-sandbox'
  # The profile and the PDF are in a private folder of the study.
  printf '%s\n' "$output" | grep -q "^--user-data-dir=$STUDY/tmp\.[^/]*/profile$"
  printf '%s\n' "$output" | grep -q "^--print-to-pdf=$STUDY/tmp\.[^/]*/map.pdf$"
}

@test "map_url_is_encoded" {
  skip_on_windows
  mv "$REPO" "$BATS_TEST_TMPDIR/a #1 100% ação"
  REPO="$BATS_TEST_TMPDIR/a #1 100% ação"
  STUDY="$(cd "$REPO" && pwd -P)/.dcb-learn"
  sample
  browser 'printf "%%PDF-1.4\n" > "$pdf"'
  map
  [ "$status" -eq 0 ]
  need "pdf=$STUDY/map.pdf"
  tail -1 "$BATS_TEST_TMPDIR/args" | grep -q '^file:///.*/a%20%231%20100%25%20a%C3%A7%C3%A3o/\.dcb-learn/tmp\.[^/]*/map\.html$'
}

@test "map_removes_old_leftovers" {
  sample
  mkdir -p "$STUDY/tmp.abc123/profile"
  printf 'x\n' > "$STUDY/tmp.abc123/profile/x"
  map
  [ "$status" -eq 0 ]
  [ ! -e "$STUDY/tmp.abc123" ]
}

@test "map_failure_leaves_no_page_in_the_temporary_folder" {
  local real
  sample
  real="$(command -v mktemp)"
  rm -f "$LEARN_TOOLS/mktemp"
  # The folder inside the study cannot be created; every other one can.
  printf '#!/bin/sh\ncase "$*" in *.dcb-learn*) exit 1 ;; esac\nexec "%s" "$@"\n' "$real" > "$LEARN_TOOLS/mktemp"
  chmod +x "$LEARN_TOOLS/mktemp"
  mkdir "$BATS_TEST_TMPDIR/system-tmp"
  TMPDIR="$BATS_TEST_TMPDIR/system-tmp" map
  [ "$status" -eq 1 ]
  [ -z "$(ls -A "$BATS_TEST_TMPDIR/system-tmp")" ]
  [ ! -e "$STUDY/map.html" ]
}

@test "map_timeout_value_is_checked" {
  sample
  DCB_LEARN_TIMEOUT=soon map
  [ "$status" -eq 1 ]
  DCB_LEARN_TIMEOUT=0 map
  [ "$status" -eq 1 ]
  DCB_LEARN_TIMEOUT=301 map
  [ "$status" -eq 1 ]
}

@test "map_before_the_first_commit" {
  REPO="$BATS_TEST_TMPDIR/new"
  git init -q "$REPO"
  learn_study
  STUDY="$(cd "$REPO" && pwd -P)/.dcb-learn"
  sample
  map
  [ "$status" -eq 0 ]
  html | grep -q -F '<footer>Example shop · 2026-01-15</footer>'
}

@test "map_ignores_an_inherited_format" {
  sample
  map
  html > "$BATS_TEST_TMPDIR/page.html"
  # Only dcb-architect asks map.awk for another format: here it would print an empty page.
  DCB_MAP_FORMAT=mermaid map
  [ "$status" -eq 0 ]
  need "pages=2"
  html | cmp - "$BATS_TEST_TMPDIR/page.html"
}

@test "map_ends_only_its_own_browser" {
  local pid alive=no
  sample
  sleep 60 3>&- &
  pid=$!
  DCB_LEARN_BROWSER_PID=$pid map
  if kill -0 "$pid" 2> /dev/null; then alive=yes; fi
  kill "$pid" 2> /dev/null || :
  [ "$status" -eq 0 ]
  [ "$alive" = yes ]
}

@test "map_a_full_page_is_accepted" {
  local r c
  {
    printf '%s\n' 'title | T' 'overview | O'
    for r in 1 2 3; do
      for c in 1 2 3; do echo "box | b$c$r | part | $c | $r | Service number $c$r | two lines of text for the note"; done
    done
    printf '%s\n' 'arrow | b11 | b21 | sends the order' 'arrow | b21 | b11 | gives an answer' \
      'arrow | b21 | b31 | sends the order' 'arrow | b11 | b12 | sends the order' 'arrow | b12 | b11 | gives an answer' \
      'arrow | b21 | b22 | sends the order' 'arrow | b31 | b32 | sends the order' 'arrow | b12 | b22 | sends the order' \
      'arrow | b22 | b32 | sends the order' 'arrow | b12 | b13 | sends the order' 'arrow | b22 | b23 | sends the order' \
      'arrow | b32 | b33 | sends the order' 'arrow | b13 | b23 | sends the order' 'arrow | b23 | b33 | sends the order'
    for r in 1 2 3 4 5 6 7 8 9 10; do echo "note | Sentence number $r under the drawing, which says something useful about the system in one line of text."; done
  } > "$STUDY/map.txt"
  map
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}
