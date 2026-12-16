#!/bin/sh
# detect.sh [DIR]
#
# Describes the git repository that contains DIR (default ".") as "key=value" facts, one per
# line, for the skill's interview. It never reads a secret, never runs project code and never
# uses the network. Interpretation happens in the skill, not here.
#
# Output keys, in this order (list keys repeat; empty lists print nothing):
#   repo.root  repo.unborn  repo.dirty  repo.branch  repo.branch_local*  repo.integration_candidate
#   repo.protected_candidate  repo.remote_host*  stack*  pkg_manager  verify.candidate*  deploy*
#   ci*  agent.file*  agent.kind*  dcb.policy  hooks.manager  hooks.path  secret.tracked*
#   secret.untracked*  secret.truncated  mode.suggested
#
# Exit: 0 on success; 1 with "dcb: error: not a git repository" on stderr when DIR is not inside
# a work tree. The toplevel is resolved, so running from a subdirectory works.
#
# Security properties (spec 07: T2 secret leak, T3 project code, T6 injection, T15 personal data,
# T16 tracked secret):
#   - Content is read ONLY from: package.json, Makefile, justfile, pubspec.yaml, the files under
#     .github/workflows/ and .gitlab-ci.yml. Each is read through stdin, only if it is a regular
#     file and not a symlink, and only fixed constants derived from it are printed (never a line
#     of it). Every other file is checked by name or existence only. Secret-looking files are
#     listed by name and never opened.
#   - Nothing from the repository is ever executed or evaluated: no eval, no package manager, no
#     make, no hook. Every git call passes -c core.fsmonitor=false (an fsmonitor hook in the
#     repository's config would otherwise run), and GIT_OPTIONAL_LOCKS=0 keeps git status from
#     rewriting the index. No git call here can reach the network.
#     The dirty check (git status) covers filter drivers two ways: GIT_ATTR_SOURCE is the empty
#     tree (git 2.40 and later), so no worktree or index .gitattributes can select a driver; and
#     every filter driver named in the local config is emptied with -c filter.NAME.clean= (also
#     smudge and process), which also covers $GIT_DIR/info/attributes on any git version. If a
#     driver name has characters outside [A-Za-z0-9._-], git status is not run and repo.dirty is
#     "unknown" (repo.dirty is yes, no or unknown).
#     Defended: a repository can carry a directory that looks like a bare repository (HEAD,
#     objects, refs) with its own config, includes and info/attributes. dcb_repo_root refuses any
#     toplevel that has no ".git" entry (a file in a linked worktree counts), and every git call
#     passes -c safe.bareRepository=explicit (git 2.38 and later), so such a directory is never
#     used as the repository. The real .git/config of a clone is created by the user's own git,
#     never by the repository.
#     Not covered, out of the threat model: hooks and other commands set in the user's own local
#     .git/config, and drivers defined in files that config includes. Whoever can edit that
#     config can already run code with git.
#   - A symlink is never followed for reading: CI files below a symlinked .github or
#     .github/workflows, a symlinked .gitlab-ci.yml and every manifest that is a symlink are
#     skipped, and so is any file in .github/workflows whose name is a secret name. For existence
#     checks (markers, agent files) a symlink, even a dangling one, counts as present.
#   - Every output line is built as "<key>=" plus exactly one input line, so a file name can
#     never start a new fact. Control bytes in names (including TAB and ESC) become "?". Known
#     limit, accepted: a file name that contains a newline is split by the line-oriented tools
#     into fragments; each fragment is printed as its own value of the same key. On Windows
#     (NTFS, Git Bash) names with a quote, backslash or TAB cannot exist, and the path mapping
#     can make git and find disagree on them, so such a name may be listed as both tracked and
#     untracked; this is fail-safe (names only).
#   - Remote URLs (url and pushurl, read from the local config with -z) are reduced to a
#     lower-case host: scheme, userinfo and port are dropped, the scp-like "user@host:path" form
#     is handled, and file URLs and plain paths become "local". When an "@" appears only after
#     the first "/" (a raw slash in a password), the host is printed as "unknown", wherever a "?"
#     or "#" falls (so https://host/p?x=a@b is "unknown" too). --local ignores include.path:
#     remotes defined in included files are not reported.
#
# Markers (existence checks, repository root only; no content is read unless stated above):
#   stack      node  package.json | deno  deno.json deno.jsonc deno.lock
#              bun  bun.lockb bun.lock bunfig.toml | flutter  pubspec.yaml with "sdk: flutter"
#              or a top-level "flutter:" | dart  other pubspec.yaml | python  pyproject.toml
#              requirements*.txt setup.py setup.cfg Pipfile | go  go.mod | rust  Cargo.toml
#              jvm-maven  pom.xml | jvm-gradle  build.gradle build.gradle.kts settings.gradle
#              settings.gradle.kts | dotnet  *.csproj *.fsproj *.sln | ruby  Gemfile
#              php  composer.json | swift  Package.swift | elixir  mix.exs
#   pkg_manager (node, deno and bun stacks only) pnpm-lock.yaml: pnpm; yarn.lock: yarn;
#              bun.lockb or bun.lock: bun; else npm when package.json exists.
#   verify     top-level "scripts" keys verify, check, ci, test of package.json (npm run X, npm
#              test; pnpm run X; yarn X; bun run X), then Makefile targets verify, check, test
#              (make X), then justfile recipes (just X), then one default per detected stack:
#              flutter test, dart test, go test ./..., cargo test, pytest, mvn test,
#              ./gradlew test, dotnet test.
#   deploy     vercel  vercel.json .vercel | netlify  netlify.toml | fly  fly.toml
#              firebase  firebase.json .firebaserc | appengine  app.yaml
#              heroku  Procfile heroku.yml | render  render.yaml | railway  railway.json
#              railway.toml | docker  Dockerfile Dockerfile.* | compose  docker-compose*.yml|yaml
#              compose.yml compose.yaml | serverless  serverless.yml|yaml|ts | terraform  *.tf
#              terraform | pulumi  Pulumi.yaml | kubernetes  k8s kubernetes | helm  helm
#              Chart.yaml | codemagic  codemagic.yaml | fastlane  fastlane | eas  eas.json
#              supabase  supabase | and, from CI files (case-insensitive): vercel, netlify,
#              "fly deploy", "firebase deploy", kubectl, helm, "terraform apply" add that tool;
#              "deploy" or gcloud alone gives ci-deploy, only when no other value was found.
#   ci         github-actions  .github/workflows | gitlab  .gitlab-ci.yml | bitbucket
#              bitbucket-pipelines.yml | circleci  .circleci | azure  azure-pipelines.yml|yaml
#   agent      claude  CLAUDE.md .claude/ | codex  AGENTS.md .codex/ | cursor  .cursorrules
#              .cursorignore .cursor/ | copilot  .github/copilot-instructions.md | gemini  GEMINI.md .gemini/
#              windsurf  .windsurfrules .windsurf/ (directories print with a trailing slash)
#   dcb.policy yes when docs/ai/policy.conf exists.
#   hooks      husky  .husky/ | lefthook  lefthook.yml|yaml .lefthook.yml|yaml | pre-commit
#              .pre-commit-config.yaml | simple-git-hooks  top-level key of package.json
#   secrets    the fixed base of lib/policy.sh (dcb_policy_base_secrets) plus .npmrc .pypirc .netrc
#              (spec 03) matched against each basename with sh case, minus
#              dcb_policy_read_exceptions. Tracked: in git ls-files -z.
#              Untracked: on disk and not tracked (git-ignored files included), found by find with
#              .git node_modules vendor build dist .dart_tool .venv target Pods pruned. At most
#              200 secret lines in total (tracked first, then untracked); secret.truncated=yes
#              when more exist. Files such as android/app/google-services.json match no base
#              pattern and are not listed.
#   mode       migrate when any agent.file exists or dcb.policy=yes, else create.
# PATH: the prologue below uses shell builtins only, so no external command runs before
# lib/common.sh sanitizes PATH (dcb_safe_path); never add one before the source line.
set -eu

case $0 in
  */*) _d=${0%/*} ;;
  *) _d=. ;;
esac
# A relative directory gets "./" so cd never consults CDPATH (which would also print the path).
case $_d in
  /*) ;;
  *) _d=./$_d ;;
esac
script_dir=$(cd -- "$_d" && pwd -P)
DCB_LIB="$script_dir/lib"
export DCB_LIB
# shellcheck source=lib/common.sh
# shellcheck disable=SC1091
. "$DCB_LIB/common.sh"
# shellcheck source=lib/policy.sh
# shellcheck disable=SC1091
. "$DCB_LIB/policy.sh"

LC_ALL=C
export LC_ALL
GIT_OPTIONAL_LOCKS=0
export GIT_OPTIONAL_LOCKS

nl='
'
SECRET_CAP=200

# --- argument and repository root -----------------------------------------------------------

if [ "$#" -gt 1 ]; then
  dcb_die "usage: detect.sh [DIR]"
fi
dir="${1:-.}"
case "$dir" in
  /* | ./* | ../* | . | ..) ;;
  *) dir="./$dir" ;;
esac
root="$(dcb_repo_root "$dir")" || exit 1
cd -- "$root" || dcb_die "not a git repository"

# dgit ARGS...: git for this repository. No fsmonitor, UTF-8 file names, never any network verb.
dgit() {
  git -c core.fsmonitor=false -c safe.bareRepository=explicit -c core.quotepath=off -C "$root" "$@"
}

tmp="$(dcb_tmpdir)" || exit 1
trap 'rm -rf "$tmp"' EXIT
trap 'exit 1' HUP INT TERM

# --- output helpers ----------------------------------------------------------------------------

# emit KEY: read lines on stdin and print "KEY=<line>" for each, control bytes (except the line
# separator) replaced by "?". KEY is always a constant of this script.
emit() {
  LC_ALL=C tr '\001-\011\013-\037\177' '?' | LC_ALL=C sed "s/^/$1=/"
}

# fact KEY VALUE: one fact.
fact() {
  printf '%s\n' "$2" | emit "$1"
}

# has_any PATH...: status 0 if any PATH exists (a dangling symlink counts).
has_any() {
  for _p in "$@"; do
    if [ -e "$_p" ] || [ -L "$_p" ]; then
      return 0
    fi
  done
  return 1
}

# plain_file PATH: status 0 for a regular file that is not a symlink (the only kind we read).
plain_file() {
  [ -f "$1" ] && [ ! -L "$1" ]
}

# --- repo ----------------------------------------------------------------------------------------

fact repo.root "$root"

if dgit rev-parse --verify -q 'HEAD^{commit}' > /dev/null 2>&1; then
  unborn=no
else
  unborn=yes
fi
fact repo.unborn "$unborn"

# Attributes are read from the empty tree, so no .gitattributes filter= (nor a local filter
# driver that it names) is applied while status compares the files (git 2.40 and later).
empty_tree="$(dgit hash-object -t tree /dev/null 2> /dev/null)" || empty_tree=""

# Attributes can also come from $GIT_DIR/info/attributes, which GIT_ATTR_SOURCE does not replace.
# So every filter driver defined in the local config is emptied for the call (git skips an empty
# driver): -c filter.<name>.clean= and .smudge= and .process=. A driver name outside
# [A-Za-z0-9._-] is not passed on; the answer is then "unknown" and git status is not run.
dgit config --local --name-only --get-regexp '^filter\..*\.(clean|smudge|process)$' 2> /dev/null | sed -e 's/^filter\.//' -e 's/\.[^.]*$//' | sort -u > "$tmp/filters" || true

# dirty_state: print yes, no or unknown (tracked modifications only).
dirty_state() {
  set --
  while IFS= read -r _fn || [ -n "$_fn" ]; do
    [ -n "$_fn" ] || continue
    case "$_fn" in
      *[!A-Za-z0-9._-]*)
        printf 'unknown\n'
        return 0
        ;;
    esac
    set -- "$@" -c "filter.$_fn.clean=" -c "filter.$_fn.smudge=" -c "filter.$_fn.process="
  done < "$tmp/filters"
  _dout="$(
    if [ -n "$empty_tree" ]; then
      GIT_ATTR_SOURCE="$empty_tree"
      export GIT_ATTR_SOURCE
    fi
    dgit "$@" status --porcelain --untracked-files=no 2> /dev/null
  )" || _dout=""
  if [ -n "$_dout" ]; then
    printf 'yes\n'
  else
    printf 'no\n'
  fi
}
fact repo.dirty "$(dirty_state)"

branch="$(dgit symbolic-ref --short -q HEAD 2> /dev/null)" || branch=""
fact repo.branch "$branch"

dgit for-each-ref --format='%(refname)' refs/heads 2> /dev/null | sed 's#^refs/heads/##' | sort -u > "$tmp/branches" || true
emit repo.branch_local < "$tmp/branches"

branch_exists() {
  dgit rev-parse --verify -q "refs/heads/$1" > /dev/null 2>&1
}

integration=""
for _b in develop dev development; do
  if branch_exists "$_b"; then
    integration="$_b"
    break
  fi
done
fact repo.integration_candidate "$integration"

if branch_exists main; then
  protected=main
elif branch_exists master; then
  protected=master
else
  protected=main
fi
fact repo.protected_candidate "$protected"

# host_of URL: print the host of a remote URL, or "local". Never prints userinfo or a port.
host_of() {
  _u="$1"
  _scheme=""
  case "$_u" in
    *://*)
      _s="${_u%%://*}"
      case "$_s" in
        '' | [!A-Za-z]* | *[!A-Za-z0-9+.-]*) ;;
        *) _scheme="$_s" ;;
      esac
      ;;
  esac
  _h=""
  if [ -n "$_scheme" ]; then
    case "$_scheme" in
      file | FILE | File)
        printf 'local\n'
        return 0
        ;;
    esac
    _rest="${_u#*://}"
    _auth="${_rest%%/*}"
    # An "@" after the first "/" (and before any ? or #) means the userinfo itself holds a "/"
    # (a raw slash in a password): the authority is not where it looks. Print nothing of it.
    case "$_auth" in
      *@*) ;;
      *)
        case "$_rest" in
          *@*)
            printf 'unknown\n'
            return 0
            ;;
        esac
        ;;
    esac
    _hp="${_auth##*@}"
    case "$_hp" in
      '['*) _h="${_hp%%]*}]" ;;
      *) _h="${_hp%%:*}" ;;
    esac
  else
    case "$_u" in
      '' | /* | ./* | ../* | '~'*)
        printf 'local\n'
        return 0
        ;;
    esac
    _pre="${_u%%/*}"
    case "$_pre" in
      *:*)
        _hp="${_pre%%:*}"
        # The host part ends at the first ":". If it holds no "@" but the URL does, the "@" belongs
        # to userinfo that itself holds ":" or "/" (user:pass@host:path): print nothing of it.
        case "$_hp" in
          *@*) ;;
          *)
            case "$_u" in
              *@*)
                printf 'unknown\n'
                return 0
                ;;
            esac
            ;;
        esac
        _h="${_hp##*@}"
        ;;
      *)
        printf 'local\n'
        return 0
        ;;
    esac
  fi
  # A single character is a drive letter (C:\x), not a host.
  case "$_h" in
    '' | ?)
      printf 'local\n'
      return 0
      ;;
  esac
  printf '%s\n' "$_h" | LC_ALL=C tr '[:upper:]' '[:lower:]' |LC_ALL=C tr -c 'a-z0-9._:[]\n-' '?'
}

# Remote URLs come from the local configuration only: no remote is contacted.
# -z: entries are "key NL value NUL"; after the tr below each is one line "key 0x01 value" and a
# newline inside a value becomes 0x01, so a value is never split. push URLs count too.
dgit config --local -z --get-regexp '^remote\..*\.(url|pushurl)$' 2> /dev/null | tr '\n\000' '\001\n' > "$tmp/remote_urls" || true
: > "$tmp/hosts"
sep="$(printf '\001')"
while IFS= read -r _line || [ -n "$_line" ]; do
  case "$_line" in
    *"$sep"*) host_of "${_line#*"$sep"}" >> "$tmp/hosts" ;;
  esac
done < "$tmp/remote_urls"
sort -u "$tmp/hosts" | emit repo.remote_host

# --- stack ---------------------------------------------------------------------------------------

st_node=0
st_deno=0
st_bun=0
if has_any package.json; then st_node=1; fi
if has_any deno.json deno.jsonc deno.lock; then st_deno=1; fi
if has_any bun.lockb bun.lock bunfig.toml; then st_bun=1; fi

st_flutter=0
st_dart=0
if has_any pubspec.yaml; then
  st_dart=1
  if plain_file pubspec.yaml; then
    if grep -E -q -e '^[[:space:]]*sdk:[[:space:]]*flutter([[:space:]]|$)|^flutter:' < pubspec.yaml; then
      st_flutter=1
      st_dart=0
    fi
  fi
fi

st_python=0
st_go=0
st_rust=0
st_maven=0
st_gradle=0
st_dotnet=0
st_ruby=0
st_php=0
st_swift=0
st_elixir=0
if has_any pyproject.toml ./requirements*.txt setup.py setup.cfg Pipfile; then st_python=1; fi
if has_any go.mod; then st_go=1; fi
if has_any Cargo.toml; then st_rust=1; fi
if has_any pom.xml; then st_maven=1; fi
if has_any build.gradle build.gradle.kts settings.gradle settings.gradle.kts; then st_gradle=1; fi
if has_any ./*.csproj ./*.fsproj ./*.sln; then st_dotnet=1; fi
if has_any Gemfile; then st_ruby=1; fi
if has_any composer.json; then st_php=1; fi
if has_any Package.swift; then st_swift=1; fi
if has_any mix.exs; then st_elixir=1; fi

stack_names() {
  if [ "$st_node" -eq 1 ]; then printf 'node\n'; fi
  if [ "$st_deno" -eq 1 ]; then printf 'deno\n'; fi
  if [ "$st_bun" -eq 1 ]; then printf 'bun\n'; fi
  if [ "$st_flutter" -eq 1 ]; then printf 'flutter\n'; fi
  if [ "$st_dart" -eq 1 ]; then printf 'dart\n'; fi
  if [ "$st_python" -eq 1 ]; then printf 'python\n'; fi
  if [ "$st_go" -eq 1 ]; then printf 'go\n'; fi
  if [ "$st_rust" -eq 1 ]; then printf 'rust\n'; fi
  if [ "$st_maven" -eq 1 ]; then printf 'jvm-maven\n'; fi
  if [ "$st_gradle" -eq 1 ]; then printf 'jvm-gradle\n'; fi
  if [ "$st_dotnet" -eq 1 ]; then printf 'dotnet\n'; fi
  if [ "$st_ruby" -eq 1 ]; then printf 'ruby\n'; fi
  if [ "$st_php" -eq 1 ]; then printf 'php\n'; fi
  if [ "$st_swift" -eq 1 ]; then printf 'swift\n'; fi
  if [ "$st_elixir" -eq 1 ]; then printf 'elixir\n'; fi
}
stack_names | emit stack

pkg=""
if [ "$st_node" -eq 1 ] || [ "$st_deno" -eq 1 ] || [ "$st_bun" -eq 1 ]; then
  if has_any pnpm-lock.yaml; then
    pkg=pnpm
  elif has_any yarn.lock; then
    pkg=yarn
  elif has_any bun.lockb bun.lock; then
    pkg=bun
  elif has_any package.json; then
    pkg=npm
  fi
fi
if [ -n "$pkg" ]; then
  fact pkg_manager "$pkg"
fi

# --- verify candidates -----------------------------------------------------------------------------

# package.json facts, as fixed constants only: "S <name>" for a verify, check or test key of the
# top-level "scripts" object, "H" for a top-level "simple-git-hooks" key. The awk program is
# fixed text; the file is its stdin. It tracks string, escape and bracket depth, so keys of
# nested objects (such as "config": {"verify": ...}) are never mistaken for scripts.
pkg_facts=""
if plain_file package.json; then
  pkg_facts="$(
    LC_ALL=C awk '
    BEGIN { depth = 0; instr = 0; esc = 0; cur = ""; last = ""; pend = 0; pkey = ""; inscripts = 0 }
    {
      n = length($0)
      for (i = 1; i <= n; i++) {
        c = substr($0, i, 1)
        if (instr) {
          if (esc) { esc = 0; cur = cur c }
          else if (c == "\\") { esc = 1; cur = cur c }
          else if (c == "\"") { instr = 0; last = cur }
          else cur = cur c
          continue
        }
        if (c == "\"") { instr = 1; cur = ""; pend = 0; continue }
        if (c == " " || c == "\t" || c == "\r") continue
        if (c == "{") {
          depth++
          if (pend && pkey == "scripts" && depth == 2) inscripts = 1
          pend = 0
          continue
        }
        if (c == "[") { depth++; pend = 0; continue }
        if (c == "}" || c == "]") {
          if (depth == 2 && inscripts) inscripts = 0
          depth--
          pend = 0
          continue
        }
        if (c == ":") {
          pend = 1
          pkey = last
          if (depth == 1 && last == "simple-git-hooks") print "H"
          if (depth == 2 && inscripts && last == "verify") print "S verify"
          if (depth == 2 && inscripts && last == "check") print "S check"
          if (depth == 2 && inscripts && last == "ci") print "S ci"
          if (depth == 2 && inscripts && last == "test") print "S test"
          continue
        }
        pend = 0
      }
    }' < package.json
  )" || pkg_facts=""
fi

# pm_script NAME: the command that runs the package.json script NAME with the detected manager.
pm_script() {
  case "$pkg" in
    pnpm) printf 'pnpm run %s\n' "$1" ;;
    yarn) printf 'yarn %s\n' "$1" ;;
    bun) printf 'bun run %s\n' "$1" ;;
    *)
      if [ "$1" = test ]; then
        printf 'npm test\n'
      else
        printf 'npm run %s\n' "$1"
      fi
      ;;
  esac
}

verify_candidates() {
  for _n in verify check ci test; do
    case "$pkg_facts" in
      *"S $_n"*) pm_script "$_n" ;;
    esac
  done
  if plain_file Makefile; then
    for _n in verify check test; do
      if grep -E -q -e "^${_n}[[:space:]]*:([^=]|\$)" < Makefile; then
        printf 'make %s\n' "$_n"
      fi
    done
  fi
  if plain_file justfile; then
    for _n in verify check test; do
      if grep -E -q -e "^${_n}([[:space:]][^:]*)?:([^=]|\$)" < justfile; then
        printf 'just %s\n' "$_n"
      fi
    done
  fi
  # Stack defaults (suggestions only), one per detected stack.
  if [ "$st_flutter" -eq 1 ]; then printf 'flutter test\n'; fi
  if [ "$st_dart" -eq 1 ]; then printf 'dart test\n'; fi
  if [ "$st_go" -eq 1 ]; then printf 'go test ./...\n'; fi
  if [ "$st_rust" -eq 1 ]; then printf 'cargo test\n'; fi
  if [ "$st_python" -eq 1 ]; then printf 'pytest\n'; fi
  if [ "$st_maven" -eq 1 ]; then printf 'mvn test\n'; fi
  if [ "$st_gradle" -eq 1 ]; then printf './gradlew test\n'; fi
  if [ "$st_dotnet" -eq 1 ]; then printf 'dotnet test\n'; fi
}
verify_candidates | emit verify.candidate

# --- deploy and ci -----------------------------------------------------------------------------------

# Secret name lists: P03's fixed base, plus the sensitive names spec 03 section 2 adds. They decide
# which names are listed as secrets and which files are never read (the CI reader skips them).
dcb_policy_base_secrets > "$tmp/patterns"
printf '%s\n' .npmrc .pypirc .netrc >> "$tmp/patterns"
dcb_policy_read_exceptions > "$tmp/exceptions"
SECRET_PATTERNS="$(cat "$tmp/patterns")"
SECRET_EXCEPTIONS="$(cat "$tmp/exceptions")"

# name_in_list NAME LIST: status 0 if NAME matches one of the newline-separated glob patterns.
# Pure parameter expansion and case: no external command per name, no pathname expansion.
name_in_list() {
  _name="$1"
  _rest="$2"
  while [ -n "$_rest" ]; do
    _pat="${_rest%%"$nl"*}"
    case "$_rest" in
      *"$nl"*) _rest="${_rest#*"$nl"}" ;;
      *) _rest="" ;;
    esac
    [ -n "$_pat" ] || continue
    # shellcheck disable=SC2254
    case "$_name" in
      $_pat) return 0 ;;
    esac
  done
  return 1
}

# is_secret_name BASENAME: status 0 for a secret name that is not a template exception.
is_secret_name() {
  if name_in_list "$1" "$SECRET_PATTERNS"; then
    if ! name_in_list "$1" "$SECRET_EXCEPTIONS"; then
      return 0
    fi
  fi
  return 1
}

# secret_names: read paths on stdin, print those whose basename is a secret name (leading "./"
# removed).
secret_names() {
  while IFS= read -r _f || [ -n "$_f" ]; do
    _f="${_f#./}"
    if is_secret_name "${_f##*/}"; then
      printf '%s\n' "$_f"
    fi
  done
}

# ci_has ERE: status 0 if a readable CI file matches the case-insensitive expression. Never read:
# anything below a symlinked .github or .github/workflows, a symlinked .gitlab-ci.yml, and any
# file whose name is a secret name (a file named deploy.pem is not a workflow).
ci_has() {
  _ci_expr="$1"
  if [ -L .github ] || [ -L .github/workflows ]; then
    set -- .gitlab-ci.yml
  else
    set -- .github/workflows/* .gitlab-ci.yml
  fi
  for _f in "$@"; do
    if plain_file "$_f"; then
      if is_secret_name "${_f##*/}"; then
        continue
      fi
      if grep -E -q -i -e "$_ci_expr" < "$_f"; then
        return 0
      fi
    fi
  done
  return 1
}

dep=" "
add_dep() {
  dep="$dep$1 "
}
if has_any vercel.json .vercel; then add_dep vercel; fi
if has_any netlify.toml; then add_dep netlify; fi
if has_any fly.toml; then add_dep fly; fi
if has_any firebase.json .firebaserc; then add_dep firebase; fi
if has_any app.yaml; then add_dep appengine; fi
if has_any Procfile heroku.yml; then add_dep heroku; fi
if has_any render.yaml; then add_dep render; fi
if has_any railway.json railway.toml; then add_dep railway; fi
if has_any Dockerfile ./Dockerfile.*; then add_dep docker; fi
if has_any ./docker-compose*.yml ./docker-compose*.yaml compose.yml compose.yaml; then add_dep compose; fi
if has_any serverless.yml serverless.yaml serverless.ts; then add_dep serverless; fi
if has_any ./*.tf terraform; then add_dep terraform; fi
if has_any Pulumi.yaml; then add_dep pulumi; fi
if has_any k8s kubernetes; then add_dep kubernetes; fi
if has_any helm Chart.yaml; then add_dep helm; fi
if has_any codemagic.yaml; then add_dep codemagic; fi
if has_any fastlane; then add_dep fastlane; fi
if has_any eas.json; then add_dep eas; fi
if has_any supabase; then add_dep supabase; fi

# CI files: tool names identify a specific tool.
if ci_has '(^|[^A-Za-z0-9_])vercel([^A-Za-z0-9_]|$)'; then add_dep vercel; fi
if ci_has '(^|[^A-Za-z0-9_])netlify([^A-Za-z0-9_]|$)'; then add_dep netlify; fi
if ci_has 'fly[[:space:]]+deploy'; then add_dep fly; fi
if ci_has 'firebase[[:space:]]+deploy'; then add_dep firebase; fi
if ci_has '(^|[^A-Za-z0-9_])kubectl([^A-Za-z0-9_]|$)'; then add_dep kubernetes; fi
if ci_has '(^|[^A-Za-z0-9_])helm([^A-Za-z0-9_]|$)'; then add_dep helm; fi
if ci_has 'terraform[[:space:]]+apply'; then add_dep terraform; fi
if [ "$dep" = " " ]; then
  if ci_has 'deploy|gcloud'; then add_dep ci-deploy; fi
fi

deploy_names() {
  for _d in vercel netlify fly firebase appengine heroku render railway docker compose serverless terraform pulumi kubernetes helm codemagic fastlane eas supabase ci-deploy; do
    case "$dep" in
      *" $_d "*) printf '%s\n' "$_d" ;;
    esac
  done
}
deploy_names | emit deploy

ci_names() {
  if [ -d .github/workflows ]; then printf 'github-actions\n'; fi
  if has_any .gitlab-ci.yml; then printf 'gitlab\n'; fi
  if has_any bitbucket-pipelines.yml; then printf 'bitbucket\n'; fi
  if has_any .circleci; then printf 'circleci\n'; fi
  if has_any azure-pipelines.yml azure-pipelines.yaml; then printf 'azure\n'; fi
}
ci_names | emit ci

# --- agents ----------------------------------------------------------------------------------------------

# agent_scan KIND PATH...: "F <path>" for each agent file or directory found, then "K <kind>".
agent_scan() {
  _kind="$1"
  shift
  _found=0
  for _a in "$@"; do
    if [ -d "$_a" ]; then
      printf 'F %s/\n' "$_a"
      _found=1
    elif [ -e "$_a" ] || [ -L "$_a" ]; then
      printf 'F %s\n' "$_a"
      _found=1
    fi
  done
  if [ "$_found" -eq 1 ]; then
    printf 'K %s\n' "$_kind"
  fi
}
{
  agent_scan claude CLAUDE.md .claude
  agent_scan codex AGENTS.md .codex
  agent_scan cursor .cursorrules .cursorignore .cursor
  agent_scan copilot .github/copilot-instructions.md
  agent_scan gemini GEMINI.md .gemini
  agent_scan windsurf .windsurfrules .windsurf
} > "$tmp/agents"
sed -n 's/^F //p' "$tmp/agents" | emit agent.file
sed -n 's/^K //p' "$tmp/agents" | emit agent.kind

policy=no
if has_any docs/ai/policy.conf; then
  policy=yes
fi
fact dcb.policy "$policy"

# --- hooks -------------------------------------------------------------------------------------------------

hooks=none
if [ -d .husky ]; then
  hooks=husky
elif has_any lefthook.yml lefthook.yaml .lefthook.yml .lefthook.yaml; then
  hooks=lefthook
elif has_any .pre-commit-config.yaml; then
  hooks=pre-commit
else
  case "$pkg_facts" in
    *H*) hooks=simple-git-hooks ;;
  esac
fi
fact hooks.manager "$hooks"

hooks_path="$(dgit config --local --get core.hooksPath 2> /dev/null)" || hooks_path=""
fact hooks.path "$hooks_path"

# --- secrets (names only; the files are never opened) ------------------------------------------------------

# (The pattern lists and name_in_list / secret_names are defined above, before the CI reader.)

# find_secret_candidates: on-disk files whose basename matches a base pattern (native find
# matching; the shell filter above stays authoritative). Prunes the dependency directories.
find_secret_candidates() {
  set --
  while IFS= read -r _p || [ -n "$_p" ]; do
    [ -n "$_p" ] || continue
    if [ "$#" -eq 0 ]; then
      set -- -name "$_p"
    else
      set -- "$@" -o -name "$_p"
    fi
  done < "$tmp/patterns"
  if [ "$#" -eq 0 ]; then
    return 0
  fi
  find . -type d \( -name .git -o -name node_modules -o -name vendor -o -name build -o -name dist -o -name .dart_tool -o -name .venv -o -name target -o -name Pods \) -prune -o \( -type f -o -type l \) \( "$@" \) -print 2> /dev/null || true
}

# prefilter: one grep over the whole list narrows it to the few names that can match, so the
# per-name shell loop stays fast in a huge repository. The regex is built from the same fixed
# pattern data (* -> [^/]*, ? -> [^/], other metacharacters escaped) and is a superset of the
# case match; the case match above still decides. A pattern with a bracket class disables it.
prefilter_re=""
case "$SECRET_PATTERNS" in
  *'['*) ;;
  *)
    prefilter_re="$(
      sed -e 's/\\/\\\\/g' -e 's/[.^$+(){}|]/\\&/g' -e 's#\*#[^/]*#g' -e 's#?#[^/]#g' "$tmp/patterns" | tr '\n' '|' | sed 's/|$//'
    )"
    ;;
esac

# narrow_secret_candidates FILE: print the lines of FILE that can be secret names.
narrow_secret_candidates() {
  if [ -n "$prefilter_re" ]; then
    grep -E -e "(^|/)($prefilter_re)\$" < "$1" || true
  else
    cat "$1"
  fi
}

# -z: git C-quotes names holding a quote, backslash, TAB or a control byte otherwise. NUL becomes
# the line break and a newline inside a name becomes byte 0x01 (shown as "?" like other control
# bytes), so one tracked path is exactly one line. (find has no such mapping: a tracked secret
# whose name holds a newline can also show up as untracked fragments.)
dgit ls-files -z 2> /dev/null | tr '\n\000' '\001\n' > "$tmp/tracked_all" || true
narrow_secret_candidates "$tmp/tracked_all" | secret_names | sort -u > "$tmp/tracked"
find_secret_candidates > "$tmp/disk_all"
secret_names < "$tmp/disk_all" | sort -u > "$tmp/disk"
if [ -s "$tmp/tracked" ]; then
  grep -v -x -F -f "$tmp/tracked" "$tmp/disk" > "$tmp/untracked" || true
else
  cat "$tmp/disk" > "$tmp/untracked"
fi

n_tracked="$(wc -l < "$tmp/tracked" | tr -d ' ')"
n_untracked="$(wc -l < "$tmp/untracked" | tr -d ' ')"
truncated=no
if [ $((n_tracked + n_untracked)) -gt "$SECRET_CAP" ]; then
  truncated=yes
fi
head -n "$SECRET_CAP" "$tmp/tracked" | emit secret.tracked
room=$((SECRET_CAP - n_tracked))
if [ "$room" -gt 0 ]; then
  head -n "$room" "$tmp/untracked" | emit secret.untracked
fi
fact secret.truncated "$truncated"

# --- mode ----------------------------------------------------------------------------------------------------

mode=create
if grep -q '^F ' "$tmp/agents"; then
  mode=migrate
fi
if [ "$policy" = yes ]; then
  mode=migrate
fi
fact mode.suggested "$mode"
