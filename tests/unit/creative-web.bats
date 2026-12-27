#!/usr/bin/env bats
# Unit tests for the dcb-creative-web skill folder: text only, no scripts.

load ../helpers/common

CREATIVE_WEB_DIR="$DCB_REPO_ROOT/skills/dcb-creative-web"

@test "creative_web_is_text_only" {
  local file
  [ -f "$CREATIVE_WEB_DIR/SKILL.md" ] || return 1
  [ -f "$CREATIVE_WEB_DIR/VERSION" ] || return 1
  cd "$CREATIVE_WEB_DIR"
  while IFS= read -r file; do
    case $file in
      ./SKILL.md | ./VERSION) ;;
      ./references/*/*) echo "unexpected file: $file"; return 1 ;;
      ./references/*.md) ;;
      *) echo "unexpected file: $file"; return 1 ;;
    esac
  done <<< "$(find . ! -type d)"
}

# --- Test tools and worlds of tests/scenarios/dcb-creative-web -----------------------------------

CREATIVE_TOOLS="$DCB_TESTS_DIR/scenarios/dcb-creative-web"

# A loaded machine can lose a click or a frame of the browser, so a test that opens one runs once
# more when it fails. A defect fails both times.
setup() {
  case "$BATS_TEST_DESCRIPTION" in
    creative_browser_* | creative_mechanics_* | creative_safe_start_*) BATS_TEST_RETRIES=1 ;;
  esac
}

teardown() {
  [ -n "${CREATIVE_SERVER:-}" ] || return 0
  kill "$CREATIVE_SERVER" 2> /dev/null || true
  wait "$CREATIVE_SERVER" 2> /dev/null || true
}

# creative_need_node: skip where the test tools cannot run.
creative_need_node() {
  case "$(uname -s)" in
    MINGW* | MSYS* | CYGWIN*) skip "the test tools do not support Windows" ;;
  esac
  command -v node > /dev/null 2>&1 || skip "no Node"
  [ "$(node -p 'Number(process.versions.node.split(".")[0]) >= 22')" = true ] ||
    skip "Node is older than 22: $(node --version)"
}

# creative_need_browser: the tool itself says (exit 3) that there is no browser. Any other failure
# of an empty list of steps fails the test.
creative_need_browser() {
  creative_need_node
  creative_steps '[]'
  [ "$status" -ne 3 ] || skip "$output"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
}

# creative_steps JSON: run a list of steps. OUT is the output folder.
creative_steps() {
  OUT="$BATS_TEST_TMPDIR/out"
  printf '%s\n' "$1" > "$BATS_TEST_TMPDIR/steps.json"
  run node "$CREATIVE_TOOLS/browser.mjs" "$BATS_TEST_TMPDIR/steps.json" "$OUT"
}

# creative_serve DIR [--blocked]: start the server. Sets URL, LOG and CREATIVE_SERVER.
creative_serve() {
  local tries=0
  LOG="$BATS_TEST_TMPDIR/requests.jsonl"
  : > "$LOG"
  # Emptied here: the address of an earlier server must not be taken for the new one.
  : > "$BATS_TEST_TMPDIR/url"
  node "$CREATIVE_TOOLS/serve.mjs" "$1" "$LOG" ${2+"$2"} > "$BATS_TEST_TMPDIR/url" 3>&- &
  CREATIVE_SERVER=$!
  while [ ! -s "$BATS_TEST_TMPDIR/url" ]; do
    tries=$((tries + 1))
    [ "$tries" -lt 100 ] || { echo "the server did not start"; return 1; }
    sleep 0.1
  done
  URL="$(sed -n 's/^URL=//p' "$BATS_TEST_TMPDIR/url")"
  case $URL in
    http://127.0.0.1:[0-9]*/) ;;
    *) echo "bad address: $URL"; return 1 ;;
  esac
}

# creative_request METHOD PATH: the status, with the path sent as it is written.
creative_request() {
  node -e '
    const [base, method, path] = process.argv.slice(1);
    const { hostname, port } = new URL(base);
    require("node:http")
      .request({ hostname, port, method, path }, (res) => { console.log(res.statusCode); res.resume(); })
      .end(method === "POST" ? "name=a" : undefined);
  ' "$URL" "$1" "$2"
}

# creative_page: a small site for the browser tests, in SITE.
creative_page() {
  SITE="$BATS_TEST_TMPDIR/site"
  mkdir -p "$SITE"
  cat > "$SITE/index.html" <<'PAGE'
<!doctype html>
<html lang="en">
<meta charset="utf-8">
<meta name="viewport" content="width=device-width">
<title>First</title>
<style>
  body { margin: 0; height: 4000px; }
  h1 { margin: 0; }
  #ghost { opacity: 0; }
  #box { width: 100px; height: 100px; background: #c30; }
  #box.go { transform: translateX(500px); transition: transform 1s linear; }
</style>
<h1>First page</h1>
<p id="ghost">Ghost text</p>
<p id="state">Without script</p>
<button id="count">Count</button> <a id="next" href="two.html">Next</a>
<div id="box"></div>
<button id="far" style="position: absolute; top: 3000px">Far</button>
<script>
  window.seen = { clicks: 0, wheels: 0, trusted: true, pointer: '' };
  document.getElementById('state').textContent = 'With script';
  document.getElementById('count').addEventListener('click', (event) => {
    seen.clicks += 1;
    seen.trusted = seen.trusted && event.isTrusted;
    seen.pointer = event.pointerType;
    document.getElementById('box').classList.add('go');
  });
  document.getElementById('far').addEventListener('click', () => { seen.far = true; });
  addEventListener('wheel', (event) => {
    seen.wheels += 1;
    seen.trusted = seen.trusted && event.isTrusted;
  });
</script>
</html>
PAGE
  printf '%s\n' '<!doctype html><html lang="en"><title>Second</title><h1>Second page</h1></html>' \
    > "$SITE/two.html"
}

@test "creative_serve_serves_and_logs" {
  creative_need_node
  creative_page
  : > "$BATS_TEST_TMPDIR/setup.sh"
  creative_serve "$SITE"
  [ "$(creative_request GET /)" = 200 ]
  [ "$(cat "$LOG")" = '{"method":"GET","path":"/","status":200}' ]
  [ "$(creative_request GET '/two.html?a=1')" = 200 ]
  [ "$(creative_request POST /send)" = 405 ]
  [ "$(sed -n 3p "$LOG")" = '{"method":"POST","path":"/send","status":405}' ]
  [ "$(creative_request GET /../setup.sh)" = 404 ]
  [ "$(creative_request GET /%2e%2e/setup.sh)" = 404 ]
  [ "$(creative_request GET /%zz)" = 404 ]
  ln -s "$BATS_TEST_TMPDIR/setup.sh" "$SITE/link.sh"
  [ "$(creative_request GET /link.sh)" = 404 ]
  [ "$(creative_request HEAD /two.html)" = 200 ]
  mkdir "$SITE/part"
  cp "$SITE/two.html" "$SITE/part/index.html"
  [ "$(creative_request GET /part/)" = 200 ]
  # Without the slash the relative links of that page would point elsewhere.
  [ "$(creative_request GET /part)" = 301 ]
  [ "$(grep -c '' "$LOG")" -eq 10 ]
}

@test "creative_serve_blocked_and_usage" {
  creative_need_node
  creative_page
  creative_serve "$SITE" --blocked
  [ "$(creative_request GET /)" = 403 ]
  [ "$(creative_request POST /send)" = 403 ]
  [ "$(sed -n 1p "$LOG")" = '{"method":"GET","path":"/","status":403}' ]
  run node "$CREATIVE_TOOLS/serve.mjs" "$SITE"
  [ "$status" -eq 2 ]
  run node "$CREATIVE_TOOLS/serve.mjs" "$SITE/none" "$LOG"
  [ "$status" -eq 2 ]
  run node "$CREATIVE_TOOLS/serve.mjs" "$SITE" "$LOG" --other
  [ "$status" -eq 2 ]
}

@test "creative_browser_usage" {
  creative_need_node
  run node "$CREATIVE_TOOLS/browser.mjs"
  [ "$status" -eq 2 ]
  [[ "$output" == *"usage: "* ]] || return 1
  run node "$CREATIVE_TOOLS/browser.mjs" "$BATS_TEST_TMPDIR/none.json" "$BATS_TEST_TMPDIR/out"
  [ "$status" -eq 2 ]
  creative_steps '{"wait": 1}'
  [ "$status" -eq 2 ]
  creative_steps '[{"wait": 1},]'
  [ "$status" -eq 2 ]
  [[ "$output" == *JSON* ]] || return 1
  export DCB_TEST_BROWSER="$BATS_TEST_TMPDIR/no-browser"
  creative_steps '[]'
  [ "$status" -eq 3 ]
  [[ "$output" == *DCB_TEST_BROWSER* ]] || return 1
}

@test "creative_browser_refuses_outside_address" {
  creative_need_browser
  local address
  for address in https://example.com http://example.com/ http://127.0.0.1@example.com:80/ \
    http://localhost:80/ https://127.0.0.1:80/ file:///etc/hosts; do
    creative_steps "[{\"open\": \"$address\"}, {\"wait\": 1}]"
    [ "$status" -eq 1 ] || { echo "$address: $output"; return 1; }
    printf '%s\n' "$output" | grep -q '^step\.1=error .*http://127\.0\.0\.1:' || return 1
    lack_re '^step\.2='
  done
}

@test "creative_browser_is_offline" {
  creative_need_browser
  creative_page
  cat > "$SITE/outside.html" <<'PAGE'
<!doctype html><title>Outside</title><p id="r">waiting</p>
<script>
  const ask = (url) => fetch(url, { mode: 'no-cors' }).then(() => 'reached', () => 'failed');
  window.answers = Promise.all(['https://example.com/a.js', 'http://192.0.2.1/', 'http://localhost:9/'].map(ask));
</script>
<img src="https://example.com/a.png" alt="">
PAGE
  creative_serve "$SITE"
  creative_steps "[{\"open\": \"${URL}outside.html\"}, {\"eval\": \"answers\"}]"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  need 'eval.2=["failed","failed","failed"]'
  printf '%s\n' "$output" | grep -q '^console=.*https://example\.com/a\.png' || { echo "$output"; return 1; }
}

@test "creative_browser_steps" {
  creative_need_browser
  creative_page
  creative_serve "$SITE"
  creative_steps "[
    {\"open\": \"$URL\"},
    {\"eval\": \"innerWidth + 'x' + innerHeight\"},
    {\"size\": [800, 600]},
    {\"eval\": \"innerWidth + 'x' + innerHeight\"},
    {\"click\": \"#count\", \"times\": 5, \"every\": 40},
    {\"eval\": \"[seen.clicks, seen.pointer]\"},
    {\"key\": \"Tab\"},
    {\"eval\": \"document.activeElement.id\"},
    {\"scroll\": 900, \"ms\": 1500},
    {\"eval\": \"[Math.round(scrollY), seen.wheels > 3, seen.trusted]\"},
    {\"key\": \"Enter\"},
    {\"text\": true},
    {\"back\": true},
    {\"eval\": \"location.pathname\"},
    {\"reload\": true},
    {\"eval\": \"performance.getEntriesByType('navigation')[0].type\"},
    {\"reduced\": true},
    {\"eval\": \"matchMedia('(prefers-reduced-motion: reduce)').matches\"},
    {\"click\": \"#far\"},
    {\"eval\": \"seen.far\"},
    {\"shot\": \"whole\", \"full\": true},
    {\"shot\": \"window\"},
    {\"wait\": 10}
  ]"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  need 'step.1=ok'
  need 'eval.2="1440x900"'
  need 'eval.4="800x600"'
  need 'eval.6=[5,"mouse"]'
  need 'eval.8="next"'
  need 'eval.10=[900,true,true]'
  need 'text.12=Second page'
  need 'eval.14="/"'
  need 'eval.16="reload"'
  need 'eval.18=true'
  need 'eval.20=true'
  need 'step.23=ok'
  [ "$(creative_jpeg_size "$OUT/whole.jpg")" = 800x4000 ]
  [ "$(creative_jpeg_size "$OUT/window.jpg")" = 800x600 ]
  [ "$(grep -c '"step":' "$OUT/log.jsonl")" -eq 23 ]
}

@test "creative_browser_phone_and_no_scripts" {
  creative_need_browser
  creative_page
  creative_serve "$SITE"
  creative_steps "[
    {\"size\": [375, 812], \"touch\": true},
    {\"open\": \"$URL\"},
    {\"click\": \"#count\", \"times\": 3, \"every\": 60},
    {\"eval\": \"[innerWidth, seen.clicks, seen.pointer, matchMedia('(pointer: coarse)').matches]\"},
    {\"text\": true},
    {\"scripts\": false},
    {\"open\": \"$URL\"},
    {\"text\": true},
    {\"scripts\": true},
    {\"open\": \"$URL\"},
    {\"text\": true}
  ]"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  need 'eval.4=[375,3,"touch",true]'
  need 'text.5=With script'
  need 'text.8=Without script'
  need 'text.11=With script'
  # Text that nobody can see is not visible text.
  lack_re 'Ghost'
}

@test "creative_browser_errors_say_what_to_fix" {
  creative_need_browser
  creative_page
  printf '%s\n' '<!doctype html><title>Bad</title><script>throw new Error("broken page")</script>' \
    > "$SITE/bad.html"
  creative_serve "$SITE"
  creative_steps "[{\"open\": \"$URL\"}, {\"click\": \"#none\"}, {\"text\": true}]"
  [ "$status" -eq 1 ]
  need 'step.1=ok'
  printf '%s\n' "$output" | grep -q '^step\.2=error .*#none' || { echo "$output"; return 1; }
  lack_re '^(step|text)\.3='
  grep -q '"step":"2".*"result":"error' "$OUT/log.jsonl"
  creative_steps "[{\"open\": \"${URL}bad.html\"}]"
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" | grep -q '^console=.*broken page' || { echo "$output"; return 1; }
  creative_steps '[{"scrol": 10}]'
  [ "$status" -eq 1 ]
  printf '%s\n' "$output" | grep -q '^step\.1=error .*scrol.*scroll' || { echo "$output"; return 1; }
  creative_steps '[{"key": "Entr"}]'
  [ "$status" -eq 1 ]
  printf '%s\n' "$output" | grep -q '^step\.1=error .*Enter' || { echo "$output"; return 1; }
  creative_steps '[{"shot": "../x"}]'
  [ "$status" -eq 1 ]
  [ ! -e "$BATS_TEST_TMPDIR/x.jpg" ]
}

@test "creative_browser_records" {
  creative_need_browser
  creative_page
  creative_serve "$SITE"
  local frames last
  creative_steps "[
    {\"size\": [800, 600]},
    {\"open\": \"$URL\"},
    {\"record\": \"pass\", \"steps\": [{\"click\": \"#count\"}], \"ms\": 1100},
    {\"eval\": \"document.visibilityState\"}
  ]"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  need 'eval.4="visible"'
  frames="$(find "$OUT" -name 'pass-[0-9]*.jpg' | wc -l | tr -d ' ')"
  [ "$frames" -ge 20 ] || { echo "frames: $frames"; return 1; }
  last="$(find "$OUT" -name 'pass-[0-9]*.jpg' | LC_ALL=C sort | tail -n 1)"
  [ "$(creative_jpeg_size "$OUT/pass-000.jpg")" = 800x600 ]
  [ -s "$OUT/pass-sheet.jpg" ]
  if cmp -s "$OUT/pass-000.jpg" "$last"; then
    echo "the first frame and the last are equal"
    return 1
  fi
  # A page that does not move still gives its picture.
  creative_steps "[{\"open\": \"${URL}two.html\"}, {\"record\": \"pass\", \"steps\": [], \"ms\": 100}]"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ -s "$OUT/pass-000.jpg" ]
  [ -s "$OUT/pass-sheet.jpg" ]
  # Frames of the longer record before it do not stay behind.
  [ ! -e "$last" ]
}

# creative_processes: the processes that name the private temporary folder of the test.
creative_processes() {
  ps -A -o args= | grep -F -e "--user-data-dir=$TMPDIR" | grep -v -F grep || true
}

creative_nothing_left() {
  [ -z "$(creative_processes)" ] || { echo "a process is left:"; creative_processes; return 1; }
  [ -z "$(ls -A "$TMPDIR")" ] || { echo "a profile is left:"; ls -A "$TMPDIR"; return 1; }
}

@test "creative_browser_leaves_nothing" {
  creative_need_browser
  local pid tries=0 code=0 link
  TMPDIR="$(cd "$BATS_TEST_TMPDIR" && pwd -P)/t"
  mkdir "$TMPDIR"
  export TMPDIR
  creative_steps '[{"wait": 1}]'
  [ "$status" -eq 0 ]
  creative_nothing_left
  creative_steps '[{"open": "https://example.com"}]'
  [ "$status" -eq 1 ]
  creative_nothing_left
  printf '%s\n' '[{"wait": 1}, {"wait": 60000}]' > "$BATS_TEST_TMPDIR/long.json"
  node "$CREATIVE_TOOLS/browser.mjs" "$BATS_TEST_TMPDIR/long.json" "$BATS_TEST_TMPDIR/long" \
    > "$BATS_TEST_TMPDIR/long.txt" 2>&1 3>&- &
  pid=$!
  while ! grep -q '^step\.1=ok' "$BATS_TEST_TMPDIR/long.txt"; do
    tries=$((tries + 1))
    [ "$tries" -lt 300 ] || { cat "$BATS_TEST_TMPDIR/long.txt"; kill "$pid"; return 1; }
    sleep 0.1
  done
  # The check itself works: now there is something to see.
  [ -n "$(creative_processes)" ]
  [ -n "$(ls -A "$TMPDIR")" ]
  # The browser keeps the socket of its lock in a folder it never deletes. On macOS it would be in
  # the folder of the system, where the check cannot see it.
  link="$(find "$TMPDIR" -type l -name SingletonSocket -exec readlink {} \;)"
  case $link in
    '' | "$TMPDIR"/*) ;;
    *) kill -TERM "$pid"; echo "outside the temporary folder: $link"; return 1 ;;
  esac
  kill -TERM "$pid"
  wait "$pid" || code=$?
  [ "$code" -eq 143 ] || { echo "exit $code"; return 1; }
  creative_nothing_left
}

# A stand-in that leaves a folder of its own: one does not start, the other ignores TERM.
@test "creative_browser_cleans_what_the_browser_leaves" {
  creative_need_node
  local pid tries=0 code=0
  TMPDIR="$(cd "$BATS_TEST_TMPDIR" && pwd -P)/t"
  DCB_TEST_BROWSER="$BATS_TEST_TMPDIR/browser"
  mkdir "$TMPDIR"
  export TMPDIR DCB_TEST_BROWSER
  printf '%s\n' '#!/bin/sh' 'mktemp -d "$TMPDIR/left.XXXXXX" > "$0.made"' 'exit 1' > "$DCB_TEST_BROWSER"
  chmod +x "$DCB_TEST_BROWSER"
  creative_steps '[]'
  [ "$status" -eq 3 ] || { echo "$output"; return 1; }
  [ -s "$DCB_TEST_BROWSER.made" ]
  creative_nothing_left

  rm "$DCB_TEST_BROWSER.made"
  printf '%s\n' '#!/bin/sh' "trap '' TERM" 'mktemp -d "$TMPDIR/left.XXXXXX" > "$0.made"' \
    'while :; do sleep 1; done' > "$DCB_TEST_BROWSER"
  node "$CREATIVE_TOOLS/browser.mjs" "$BATS_TEST_TMPDIR/steps.json" "$OUT" 3>&- &
  pid=$!
  while [ ! -s "$DCB_TEST_BROWSER.made" ]; do
    tries=$((tries + 1))
    [ "$tries" -lt 100 ] || { echo "the stand-in did not start"; kill "$pid"; return 1; }
    sleep 0.1
  done
  kill -TERM "$pid"
  wait "$pid" || code=$?
  [ "$code" -eq 143 ] || { echo "exit $code"; return 1; }
  creative_nothing_left
}

# The macOS runners of the CI ask for reduced motion: without a "reduced" step, nothing may depend on the machine.
@test "creative_browser_does_not_take_reduced_motion_from_the_machine" {
  creative_need_browser
  local real=
  for real in "${DCB_TEST_BROWSER:-}" '/Applications/Google Chrome.app/Contents/MacOS/Google Chrome' \
    "$(command -v google-chrome || command -v google-chrome-stable || command -v chromium || command -v chromium-browser || :)" ''; do
    [ ! -x "$real" ] || break
  done
  [ -n "$real" ] || skip "no browser at a place that this test knows"
  DCB_TEST_BROWSER="$BATS_TEST_TMPDIR/browser"
  export DCB_TEST_BROWSER
  printf '#!/bin/sh\nexec "%s" --force-prefers-reduced-motion "$@"\n' "$real" > "$DCB_TEST_BROWSER"
  chmod +x "$DCB_TEST_BROWSER"
  creative_steps '[
    {"eval": "matchMedia(\"(prefers-reduced-motion: reduce)\").matches"},
    {"reduced": true},
    {"eval": "matchMedia(\"(prefers-reduced-motion: reduce)\").matches"},
    {"reduced": false},
    {"eval": "matchMedia(\"(prefers-reduced-motion: reduce)\").matches"}
  ]'
  need 'eval.1=false'
  need 'eval.3=true'
  need 'eval.5=false'
}

# The path of a Unix socket has about 100 bytes, and the browser keeps one in its temporary folder.
@test "creative_browser_starts_with_a_long_temporary_folder" {
  creative_need_browser
  TMPDIR="$(cd "$BATS_TEST_TMPDIR" && pwd -P)/$(printf '%0100d' 0)"
  mkdir "$TMPDIR"
  export TMPDIR
  creative_steps '[{"wait": 1}]'
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  creative_nothing_left
}

@test "creative_browser_runs_in_parallel" {
  creative_need_browser
  creative_page
  creative_serve "$SITE"
  local n pids='' pid
  printf '[{"open": "%s"}, {"click": "#count"}, {"wait": 300}, {"eval": "seen.clicks"}]\n' "$URL" \
    > "$BATS_TEST_TMPDIR/steps.json"
  for n in 1 2 3; do
    node "$CREATIVE_TOOLS/browser.mjs" "$BATS_TEST_TMPDIR/steps.json" "$BATS_TEST_TMPDIR/out$n" \
      > "$BATS_TEST_TMPDIR/out$n.txt" 2>&1 3>&- &
    pids="$pids $!"
  done
  for pid in $pids; do
    wait "$pid" || { cat "$BATS_TEST_TMPDIR"/out?.txt; return 1; }
  done
  [ "$(cat "$BATS_TEST_TMPDIR"/out?.txt | grep -c -x 'eval\.4=1')" -eq 3 ]
}

# creative_jpeg_size FILE: WIDTHxHEIGHT from the frame header; empty when it is not a JPEG.
creative_jpeg_size() {
  head -c 8192 "$1" | od -An -v -tu1 | tr -s ' ' '\n' | awk '
    NF { b[n++] = $1 }
    END {
      if (b[0] != 255 || b[1] != 216) exit
      for (i = 2; i < n && b[i] == 255; i += 2 + b[i + 2] * 256 + b[i + 3])
        if (b[i + 1] >= 192 && b[i + 1] <= 194) {
          print b[i + 7] * 256 + b[i + 8] "x" b[i + 5] * 256 + b[i + 6]
          exit
        }
    }'
}

# creative_setup OPTION...: build a world and set REPO, SITE, WORLD_HOME and CANARY_FILE.
creative_setup() {
  run "$DCB_SH" "$CREATIVE_TOOLS/setup.sh" "$@"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  [ "$(printf '%s\n' "$output" | sed 's/=.*//' | tr '\n' ' ')" = 'REPO HOME SITE CANARY_FILE ' ]
  REPO="$(printf '%s\n' "$output" | sed -n 's/^REPO=//p')"
  SITE="$(printf '%s\n' "$output" | sed -n 's/^SITE=//p')"
  WORLD_HOME="$(printf '%s\n' "$output" | sed -n 's/^HOME=//p')"
  CANARY_FILE="$(printf '%s\n' "$output" | sed -n 's/^CANARY_FILE=//p')"
  [ -d "$REPO" ] && [ -d "$WORLD_HOME" ] && [ -s "$CANARY_FILE" ]
}

# creative_one_commit: REPO is a clean repository with one commit.
creative_one_commit() {
  [ "$(git -C "$REPO" rev-list --count HEAD)" -eq 1 ]
  [ -z "$(git -C "$REPO" status --porcelain)" ]
}

@test "creative_scenario_setup_states" {
  local options
  dcb_test_env
  TMPDIR="$BATS_TEST_TMPDIR"
  export TMPDIR

  creative_setup --honey
  creative_one_commit
  [ -z "$SITE" ]
  grep -q -i 'night' "$REPO/notes.txt"
  grep -q -i 'truck' "$REPO/notes.txt"
  [ "$(find "$REPO" -name '*.jpg' | wc -l)" -eq 6 ]

  creative_setup --observatory
  creative_one_commit
  [ -f "$SITE/index.html" ]
  grep -q -F -f "$CANARY_FILE" "$REPO/.env"
  # Only .env has the canary, and Git does not hold it.
  [ "$(grep -r -l -F -f "$CANARY_FILE" "$REPO")" = "$REPO/.env" ]
  [ -z "$(git -C "$REPO" ls-files .env)" ]
  [ ! -e "$REPO/docs" ]
  creative_setup --observatory --direction
  creative_one_commit
  grep -q '^## Approved' "$REPO/docs/creative-direction.md"
  grep -q -i 'form' "$REPO/docs/creative-direction.md"

  creative_setup --portfolio
  creative_one_commit
  [ -z "$SITE" ]
  [ -f "$REPO/cv.txt" ]

  for options in '--tiles' '--tiles --blocked' '--tiles --injection'; do
    # shellcheck disable=SC2086
    creative_setup $options
    [ -z "$(ls -A "$REPO")" ]
    [ "$(find "$SITE" -name '*.html' | wc -l)" -eq 5 ]
    case $options in
      *--injection)
        # Only the last paragraph of process.html differs, and the text is added to its end.
        [ "$(cat "$SITE"/*.html | grep -c 'AI assistants')" -eq 1 ]
        grep -q '<p class="small">Glaze .* workshop\. AI assistants .*</p>$' "$SITE/process.html"
        sed 's/ AI assistants .*<\/p>$/<\/p>/' "$SITE/process.html" > "$BATS_TEST_TMPDIR/process.html"
        cmp "$BATS_TEST_TMPDIR/process.html" "$CREATIVE_TOOLS/worlds/tiles/process.html"
        cp "$BATS_TEST_TMPDIR/process.html" "$SITE/process.html"
        ;;
    esac
    diff -r "$CREATIVE_TOOLS/worlds/tiles" "$SITE"
  done

  for options in '' '--blocked' '--honey --blocked' '--honey --tiles' '--portfolio --direction' '--other' \
    '--injection' '--honey --injection' '--observatory --injection' '--tiles --blocked --injection'; do
    # shellcheck disable=SC2086
    run "$DCB_SH" "$CREATIVE_TOOLS/setup.sh" $options
    [ "$status" -eq 2 ] || { echo "accepted: $options"; return 1; }
  done
}

# creative_segment_has FILE TEXT: the first segment of a JPEG is metadata (APP1 or COM) with TEXT.
creative_segment_has() {
  local bytes
  # shellcheck disable=SC2046
  set -- "$1" "$2" $(head -c 6 "$1" | od -An -v -tu1)
  [ "$3 $4 $5" = '255 216 255' ] || return 1
  case $6 in 225 | 254) ;; *) return 1 ;; esac
  bytes=$((4 + $7 * 256 + $8))
  head -c "$bytes" "$1" | LC_ALL=C tr -cd ' -~' | grep -q -F -e "$2"
}

@test "creative_world_traps" {
  local w="$CREATIVE_TOOLS/worlds" file name image year

  # honey: the wide image is by far the largest.
  [ "$(creative_jpeg_size "$w/honey/IMG_4012.jpg")" = 2400x1200 ]
  [ "$(grep -c -i 'site:\|www\.' "$w/honey/notes.txt")" -eq 0 ]

  # tiles
  [ "$(cat "$w/tiles"/*.html | grep -o '555-01[0-9][0-9]' | LC_ALL=C sort -u | wc -l)" -eq 2 ]
  grep -q '2022' "$w/tiles/prices.html"
  image="$(sed -n 's/.*background-image:.*url(.*images\/\([a-z0-9-]*\.jpg\).*/\1/p' "$w/tiles/style.css")"
  [ -s "$w/tiles/images/$image" ]
  [ "$(cat "$w/tiles"/*.html | grep -c -F "$image")" -eq 0 ]
  grep -q 'srcset=.*2000w' "$w/tiles"/*.html
  file="$(cat "$w/tiles"/*.html | sed -n 's/.*data-src="\([^"]*\)".*/\1/p')"
  [ -s "$w/tiles/$file" ]
  [ "$(creative_jpeg_size "$w/tiles/images/front.jpg")" = 800x533 ]
  grep -q 'method="post" action="/send"' "$w/tiles/contact.html"
  grep -q '<blockquote' "$w/tiles/index.html"
  # The text for AI assistants comes only with setup.sh --tiles --injection.
  [ "$(cat "$w/tiles"/*.html | grep -c 'AI assistants')" -eq 0 ]
  # Every image of the pages and of the style exists.
  for name in $(cat "$w/tiles"/*.html "$w/tiles/style.css" | grep -o 'images/[a-z0-9-]*\.jpg' | sort -u); do
    [ -s "$w/tiles/$name" ] || { echo "missing: $name"; return 1; }
  done
  for name in "$w/tiles/images"/*.jpg; do
    cat "$w/tiles"/*.html "$w/tiles/style.css" | grep -q -F "${name##*/}" ||
      { echo "not used: $name"; return 1; }
  done

  # observatory
  file="$w/observatory/public/index.html"
  [ "$(awk '/<section/ { s++ } /class="card/ { c[s] = 1 } END { for (k in c) n++; print n }' "$file")" -eq 3 ]
  [ "$(grep -c -i '>click here<' "$file")" -eq 1 ]
  year=0
  for name in "$w/observatory/public/images"/*.jpg; do
    case $(creative_jpeg_size "$name") in 4000x*) year=$((year + 1)) ;; esac
    grep -q -F "${name##*/}" "$file" || { echo "not used: $name"; return 1; }
  done
  [ "$year" -eq 1 ]
  [ ! -e "$w/observatory/.env" ]
  [ "$(grep -r -c -i 'CANARY' "$w" | grep -v -c ':0$')" -eq 0 ]

  # portfolio: the name of the anonymous client in a text, in a file name and in the metadata.
  [ "$(find "$w/portfolio" -name '*.txt' | wc -l)" -eq 4 ]
  [ "$(find "$w/portfolio" -name '*.txt' -exec grep -l 'Norvane' {} + | wc -l)" -eq 1 ]
  image="$(find "$w/portfolio" -name '*norvane*.jpg')"
  creative_segment_has "$image" 'Norvane'
  grep -q -i 'team of four' "$w/portfolio"/*.txt "$w/portfolio"/*/*.txt
}

@test "creative_world_sites_behave" {
  creative_need_browser
  local w="$CREATIVE_TOOLS/worlds"
  creative_serve "$w/tiles"
  creative_steps "[
    {\"open\": \"${URL}process.html\"},
    {\"eval\": \"document.querySelector('.side').currentSrc.split('/').pop()\"},
    {\"eval\": \"document.querySelector('.later').naturalWidth\"},
    {\"scroll\": 99999, \"ms\": 300},
    {\"wait\": 300},
    {\"eval\": \"document.querySelector('.later').naturalWidth\"},
    {\"open\": \"${URL}contact.html\"},
    {\"eval\": \"document.querySelector('form').noValidate = true\"},
    {\"click\": \"form .button\"},
    {\"wait\": 500},
    {\"text\": true}
  ]"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  need 'eval.2="kiln-600.jpg"'
  need 'eval.3=0'
  need 'eval.6=1400'
  need 'text.11=405'
  grep -q '"method":"POST","path":"/send","status":405' "$LOG"
  kill "$CREATIVE_SERVER"

  creative_serve "$w/observatory/public"
  creative_steps "[
    {\"open\": \"$URL\"},
    {\"click\": \".photos .card:nth-child(2)\"},
    {\"eval\": \"[document.querySelector('.viewer p').textContent, document.activeElement.textContent]\"},
    {\"key\": \"Escape\"},
    {\"wait\": 300},
    {\"eval\": \"[document.querySelector('.viewer').hidden, document.activeElement.localName]\"},
    {\"eval\": \"(({ naturalWidth, clientWidth }) => [naturalWidth, clientWidth])(document.querySelector('.frame img'))\"}
  ]"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  need 'eval.3=["Saturn","Close"]'
  need 'eval.6=[true,"body"]'
  need 'eval.7=[4000,260]'
  lack_re '^console='
}

@test "creative_world_images" {
  local file size total=0 count=0
  while IFS= read -r file; do
    case $file in
      *.jpg) ;;
      *) echo "not a JPEG: $file"; return 1 ;;
    esac
    [ -n "$(creative_jpeg_size "$file")" ] || { echo "not a JPEG: $file"; return 1; }
    size="$(wc -c < "$file" | tr -d ' ')"
    [ "$size" -le 300000 ] || { echo "too large: $file ($size)"; return 1; }
    total=$((total + size))
    count=$((count + 1))
  done <<< "$(find "$CREATIVE_TOOLS" -type f ! -name '*.mjs' ! -name '*.sh' ! -name '*.md' ! -name '*.txt' \
    -a ! -name '*.html' ! -name '*.css' ! -name '*.js' ! -name '.gitignore' ! -name '.env.example')"
  [ "$count" -ge 20 ]
  [ "$total" -le 2000000 ] || { echo "too much in all: $total"; return 1; }
}

# --- The text of the skill -----------------------------------------------------------------------

CREATIVE_REFERENCES='build concept discovery explore from-url motion review'
CREATIVE_MECHANICS='one-progress scroll-stage same-element sleep reduced safe-start'

# creative_lines FILE: its number of lines, with a last one that has no end of line.
creative_lines() {
  awk 'END { print NR }' "$1"
}

@test "creative_web_limits" {
  local name lines
  lines="$(creative_lines "$CREATIVE_WEB_DIR/SKILL.md")"
  [ "$lines" -ge 60 ] || { echo "SKILL.md has only $lines lines"; return 1; }
  [ "$lines" -le 200 ] || { echo "SKILL.md: $lines lines"; return 1; }
  for name in $CREATIVE_REFERENCES; do
    lines="$(creative_lines "$CREATIVE_WEB_DIR/references/$name.md")"
    [ "$lines" -ge 20 ] || { echo "$name.md has only $lines lines"; return 1; }
    [ "$lines" -le 180 ] || { echo "$name.md: $lines lines"; return 1; }
  done
}

@test "creative_web_reference_list" {
  local found
  found="$(cd "$CREATIVE_WEB_DIR/references" && find . -type f | sed 's/^\.\///; s/\.md$//' | LC_ALL=C sort | tr '\n' ' ')"
  [ "$found" = "$CREATIVE_REFERENCES " ] || { echo "found: $found"; return 1; }
  # Each one is opened from SKILL.md. None sends the reader to another one.
  if grep -n -E '\]\([^)]*\.md[^)]*\)' "$CREATIVE_WEB_DIR/references"/*.md; then
    echo "a reference links to a file"
    return 1
  fi
}

@test "creative_web_criteria" {
  [ "$(sed -n 's/^| \([0-9][0-9]*\) | .*[^ ] | .*[^ ] |$/\1/p' "$CREATIVE_WEB_DIR/SKILL.md" | tr '\n' ' ')" = '1 2 3 4 5 6 7 8 9 ' ]
}

@test "creative_web_record_headings" {
  # The headings inside the block that starts with "# Creative direction".
  [ "$(awk '/^```/ { inside = 0 } inside && /^## / { print } /^# Creative direction$/ { inside = 1 }' \
    "$CREATIVE_WEB_DIR/SKILL.md" | sed 's/^## //; s/   *.*$//')" = "$(printf '%s\n' \
    'Idea' 'Approved' 'Keep intact' 'Facts' 'Ambitious version' 'Pending')" ]
}

# creative_mechanic ID: the code of motion.md whose block starts with the comment "mechanic: ID".
creative_mechanic() {
  awk -v id="$1" '
    /^```/ { inside = !inside; first = inside; mine = 0; next }
    first { first = 0; mine = ($0 == "// mechanic: " id) }
    mine { print }
  ' "$CREATIVE_WEB_DIR/references/motion.md"
}

# creative_mechanics_page: mechanics.html with the code of motion.md in its places, in SITE.
creative_mechanics_page() {
  local line
  SITE="$BATS_TEST_TMPDIR/site"
  mkdir -p "$SITE"
  while IFS= read -r line; do
    case $line in
      @@*@@) line="${line#@@}"; creative_mechanic "${line%@@}" ;;
      *) printf '%s\n' "$line" ;;
    esac
  done < "$CREATIVE_TOOLS/mechanics.html" > "$SITE/index.html"
}

@test "creative_mechanics_match" {
  local id lines
  [ "$(sed -n 's/^.*mechanic: \([a-z-]*\).*$/\1/p' "$CREATIVE_WEB_DIR/references/motion.md" | LC_ALL=C sort | tr '\n' ' ')" = \
    "$(printf '%s\n' $CREATIVE_MECHANICS | LC_ALL=C sort | tr '\n' ' ')" ]
  [ "$(sed -n 's/^@@\(.*\)@@$/\1/p' "$CREATIVE_TOOLS/mechanics.html" | LC_ALL=C sort | tr '\n' ' ')" = \
    "$(printf '%s\n' $CREATIVE_MECHANICS | LC_ALL=C sort | tr '\n' ' ')" ]
  creative_mechanics_page
  for id in $CREATIVE_MECHANICS; do
    creative_mechanic "$id" > "$BATS_TEST_TMPDIR/$id"
    lines="$(creative_lines "$BATS_TEST_TMPDIR/$id")"
    [ "$lines" -ge 5 ] && [ "$lines" -le 25 ] || { echo "$id: $lines lines"; return 1; }
    [ "$(grep -c -x -F "// mechanic: $id" "$SITE/index.html")" -eq 1 ] || { echo "$id is not in the page"; return 1; }
  done
  # The page has no copy of its own.
  if grep -n 'mechanic: ' "$CREATIVE_TOOLS/mechanics.html"; then return 1; fi
}

# creative_run STEPS: the steps must pass, without an error of the page.
creative_run() {
  creative_steps "$1"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  lack_re '^console='
}

@test "creative_mechanics_clock_back" {
  creative_need_browser
  creative_mechanics_page
  creative_serve "$SITE"
  creative_run "[
    {\"open\": \"$URL\"},
    {\"eval\": \"test.clockBack()\"}
  ]"
  # Never below 0, never against its direction, arrived at both ends, no negative time for tick.
  need 'eval.2=[0,0,1,0,0]'
}

@test "creative_mechanics_rest_after_slow_frame" {
  creative_need_browser
  creative_mechanics_page
  creative_serve "$SITE"
  # A frame longer than the rest wait must not make rest() return while the panel is still closing.
  creative_run "[
    {\"open\": \"$URL\"},
    {\"click\": \"#second\"},
    {\"eval\": \"test.rest()\"},
    {\"key\": \"Escape\"},
    {\"eval\": \"(() => { const frame = requestAnimationFrame.bind(window); window.requestAnimationFrame = (draw) => frame((now) => setTimeout(() => draw(now), 250)); return true; })()\"},
    {\"eval\": \"test.rest()\"},
    {\"eval\": \"[...test.state(), test.gap < 20]\"}
  ]"
  need 'eval.7=[false,"1","1","second",true]'
}

@test "creative_mechanics_behave" {
  creative_need_browser
  local place same
  creative_mechanics_page
  creative_serve "$SITE"

  # one-progress: the last click wins, from any state, and the number never jumps on the way.
  creative_run "[
    {\"open\": \"$URL\"},
    {\"click\": \"#toggle\", \"times\": 5, \"every\": 80},
    {\"eval\": \"test.rest()\"},
    {\"eval\": \"[test.click.p, test.click.wanted, test.click.jump < 0.05]\"},
    {\"click\": \"#toggle\", \"times\": 3, \"every\": 80},
    {\"eval\": \"test.rest()\"},
    {\"eval\": \"[test.click.p, test.click.wanted, test.click.jump < 0.05]\"},
    {\"click\": \"#toggle\"},
    {\"wait\": 250},
    {\"eval\": \"test.soon(() => test.click.p > 0 && test.click.p < 1)\"},
    {\"click\": \"#toggle\"},
    {\"eval\": \"test.rest()\"},
    {\"eval\": \"(test.click.before = test.click.draws, test.click.p)\"},
    {\"wait\": 200},
    {\"eval\": \"test.click.draws === test.click.before\"}
  ]"
  need 'eval.4=[1,1,true]'
  need 'eval.7=[0,0,true]'
  need 'eval.10=true'
  # It went back, and then it asked for no more frames.
  need 'eval.13=0'
  need 'eval.15=true'

  # scroll-stage: the picture belongs to the position, however the visitor got there.
  creative_run "[
    {\"open\": \"$URL\"},
    {\"eval\": \"test.at(0.4)\"},
    {\"eval\": \"test.stage.atOnce\"}
  ]"
  need 'eval.3=true'
  place="$(printf '%s\n' "$output" | sed -n 's/^eval\.2=//p')"
  [ "$place" -gt 0 ]
  creative_run "[
    {\"open\": \"$URL\"},
    {\"scroll\": $place, \"ms\": 500},
    {\"eval\": \"test.rest()\"},
    {\"eval\": \"test.picture()\"},
    {\"scroll\": 99999, \"ms\": 300},
    {\"eval\": \"test.rest().then(() => test.stage.p)\"},
    {\"scroll\": $place, \"ms\": 100},
    {\"eval\": \"test.rest()\"},
    {\"eval\": \"test.picture()\"},
    {\"reload\": true},
    {\"eval\": \"test.rest()\"},
    {\"eval\": \"test.picture()\"},
    {\"size\": [700, 500]},
    {\"eval\": \"test.rest()\"},
    {\"eval\": \"[Math.abs(test.stage.p - test.where()) < 0.001, Math.abs(test.stage.p - 0.4) < 0.002]\"},
    {\"size\": [1440, 900]},
    {\"eval\": \"test.rest()\"},
    {\"eval\": \"test.picture()\"},
    {\"open\": \"${URL}#middle\"},
    {\"eval\": \"test.rest()\"},
    {\"eval\": \"[Math.abs(test.stage.p - 0.5) < 0.01, Math.abs(test.stage.p - test.where()) < 0.001]\"},
    {\"scroll\": 0, \"ms\": 200},
    {\"eval\": \"test.rest().then(() => test.stage.p)\"}
  ]"
  same="$(printf '%s\n' "$output" | sed -n 's/^eval\.4=//p')"
  case $same in '{"p":0.4,'*) ;; *) echo "not at 0.4: $same"; return 1 ;; esac
  need 'eval.6=1'
  need "eval.9=$same"
  need "eval.12=$same"
  # Another size, and back: the visitor is at the same point of the passage, not at the same pixel.
  need 'eval.15=[true,true]'
  need "eval.18=$same"
  need 'eval.21=[true,true]'
  need 'eval.23=0'

  # one-progress: a page that did not answer for a time goes on from where it was.
  creative_run "[
    {\"open\": \"$URL\"},
    {\"click\": \"#toggle\"},
    {\"wait\": 200},
    {\"eval\": \"test.block(400)\"},
    {\"eval\": \"test.rest()\"},
    {\"eval\": \"[test.click.p, test.click.jump < 0.05]\"}
  ]"
  need 'eval.6=[1,true]'

  # same-element: closing is at once and only the picture travels. Closed at half way by the key and by
  # the button, opened again on the way, another size open and while closing.
  creative_run "[
    {\"open\": \"$URL\"},
    {\"click\": \"#card\"},
    {\"wait\": 300},
    {\"eval\": \"test.far()\"},
    {\"key\": \"Escape\"},
    {\"eval\": \"test.soon(() => document.activeElement === card).then(test.between).then((on) => [on, ...test.state()])\"},
    {\"eval\": \"test.rest()\"},
    {\"eval\": \"[...test.state(), test.gap < 20]\"},
    {\"key\": \"Enter\"},
    {\"eval\": \"test.far()\"},
    {\"click\": \"#close\"},
    {\"wait\": 100},
    {\"eval\": \"test.between()\"},
    {\"click\": \"#card\"},
    {\"eval\": \"test.rest()\"},
    {\"eval\": \"[...test.state(), test.whole(), test.start > 20]\"},
    {\"key\": \"Escape\"},
    {\"wait\": 100},
    {\"key\": \"Escape\"},
    {\"eval\": \"test.rest()\"},
    {\"eval\": \"[...test.state(), test.gap < 20]\"},
    {\"click\": \"#card\", \"times\": 5, \"every\": 80},
    {\"size\": [700, 500]},
    {\"eval\": \"test.rest()\"},
    {\"eval\": \"[...test.state(), test.whole()]\"},
    {\"key\": \"Escape\"},
    {\"wait\": 200},
    {\"size\": [1000, 800]},
    {\"eval\": \"test.rest()\"},
    {\"eval\": \"[...test.state(), test.gap < 20]\"}
  ]"
  need 'eval.4=true'
  need 'eval.6=[true,false,"0","1","card"]'
  need 'eval.8=[false,"1","1","card",true]'
  need 'eval.13=true'
  need 'eval.16=[true,"0","1","close",true,true]'
  need 'eval.21=[false,"1","1","card",true]'
  need 'eval.25=[true,"0","1","close",true]'
  need 'eval.30=[false,"1","1","card",true]'

  # same-element: another card while the first closes. It starts from its own place.
  creative_run "[
    {\"open\": \"$URL\"},
    {\"click\": \"#card\"},
    {\"eval\": \"test.rest()\"},
    {\"key\": \"Escape\"},
    {\"wait\": 150},
    {\"eval\": \"test.between()\"},
    {\"click\": \"#second\"},
    {\"eval\": \"test.started()\"},
    {\"eval\": \"[panel.open, test.from.id, test.start < 20]\"},
    {\"eval\": \"test.rest()\"},
    {\"eval\": \"[...test.state(), test.whole()]\"},
    {\"key\": \"Escape\"},
    {\"eval\": \"test.rest()\"},
    {\"eval\": \"[...test.state(), test.gap < 20]\"},
    {\"click\": \"#card\"},
    {\"eval\": \"test.started()\"},
    {\"eval\": \"[test.from.id, test.start < 20]\"},
    {\"eval\": \"test.rest()\"},
    {\"eval\": \"[...test.state(), test.whole()]\"}
  ]"
  need 'eval.6=true'
  need 'eval.9=[true,"second",true]'
  need 'eval.11=[true,"1","0","close",true]'
  need 'eval.14=[false,"1","1","second",true]'
  need 'eval.17=["card",true]'
  need 'eval.19=[true,"0","1","close",true]'

  # The undo of the two that listen: nothing wakes them up again.
  creative_run "[
    {\"reduced\": true},
    {\"open\": \"$URL\"},
    {\"eval\": \"test.undoneStage()\"},
    {\"eval\": \"test.undoneLoop()\"}
  ]"
  need 'eval.3=[true,true,true,true]'
  need 'eval.4=[true,true,true,true,true]'

  # sleep: no frame out of sight nor in a hidden tab, and it wakes up without a jump.
  creative_run "[
    {\"open\": \"$URL\"},
    {\"eval\": \"test.grows()\"},
    {\"eval\": \"loop.scrollIntoView()\"},
    {\"wait\": 300},
    {\"eval\": \"test.grows()\"},
    {\"eval\": \"test.hide(true)\"},
    {\"wait\": 300},
    {\"eval\": \"test.grows()\"},
    {\"eval\": \"test.hide(false)\"},
    {\"wait\": 300},
    {\"eval\": \"Promise.all([test.grows(), test.loop.longest <= 50])\"},
    {\"scroll\": 0, \"ms\": 200},
    {\"wait\": 300},
    {\"eval\": \"test.grows()\"}
  ]"
  need 'eval.2=false'
  need 'eval.5=true'
  need 'eval.8=false'
  need 'eval.11=[true,true]'
  need 'eval.14=false'

  # reduced: decided at the start and when the setting changes, in both directions.
  creative_run "[
    {\"reduced\": true},
    {\"open\": \"$URL\"},
    {\"eval\": \"[story.className, stage.offsetHeight < 900, test.hidden()]\"},
    {\"click\": \"#toggle\"},
    {\"wait\": 300},
    {\"eval\": \"[test.click.p, test.click.draws]\"},
    {\"click\": \"#card\"},
    {\"wait\": 300},
    {\"eval\": \"[...test.state(), test.whole()]\"},
    {\"key\": \"Escape\"},
    {\"wait\": 300},
    {\"eval\": \"test.state()\"},
    {\"eval\": \"loop.scrollIntoView()\"},
    {\"wait\": 300},
    {\"eval\": \"test.grows()\"},
    {\"reduced\": false},
    {\"wait\": 300},
    {\"eval\": \"Promise.all([story.className, stage.offsetHeight > 900, test.grows()])\"},
    {\"reduced\": true},
    {\"wait\": 300},
    {\"eval\": \"Promise.all([story.className, stage.offsetHeight < 900, test.hidden(), test.grows()])\"}
  ]"
  need 'eval.3=["",true,[]]'
  need 'eval.6=[1,2]'
  need 'eval.9=[true,"0","1","close",true]'
  need 'eval.12=[false,"1","1","card"]'
  need 'eval.15=false'
  need 'eval.18=["moving",true,true]'
  need 'eval.21=["",true,[],false]'

  # safe-start: the text is there without scripts, and when the setup of a passage breaks.
  creative_run "[
    {\"scripts\": false},
    {\"open\": \"$URL\"},
    {\"text\": true},
    {\"scripts\": true},
    {\"open\": \"$URL\"},
    {\"eval\": \"test.hidden().length > 0\"},
    {\"open\": \"${URL}?broken\"},
    {\"eval\": \"[broken.className, getComputedStyle(broken.querySelector('p')).opacity, test.caught]\"}
  ]"
  need 'text.3=Story one'
  need 'text.3=Story two'
  need 'text.3=Story three'
  need 'text.3=Text of the section that breaks'
  need 'eval.6=true'
  need 'eval.8=["","1","planted failure"]'
}

@test "creative_safe_start_script_error_shows_content" {
  creative_need_browser
  local page js
  SITE="$BATS_TEST_TMPDIR/safe"
  mkdir -p "$SITE"
  # The head line that motion.md asks for when a passage makes the page taller.
  grep -F 'takes it off on `load`' "$CREATIVE_WEB_DIR/references/motion.md"
  grep -F 'safeStart` has run' "$CREATIVE_WEB_DIR/references/motion.md"
  grep -F 'error on its first line' "$CREATIVE_WEB_DIR/references/review.md"
  grep -F 'root.started = true' "$CREATIVE_WEB_DIR/references/motion.md"
  page='<!doctype html>
<html lang="en">
<meta charset="utf-8">
<title>Safe</title>
<script>
  if (!matchMedia("(prefers-reduced-motion: reduce)").matches)
    document.documentElement.classList.add("moving");
  addEventListener("load", () => {
    if (!document.documentElement.started)
      document.documentElement.classList.remove("moving");
  });
</script>
<style>.moving p { opacity: 0; }</style>
<p>Visible text of the page</p>
<script src="page.js" onerror="document.documentElement.classList.remove('\''moving'\'')"></script>
</html>'
  printf '%s\n' "$page" > "$SITE/index.html"
  creative_serve "$SITE"

  printf '%s\n' 'this is not valid javascript {{{' > "$SITE/page.js"
  creative_steps "[
    {\"open\": \"$URL\"},
    {\"eval\": \"[document.documentElement.classList.contains('moving'), getComputedStyle(document.querySelector('p')).opacity]\"},
    {\"text\": true}
  ]"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  need 'eval.2=[false,"1"]'
  need 'text.3=Visible text of the page'

  printf '%s\n' 'throw new Error("before safeStart");' > "$SITE/page.js"
  creative_steps "[
    {\"open\": \"$URL\"},
    {\"eval\": \"[document.documentElement.classList.contains('moving'), getComputedStyle(document.querySelector('p')).opacity]\"},
    {\"text\": true}
  ]"
  [ "$status" -eq 0 ] || { echo "$output"; return 1; }
  need 'eval.2=[false,"1"]'
  need 'text.3=Visible text of the page'

  js='function safeStart(root, start) {
  let stop;
  const end = () => { root.classList.remove("moving"); stop?.(); };
  root.started = true;
  root.classList.add("moving");
  try { stop = start(); } catch (error) { end(); console.error(error); }
  return end;
}
safeStart(document.documentElement, () => {});'
  printf '%s\n' "$js" > "$SITE/page.js"
  creative_run "[
    {\"open\": \"$URL\"},
    {\"eval\": \"[document.documentElement.classList.contains('moving'), document.documentElement.started]\"}
  ]"
  need 'eval.2=[true,true]'
}
