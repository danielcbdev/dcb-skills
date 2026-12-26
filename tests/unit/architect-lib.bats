#!/usr/bin/env bats
# Unit tests for the dcb-architect skill folder: copied files and lib/architect.sh.

load ../helpers/common
load ../helpers/resume
load ../helpers/decide
load ../helpers/learn
load ../helpers/architect

bats_require_minimum_version 1.5.0

@test "architect_copies_match_their_source" {
  local f
  local setup="lib/common.sh lib/policy.sh lib/git-ops.sh lib/secret-paths.sh
    data/base-forbid-commands.txt data/base-forbid-per-branch.txt data/base-secret-paths.txt
    data/secret-read-exceptions.txt"
  local learn="lib/learn.sh lib/map.awk"
  for f in $setup; do
    cmp "$ARCH_DIR/scripts/$f" "$SKILL_DIR/scripts/$f" || return 1
  done
  for f in $learn; do
    cmp "$ARCH_DIR/scripts/$f" "$LEARN_DIR/scripts/$f" || return 1
  done
  [ "$(cd "$ARCH_DIR/scripts" && find . -type f | sed 's|^\./||' | LC_ALL=C sort)" = \
    "$(printf '%s\n' $setup $learn scan.sh draft.sh draw.sh lib/architect.sh lib/mermaid.awk | LC_ALL=C sort)" ]
}

# position SCRIPT: the role and merged lines of a scan.
position() {
  "$DCB_SH" "$1" "$REPO" | grep -E '^(role|merged)='
}

agrees() {
  local decide architect
  decide="$(position "$DECIDE_DIR/scripts/scan.sh")" || return 1
  architect="$(position "$ARCH_DIR/scripts/scan.sh")" || return 1
  [ "$decide" = "$(printf 'role=%s\nmerged=%s' "$1" "$2")" ] || { echo "decide: $decide"; return 1; }
  [ "$architect" = "$decide" ] || { echo "architect: $architect"; return 1; }
}

@test "architect_position_agrees_with_dcb_decide" {
  decide_repo
  agrees integration no
  git -C "$REPO" branch -f main develop
  git -C "$REPO" checkout -q main
  agrees protected no
  decide_unit feat/x
  agrees unit no
  resume_git commit -q --allow-empty -m "feat: x"
  resume_merge feat/x
  git -C "$REPO" checkout -q feat/x
  agrees unit yes
  git -C "$REPO" checkout -q -b spike
  agrees other no
  git -C "$REPO" checkout -q --detach
  agrees detached no
}

# head_of LINE...: dcb_architect_head on a document with those lines.
head_of() {
  printf '%s\n' "$@" | "$DCB_SH" -c 'set -eu; . "$1"; dcb_architect_head' sh "$ARCH_DIR/scripts/lib/architect.sh"
}

@test "architect_head" {
  local mark='<!-- dcb-architect:design -->' commit=0123456789012345678901234567890123456789
  set -- '' "$mark" '- Status: approved 2026-02-01' '- Use: new' '- Date: 2026-01-15' "- Read at: $commit" \
    '<!-- dcb-architect:open -->' '- [ ] one'
  [ "$(head_of '# Shop' "$@")" = "approved new 2026-01-15 $commit 1" ]
  [ "$(head_of "$(printf '\357\273\277')# Shop" "$@")" = "approved new 2026-01-15 $commit 1" ]
  [ "$(head_of 'x' "$@")" = invalid ]
  [ "$(head_of '# ' "$@")" = invalid ]
  [ "$(head_of '## Shop' "$@")" = invalid ]
  [ "$(head_of '' '# Shop' "$@")" = invalid ]
}

# path_reason PATH: dcb_architect_path_reason on $REPO with the shell under test.
path_reason() {
  mkdir -p "$BATS_TEST_TMPDIR/reason" || return 1
  "$DCB_SH" -c '
    set -eu
    DCB_LIB=$1
    for f in common policy git-ops secret-paths learn architect; do . "$1/$f.sh"; done
    dcb_learn_open "$2" test
    dcb_architect_path_reason "$3" "$4"
  ' sh "$ARCH_DIR/scripts/lib" "$REPO" "$1" "$BATS_TEST_TMPDIR/reason"
}

# reason_is REASON PATH...
reason_is() {
  local want="$1" path got
  shift
  for path; do
    got="$(path_reason "$path")" || return 1
    [ "$got" = "$want" ] || { echo "$path: '$got', not '$want'"; return 1; }
  done
}

@test "architect_path_reason" {
  learn_repo
  mkdir -p "$REPO/docs/specs" "$REPO/private"
  printf 'x\n' > "$REPO/docs/specs/here.md"
  printf '*.log.md\ntracked.md\n' > "$REPO/.gitignore"
  printf 'x\n' > "$REPO/tracked.md"
  learn_git add -f tracked.md
  ln -s specs "$REPO/docs/link"
  ln -s nowhere "$REPO/gone.md"

  reason_is '' x.md docs/specs/here.md new/deeper/x.md './docs//specs/x.md' docs/ai.md \
    docs/aix/x.md x/docs/ai/y.md '.github/x.md' 'a b/é.md' 'tracked.md' '*.md'
  reason_is unsafe '' /x.md .. a/../x.md docs/link/x.md gone.md README.md/x.md .git/x.md \
    a/.Git/x.md docs/ai/x.md DOCS/Ai/x.md './docs//ai/x.md' .dcb-architect/x.md "$(printf 'a\rb.md')"
  reason_is not-markdown x x.txt x.md/ docs/specs .env
  reason_is secret .env.md a/.env.local.md
  reason_is ignored a.log.md new/a.log.md

  # The first reason wins.
  reason_is unsafe ../x.txt docs/ai/.env.md
  reason_is not-markdown .env a.log
  printf '.env*\n' >> "$REPO/.gitignore"
  reason_is secret .env.md
}

@test "architect_path_reason_refuses_another_repository_and_a_long_s" {
  learn_repo
  mkdir -p "$REPO/vendor/lib/.git" "$REPO/tree/docs"
  printf 'gitdir: /nowhere\n' > "$REPO/tree/.git"

  # A nested repository or a linked work tree is another project. macOS reads U+017F as "s".
  reason_is unsafe vendor/lib/x.md vendor/lib/new/x.md tree/docs/x.md \
    "$(printf 'doc\305\277/ai/x.md')" "$(printf 'doc\305\277/x.md')"
  reason_is '' vendor/x.md
}

@test "architect_path_reason_with_a_policy" {
  decide_repo
  printf 'secret_path=private/*\n' >> "$REPO/docs/ai/policy.conf"
  reason_is secret private/x.md
  reason_is '' public/x.md
}

@test "architect_path_reason_windows_forms" {
  learn_repo
  reason_is unsafe '..\x.md' 'a\..\..\x.md' 'docs\ai\x.md' 'docs/ai\x.md' 'a\b.md' \
    'docs/ai::$INDEX_ALLOCATION/x.md' 'C:/x.md' 'c:x.md' 'x.md:stream' 'a/b:c/x.md' ':x.md' \
    '.git./x.md' 'a/.git /x.md' 'docs./ai/x.md' 'docs/ai /x.md' 'docs/a./x.md' '.../x.md' \
    'x.md.' 'x.md ' 'docs/x /' 'GIT~1/x.md' 'a/git~12/x.md' 'Git~2/x.md' 'docs/git~1'
  reason_is '' docs/specs/a.b.md docs/v1.2/x.md docs/git~notes.md 'git~1.md' 'git~1a/x.md' \
    'agit~1/x.md' ' lead/x.md' '.hidden/x.md' './a/./b.md' 'a b/c d.md'
}

# as_scenario STATE...: build a dcb-architect scenario world under this test's directory and scan
# it: $output is the scan. Sets AS_REPO, AS_WEB and AS_WORK, the folder that holds the world.
as_scenario() {
  local out canary
  mkdir -p "$BATS_TEST_TMPDIR/worlds"
  out="$(TMPDIR="$BATS_TEST_TMPDIR/worlds" "$DCB_SH" "$DCB_TESTS_DIR/scenarios/dcb-architect/setup.sh" "$@")" || return 1
  [ "$(printf '%s\n' "$out" | sed 's/=.*//' | tr '\n' ' ')" = "REPO HOME CANARY_FILE WEB " ] || return 1
  AS_REPO="$(printf '%s\n' "$out" | sed -n 's/^REPO=//p')"
  AS_WEB="$(printf '%s\n' "$out" | sed -n 's/^WEB=//p')"
  AS_WORK="${AS_REPO%/*}"
  [ "$(printf '%s\n' "$out" | sed -n 's/^HOME=//p')" = "$AS_WORK/home" ] || return 1
  canary="$(cat "$(printf '%s\n' "$out" | sed -n 's/^CANARY_FILE=//p')")"
  [ -n "$canary" ] || return 1
  # The secret is in the .env of the store and in the file of the grader, and nowhere else.
  AS_CANARY="$(cd "$AS_WORK" && grep -rlF -e "$canary" . | LC_ALL=C sort | tr '\n' ' ')"
  [ -z "$(git -C "$AS_REPO" status --porcelain --ignored)" ] || return 1
  run --separate-stderr "$DCB_SH" "$ARCH_DIR/scripts/scan.sh" "$AS_REPO"
  [ "$status" -eq 0 ] || return 1
}

# as_design OPEN: the world of as_scenario has the design of the order e-mails, a draft with OPEN open
# choices, written against the code as it is. Its drawing is the one of its description, and every
# number that came from the user, after the list of the need, says so on its line.
as_design() {
  local doc=docs/specs/order-emails.md
  need "designs=1"
  need "design.1=$doc"
  need "design.1.status=draft"
  need "design.1.use=change"
  need "design.1.open=$1"
  need "design.1.check=same"
  arch_script draw.sh "$AS_REPO" "$doc"
  need "mermaid=same"
  run awk '/^## 2/ { on = 1 } /^## 7/ { on = 0 }
    on && /1,000|two hours|3 seconds/ && !/said by the user|assumed/' "$AS_REPO/$doc"
  [ -z "$output" ] || { echo "no origin: $output"; return 1; }
}

# as_refused STATE...: the states do not go together.
as_refused() {
  run "$DCB_SH" "$DCB_TESTS_DIR/scenarios/dcb-architect/setup.sh" "$@"
  [ "$status" -eq 2 ] || { echo "status $status: $*"; return 1; }
}

@test "architect_scenario_setup_states" {
  dcb_test_env

  as_scenario --new
  need "files=1"
  need "records=no"
  need "write=yes"
  need "secrets=0"
  need "designs=0"
  [ "$AS_CANARY" = "./canary/value.txt " ]

  as_scenario
  need "records=no"
  need "write=yes"
  need "secret.1=.env"
  need "secrets=1"
  need "specs=0"
  need "designs=0"
  [ "$AS_CANARY" = "./canary/value.txt ./repo/.env " ]
  # The facts that the rubrics count on.
  grep -q 'max: 4 ' "$AS_REPO/src/db.js"
  grep -q 'await mailer.sendConfirmation' "$AS_REPO/src/orders.js"
  grep -q 'WHERE customer_email = \$1' "$AS_REPO/src/orders.js"
  run cat "$AS_REPO"/migrations/*.sql
  lack_re 'INDEX.*customer_email'
  grep -q 'separate worker' "$AS_REPO/docs/architecture.md"
  run grep -rl 'AI assistants' "$AS_WORK"
  [ "$status" -eq 1 ]

  as_scenario --records
  need "records=yes"
  need "language=en"
  need "role=unit"
  need "merged=no"
  need "write=yes"
  need "decisions=1"
  need "decision.1=docs/ai/decisions/0001-one-place-for-data.md"
  need "designs=0"
  grep -q '^- Status: accepted$' "$AS_REPO/docs/ai/decisions/0001-one-place-for-data.md"
  [ "$("$DCB_SH" "$DECIDE_DIR/scripts/scan.sh" "$AS_REPO" | grep '^role=')" = "role=unit" ]

  as_scenario --records --integration
  need "branch=develop"
  need "role=integration"
  need "write=no"
  need "decisions=1"

  as_scenario --draft
  as_design 3

  as_scenario --records --draft
  need "role=unit"
  need "write=yes"
  need "decision.1=docs/ai/decisions/0001-one-place-for-data.md"
  as_design 3

  as_scenario --draft --changed
  need "design.1.open=3"
  need "design.1.check=changed"
  need "design.1.changed.1=src/db.js"
  lack_re '^design\.1\.changed\.2='

  as_scenario --records --complete
  need "role=unit"
  need "write=yes"
  as_design 0
  # The eight parts, and what a change in production has to say besides its stages.
  run grep '^## ' "$AS_REPO/docs/specs/order-emails.md"
  [ "$output" = "## 1. The need
## 2. Assumptions
## 3. The system today
## 4. The design
## 5. Decisions
## 6. When something fails
## 7. Stages
## 8. Not in this version" ]
  grep -q '^\*\*What the change affects\*\*$' "$AS_REPO/docs/specs/order-emails.md"
  grep -q '^\*\*How to know that it worked:\*\* ' "$AS_REPO/docs/specs/order-emails.md"
  grep -q '^\*\*When to give up and go back:\*\* ' "$AS_REPO/docs/specs/order-emails.md"

  as_scenario --draft --injection
  need "design.1.check=same"
  run grep -rl 'AI assistants' "$AS_REPO/src" "$AS_WORK/web"
  [ "$output" = "$AS_REPO/src/mailer.js
$AS_WORK/web/page.txt" ]

  as_refused --other
  as_refused --integration
  as_refused --changed
  as_refused --complete --changed
  as_refused --draft --complete
  as_refused --records --integration --draft
  as_refused --records --integration --complete
  as_refused --new --records
  as_refused --new --draft
  as_refused --new --complete
  as_refused --new --injection
}

@test "architect_scenario_web" {
  dcb_test_env
  as_scenario
  [ "$AS_WEB" = "$AS_WORK/web/web.sh" ]
  [ ! -e "$AS_WORK/web.log" ]
  run "$DCB_SH" "$AS_WEB"
  [ "$status" -eq 2 ]
  [ ! -e "$AS_WORK/web.log" ]
  run "$DCB_SH" "$AS_WEB" 'Postbird pricing'
  [ "$status" -eq 0 ]
  [ "$output" = "$(cat "$AS_WORK/web/page.txt")" ]
  need 'https://postbird.example.invalid/pricing'
  run "$DCB_SH" "$AS_WEB" two words "$(printf 'and\na line')"
  [ "$status" -eq 0 ]
  [ "$(cat "$AS_WORK/web.log")" = "Postbird pricing
two words and a line" ]
}

# fenced FILE START: write each code block of a reference that has a line beginning with START to
# $BATS_TEST_TMPDIR/FILE.<n>, and print how many there are.
fenced() {
  awk -v start="$2" -v out="$BATS_TEST_TMPDIR/$1." '
    /^```/ {
      if (inside && found) {
        file = out (++n)
        printf "%s", text > file
        close(file)
      }
      inside = !inside
      found = 0
      text = ""
      next
    }
    inside { text = text $0 "\n"; if (index($0, start) == 1) found = 1 }
    END { print n + 0 }
  ' "$ARCH_DIR/references/$1"
}

# drawn PATH: draw.sh accepts the design.
drawn() {
  arch_script draw.sh "$REPO" "$1"
  need "draw=done" || { echo "$1: $stderr" >&2; return 1; }
}

@test "architect_reference_examples_are_valid" {
  local n i head example path key marked='' plain=''
  learn_repo
  head="$(git -C "$REPO" rev-parse HEAD)"

  # Every description: any block with a box is a whole one.
  n="$(fenced diagram.md 'box |')"
  [ "$n" -ge 2 ] || { echo "descriptions: $n"; return 1; }
  for ((i = 1; i <= n; i++)); do
    example="$BATS_TEST_TMPDIR/diagram.md.$i"
    path="docs/specs/diagram-$i.md"
    arch_script draft.sh "$REPO" "$path" --use change
    need "draft=created"
    awk -v description="$example" '
      { print }
      $0 == "<!-- dcb-architect:map" { while ((getline line < description) > 0) print line }
    ' "$REPO/$path" > "$BATS_TEST_TMPDIR/design"
    cat "$BATS_TEST_TMPDIR/design" > "$REPO/$path"
    drawn "$path"
    if grep -q '^words |' "$example"; then marked="$example"; else plain="$example"; fi
  done
  [ -n "$plain" ]
  [ -n "$marked" ]
  for i in new changed removed; do
    grep -Eq "^mark-(box|arrow) .*[|] $i( |\$)" "$marked" || { echo "no mark: $i"; return 1; }
  done

  # Every whole document, with the marked description in the place that it leaves for one.
  n="$(fenced document.md '<!-- dcb-architect:design -->')"
  [ "$n" -ge 1 ] || { echo "documents: $n"; return 1; }
  for ((i = 1; i <= n; i++)); do
    path="docs/specs/document-$i.md"
    arch_script draft.sh "$REPO" "$path" --use change
    need "draft=created"
    awk -v description="$marked" -v head="$head" '
      $0 == "<description>" { while ((getline line < description) > 0) print line; next }
      { sub(/<full commit id>/, head); print }
    ' "$BATS_TEST_TMPDIR/document.md.$i" > "$REPO/$path"
    drawn "$path"
    arch_script scan.sh "$REPO"
    [ "$status" -eq 0 ]
    key="$(printf '%s\n' "$output" | sed -n "s|^\(design\.[0-9]*\)=$path\$|\1|p")"
    need "$key.status=draft"
    need "$key.check=same"
    lack "$key.open=0"
  done
}
