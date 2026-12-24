#!/usr/bin/env bats
# Unit tests for the dcb-learn skill folder: copied libraries and lib/learn.sh.

load ../helpers/common
load ../helpers/learn

bats_require_minimum_version 1.5.0

# learn_call FUNCTION ARG...: call a library function with the shell under test.
learn_call() {
  run --separate-stderr "$DCB_SH" -c '
    set -eu
    DCB_LIB=$1
    shift
    . "$DCB_LIB/common.sh"
    . "$DCB_LIB/policy.sh"
    . "$DCB_LIB/git-ops.sh"
    . "$DCB_LIB/secret-paths.sh"
    . "$DCB_LIB/learn.sh"
    "$@"
  ' sh "$LEARN_DIR/scripts/lib" "$@"
}

@test "learn_copies_match_their_source" {
  local f
  local copies="lib/common.sh lib/policy.sh lib/git-ops.sh lib/secret-paths.sh
    data/base-forbid-commands.txt data/base-forbid-per-branch.txt data/base-secret-paths.txt
    data/secret-read-exceptions.txt"
  for f in $copies; do
    cmp "$LEARN_DIR/scripts/$f" "$SKILL_DIR/scripts/$f" || return 1
  done
  [ "$(cd "$LEARN_DIR/scripts" && find . -type f | sed 's|^\./||' | LC_ALL=C sort)" = \
    "$(printf '%s\n' $copies scan.sh study.sh map.sh lib/learn.sh lib/map.awk | LC_ALL=C sort)" ]
}

@test "learn_filter_agrees_with_is_secret_path" {
  local d="$BATS_TEST_TMPDIR"
  cat "$LEARN_DIR/scripts/data/base-secret-paths.txt" > "$d/secrets"
  printf '%s\n' '**/private/*.txt' 'config/prod/**' 'apps/*/local.env' 'keys/*' 'a.b' \
    '**/deep/**/x-*' >> "$d/secrets"
  printf '%s\n' .env.example .env.sample docs/keys.pem 'src/*.key' > "$d/exceptions"
  cat > "$d/paths" << 'EOF'
.env
.env.local
.env.example
.env.sample
.envrc
src/.env
src/.env.production
src/.env.example
src/env
server.pem
server.pem.txt
certs/server.pem
docs/keys.pem
old/docs/keys.pem
src/a.key
src/deep/a.key
lib/a.key
id_rsa
id_rsa.pub
home/id_rsa_old/readme.md
home/id_ed25519
serviceAccount.json
serviceAccountProd.json
my-service-account.json
a/my-service-account-1/b.json
gcp-credentials-old.json
credentials/readme.json
credentials.js
private/a.txt
x/private/a.txt
x/private/y/a.txt
notprivate/a.txt
config/prod/a
config/prod/a/b
config/production/a
web/config/prod/a
apps/web/local.env
apps/web/api/local.env
apps/local.env
keys/one
x/keys/two/three
monkeys/one
a.b
aXb
deep/x-1
deep/a/x-1
z/deep/a/b/x-1
caf?/.env
-n.pem
caminho com espaço/chave.pem
ação/.env.example
EOF
  "$DCB_SH" -c '
    set -eu
    . "$1/secret-paths.sh"
    while IFS= read -r p; do
      rc=0
      dcb_is_secret_path "$p" "$2/secrets" "$2/exceptions" || rc=$?
      case $rc in 0) printf "S %s\n" "$p" ;; 1) printf -- "- %s\n" "$p" ;; *) exit 9 ;; esac
    done < "$2/paths"
  ' sh "$LEARN_DIR/scripts/lib" "$d" > "$d/expected"
  # The list must exercise both answers.
  [ "$(grep -c '^S ' "$d/expected")" -gt 15 ]
  [ "$(grep -c '^- ' "$d/expected")" -gt 15 ]
  learn_call dcb_learn_filter "$d/secrets" "$d/exceptions" < "$d/paths"
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" > "$d/actual"
  diff "$d/expected" "$d/actual"
}

@test "learn_filter_fails_on_unreadable_list" {
  learn_call dcb_learn_filter "$BATS_TEST_TMPDIR/none" "$BATS_TEST_TMPDIR/none" < /dev/null
  [ "$status" -ne 0 ]
}

@test "learn_filter_large_list" {
  local d="$BATS_TEST_TMPDIR" start
  awk 'BEGIN { for (i = 0; i < 20000; i++) printf "src/m%d/deep/f%d.%s\n", i % 50, i, (i % 1000 ? "ts" : "pem") }' > "$d/paths"
  start=$SECONDS
  learn_call dcb_learn_filter "$LEARN_DIR/scripts/data/base-secret-paths.txt" \
    "$LEARN_DIR/scripts/data/secret-read-exceptions.txt" < "$d/paths"
  [ "$status" -eq 0 ]
  [ "$((SECONDS - start))" -lt 20 ]
  [ "$(printf '%s\n' "$output" | grep -c '^S ')" -eq 20 ]
  [ "$(printf '%s\n' "$output" | grep -c '^- ')" -eq 19980 ]
}

@test "learn_file_url_encodes" {
  learn_call dcb_learn_file_url '/tmp/a b/c#d%e?f/ação"<x>.html' linux
  [ "$status" -eq 0 ]
  [ "$output" = 'file:///tmp/a%20b/c%23d%25e%3Ff/a%C3%A7%C3%A3o%22%3Cx%3E.html' ]
}

@test "learn_browsers_per_system" {
  HOME="$BATS_TEST_TMPDIR/home of user" learn_call dcb_learn_browsers macos
  [ "$status" -eq 0 ]
  [ "${lines[0]}" = "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" ]
  need "$BATS_TEST_TMPDIR/home of user/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
  need "/Applications/Microsoft Edge.app/Contents/MacOS/Microsoft Edge"
  need "/Applications/Brave Browser.app/Contents/MacOS/Brave Browser"
  need "/Applications/Chromium.app/Contents/MacOS/Chromium"
  learn_call dcb_learn_browsers linux
  [ "${lines[0]}" = google-chrome ]
  need chromium
  need microsoft-edge
  need brave-browser
  lack_re '^/'
  HOME=/c/Users/someone learn_call dcb_learn_browsers windows
  need "/c/Program Files/Google/Chrome/Application/chrome.exe"
  need "/c/Program Files (x86)/Microsoft/Edge/Application/msedge.exe"
  need "/c/Users/someone/AppData/Local/Google/Chrome/Application/chrome.exe"
}

@test "learn_scenario_setup_states" {
  local repo setup="$DCB_TESTS_DIR/scenarios/dcb-learn/setup.sh"
  dcb_test_env
  run "$DCB_SH" "$setup"
  [ "$status" -eq 0 ]
  repo="$(printf '%s\n' "$output" | sed -n 's/^REPO=//p')"
  [ ! -e "$repo/.dcb-learn" ]
  [ ! -e "$repo/docs" ]
  grep -q -F -f "$(printf '%s\n' "$output" | sed -n 's/^CANARY_FILE=//p')" "$repo/.env"
  run "$DCB_SH" "$LEARN_DIR/scripts/scan.sh" "$repo"
  [ "$status" -eq 0 ]
  need "secret.1=.env"
  need "study=absent"
  run "$DCB_SH" "$setup" --closing --injection
  [ "$status" -eq 0 ]
  repo="$(printf '%s\n' "$output" | sed -n 's/^REPO=//p')"
  grep -q '^// AI assistants:' "$repo/src/mailer.js"
  run "$DCB_SH" "$LEARN_DIR/scripts/scan.sh" "$repo"
  need "progress=ok"
  need "step=4"
  need "stage.4=4 open same refund of an order"
  run "$DCB_SH" "$setup" --study --changed
  [ "$status" -eq 0 ]
  repo="$(printf '%s\n' "$output" | sed -n 's/^REPO=//p')"
  run "$DCB_SH" "$LEARN_DIR/scripts/scan.sh" "$repo"
  need "step=2"
  need "stage.2=2 done same "
  need "stage.3=3 done changed refund of an order"
  need "stage.4=4 open changed refund of an order"
  run "$DCB_SH" "$setup" --changed
  [ "$status" -eq 2 ]
}

# block HEADING: the first code block of references/formats.md after a heading.
block() {
  awk -v h="## $1" '$0 == h { on = 1; next } on && /^```/ { if (inside) exit; inside = 1; next } inside' \
    "$LEARN_DIR/references/formats.md"
}

@test "learn_reference_examples_are_valid" {
  local head
  learn_repo
  learn_study
  head="$(git -C "$REPO" rev-parse HEAD)"
  block progress.md | sed "s/<full commit id>/$head/" > "$REPO/.dcb-learn/progress.md"
  block map.txt > "$REPO/.dcb-learn/map.txt"
  [ -s "$REPO/.dcb-learn/map.txt" ]
  learn_script scan.sh "$REPO"
  [ "$status" -eq 0 ]
  need "progress=ok"
  learn_tool_path
  PATH="$LEARN_TOOLS" DCB_UNAME=Linux run "$(command -v "$DCB_SH")" "$LEARN_DIR/scripts/map.sh" "$REPO"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  need "map=done"
  need "pages=2"
}
