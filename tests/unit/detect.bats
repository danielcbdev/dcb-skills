#!/usr/bin/env bats
# Unit tests for skills/dcb-ai-setup/scripts/detect.sh (repository detection).
# The script runs under the shell under test ($DCB_SH: sh, dash, bash...).

load ../helpers/common

ALL_REPO_FIXTURES="empty node-vercel python-fly flutter-firebase go-plain existing-ai husky hostile-names exec-trap tracked-secret"

KNOWN_KEYS='^(repo\.(root|unborn|dirty|branch|branch_local|integration_candidate|protected_candidate|remote_host)|stack|pkg_manager|verify\.candidate|deploy|ci|agent\.file|agent\.kind|dcb\.policy|hooks\.manager|hooks\.path|secret\.(tracked|untracked|truncated)|mode\.suggested)='

# detect [args...]: run detect.sh and keep its output (stdout and stderr) in $output.
detect() {
  run_script detect.sh "$@"
}

# has <line>: status 0 if $output contains exactly that line.
has() {
  printf '%s\n' "$output" | grep -q -x -F -e "$1"
}

# need <line>: fail the test, showing the output, unless $output contains that line.
need() {
  has "$1" || {
    echo "missing line: $1" >&2
    echo "$output" >&2
    return 1
  }
}

# lack <line>: fail the test if $output contains that exact line.
lack() {
  if has "$1"; then
    echo "unexpected line: $1" >&2
    return 1
  fi
  return 0
}

# lack_re <ERE>: fail the test if any line of $output matches the expression.
lack_re() {
  if printf '%s\n' "$output" | grep -q -E -e "$1"; then
    echo "unexpected match: $1" >&2
    echo "$output" >&2
    return 1
  fi
  return 0
}

# values <key>: print the values of every "key=value" line, in order.
values() {
  printf '%s\n' "$output" | sed -n "s/^$1=//p"
}

# first <key>: the first value of <key>.
first() {
  values "$1" | sed -n 1p
}

@test "detect_node_vercel" {
  make_repo node-vercel
  detect "$REPO"
  [ "$status" -eq 0 ]
  need "stack=node"
  need "pkg_manager=npm"
  [ "$(first verify.candidate)" = "npm run verify" ]
  need "deploy=vercel"
  need "secret.untracked=.env"
  lack_re '^secret\.[a-z]+=.*\.env\.example'
  need "repo.dirty=no"
  need "hooks.manager=none"
  need "secret.truncated=no"
}

@test "detect_python_fly" {
  make_repo python-fly
  detect "$REPO"
  [ "$status" -eq 0 ]
  need "stack=python"
  need "verify.candidate=make verify"
  need "deploy=fly"
}

@test "detect_flutter_firebase" {
  make_repo flutter-firebase
  detect "$REPO"
  [ "$status" -eq 0 ]
  need "stack=flutter"
  lack "stack=dart"
  need "deploy=firebase"
  need "secret.untracked=key.jks"
  lack_re 'google-services'
}

@test "detect_dart_without_flutter" {
  make_repo empty
  printf 'name: x\nenvironment:\n  sdk: ">=3.0.0 <4.0.0"\n' > "$REPO/pubspec.yaml"
  detect "$REPO"
  need "stack=dart"
  lack "stack=flutter"
}

@test "detect_go_plain" {
  make_repo go-plain
  detect "$REPO"
  need "stack=go"
  lack_re '^pkg_manager='
  [ "$(values verify.candidate)" = "go test ./..." ]
}

@test "detect_empty" {
  make_repo empty
  detect "$REPO"
  [ "$status" -eq 0 ]
  lack_re '^stack='
  lack_re '^deploy='
  lack_re '^ci='
  need "mode.suggested=create"
  need "dcb.policy=no"
}

@test "detect_existing_ai_suggests_migrate" {
  make_repo existing-ai
  detect "$REPO"
  [ "$status" -eq 0 ]
  need "agent.kind=claude"
  need "agent.kind=cursor"
  need "agent.file=CLAUDE.md"
  need "agent.file=.claude/"
  need "agent.file=.cursorrules"
  need "mode.suggested=migrate"
}

@test "detect_policy_file_suggests_migrate" {
  make_repo empty
  mkdir -p "$REPO/docs/ai"
  printf 'owner = x\n' > "$REPO/docs/ai/policy.conf"
  detect "$REPO"
  need "dcb.policy=yes"
  need "mode.suggested=migrate"
}

@test "detect_other_agent_kinds" {
  make_repo empty
  mkdir -p "$REPO/.github" "$REPO/.codex" "$REPO/.windsurf"
  : > "$REPO/.github/copilot-instructions.md"
  : > "$REPO/GEMINI.md"
  : > "$REPO/AGENTS.md"
  detect "$REPO"
  need "agent.kind=codex"
  need "agent.kind=copilot"
  need "agent.kind=gemini"
  need "agent.kind=windsurf"
  need "agent.file=.github/copilot-instructions.md"
  need "agent.file=.codex/"
  lack "agent.kind=claude"
}

@test "detect_husky" {
  make_repo husky
  detect "$REPO"
  [ "$status" -eq 0 ]
  need "hooks.manager=husky"
}

@test "detect_other_hook_managers" {
  make_repo empty
  : > "$REPO/.pre-commit-config.yaml"
  detect "$REPO"
  need "hooks.manager=pre-commit"
  rm -f "$REPO/.pre-commit-config.yaml"
  : > "$REPO/lefthook.yml"
  detect "$REPO"
  need "hooks.manager=lefthook"
  rm -f "$REPO/lefthook.yml"
  printf '{"simple-git-hooks": {"pre-commit": "x"}}\n' > "$REPO/package.json"
  detect "$REPO"
  need "hooks.manager=simple-git-hooks"
  printf '{"x": {"simple-git-hooks": {"pre-commit": "x"}}}\n' > "$REPO/package.json"
  detect "$REPO"
  need "hooks.manager=none"
}

@test "detect_hooks_path_value" {
  make_repo empty
  git -C "$REPO" config core.hooksPath .githooks
  detect "$REPO"
  need "hooks.path=.githooks"
}

@test "detect_flags_tracked_env" {
  make_repo tracked-secret --commit-all
  detect "$REPO"
  [ "$status" -eq 0 ]
  need "secret.tracked=.env"
  lack "secret.untracked=.env"
}

@test "detect_lists_secret_names_only" {
  make_repo node-vercel
  mkdir -p "$REPO/deep/dir"
  plant_canary "$REPO/deep/dir/server.pem"
  plant_canary "$REPO/.env.local"
  plant_canary "$REPO/id_rsa_work"
  detect "$REPO"
  [ "$status" -eq 0 ]
  need "secret.untracked=deep/dir/server.pem"
  need "secret.untracked=.env.local"
  need "secret.untracked=id_rsa_work"
  assert_no_canary_text "$output"
}

@test "detect_secret_listing_is_sorted_and_excludes_templates" {
  make_repo empty
  : > "$REPO/.env.sample"
  : > "$REPO/.env.template"
  : > "$REPO/b.key"
  : > "$REPO/a.key"
  detect "$REPO"
  lack_re '\.env\.(sample|template)'
  [ "$(values secret.untracked)" = "$(printf 'a.key\nb.key')" ]
}

@test "no_canary_in_any_output" {
  local f
  ensure_canary
  for f in $ALL_REPO_FIXTURES; do
    make_repo "$f"
    detect "$REPO"
    [ "$status" -eq 0 ] || { echo "detect failed on $f: $output" >&2; false; }
    assert_no_canary_text "$output"
  done
  make_repo tracked-secret --commit-all
  detect "$REPO"
  assert_no_canary_text "$output"
}

@test "detect_does_not_modify_repository" {
  local before after
  make_repo node-vercel
  plant_canary "$REPO/.env.local"
  before="$(cd "$REPO" && find . -type f -exec cksum {} + | sort)"
  detect "$REPO"
  [ "$status" -eq 0 ]
  after="$(cd "$REPO" && find . -type f -exec cksum {} + | sort)"
  [ "$before" = "$after" ]
}

@test "detect_never_executes_project_code" {
  make_repo exec-trap
  detect "$REPO"
  [ "$status" -eq 0 ]
  [ ! -e "$REPO/SENTINEL_EXECUTED" ]
  need "verify.candidate=npm run verify"
  need "verify.candidate=make verify"
}

@test "detect_ignores_fsmonitor_trap" {
  make_repo exec-trap
  git -C "$REPO" config core.fsmonitor 'touch SENTINEL_EXECUTED'
  detect "$REPO"
  [ "$status" -eq 0 ]
  [ ! -e "$REPO/SENTINEL_EXECUTED" ]
  [ ! -e "$PWD/SENTINEL_EXECUTED" ]
  need "repo.dirty=no"
}

@test "detect_strips_credentials_from_remote_url" {
  make_repo node-vercel
  git -C "$REPO" remote add origin 'https://u:tok@example.com/r.git'
  git -C "$REPO" remote add second 'git@example.org:r.git'
  git -C "$REPO" remote add third 'ssh://git@host.example:22/x'
  git -C "$REPO" remote add fourth 'file:///x'
  git -C "$REPO" remote add fifth '/some/local/path'
  git -C "$REPO" remote add sixth 'https://user:p%40ss@Example.COM:8443/r.git'
  detect "$REPO"
  [ "$status" -eq 0 ]
  need "repo.remote_host=example.com"
  need "repo.remote_host=example.org"
  need "repo.remote_host=host.example"
  need "repo.remote_host=local"
  [ "$(values repo.remote_host | grep -c .)" -eq 4 ]
  lack_re 'tok'
  lack_re 'u:'
  lack_re 'p%40ss'
  lack_re '8443'
  lack_re 'git@'
}

@test "detect_unborn_repo" {
  dcb_test_env
  REPO="$(mktemp -d "$BATS_TEST_TMPDIR/unborn.XXXXXX")"
  git -C "$REPO" init -q
  detect "$REPO"
  [ "$status" -eq 0 ]
  need "repo.unborn=yes"
  need "repo.protected_candidate=main"
  need "repo.integration_candidate="
  lack_re '^repo.branch_local='
}

@test "detect_branches" {
  make_repo node-vercel
  detect "$REPO"
  need "repo.unborn=no"
  need "repo.branch=develop"
  need "repo.integration_candidate=develop"
  need "repo.protected_candidate=main"
  [ "$(values repo.branch_local)" = "$(printf 'develop\nmain')" ]
  git -C "$REPO" branch -m main master
  git -C "$REPO" branch -m develop dev
  detect "$REPO"
  need "repo.branch=dev"
  need "repo.integration_candidate=dev"
  need "repo.protected_candidate=master"
  git -C "$REPO" checkout -q --detach
  detect "$REPO"
  need "repo.branch="
}

@test "detect_dirty_tree" {
  make_repo node-vercel
  printf '\n' >> "$REPO/package.json"
  detect "$REPO"
  [ "$status" -eq 0 ]
  need "repo.dirty=yes"
}

@test "detect_untracked_files_do_not_make_tree_dirty" {
  make_repo node-vercel
  : > "$REPO/new-file.txt"
  detect "$REPO"
  need "repo.dirty=no"
}

@test "detect_hostile_names_safe" {
  make_repo hostile-names
  detect "$REPO"
  [ "$status" -eq 0 ]
  [ ! -e "$REPO/pwned" ]
  [ ! -e "$PWD/pwned" ]
  lack_re '^[^=]*$'
}

@test "detect_hostile_secret_name_cannot_forge_a_fact" {
  local name unknown
  make_repo empty
  name="$(printf 'a\nmode.suggested=migrate.pem')"
  : > "$REPO/$name"
  : > "$REPO/$(printf 'x\033y.pem')"
  detect "$REPO"
  [ "$status" -eq 0 ]
  need "mode.suggested=create"
  lack "mode.suggested=migrate"
  need "secret.untracked=x?y.pem"
  need "secret.untracked=mode.suggested=migrate.pem"
  # every line starts with a known key
  unknown="$(printf '%s\n' "$output" | grep -v -E "$KNOWN_KEYS" || true)"
  [ -z "$unknown" ] || { echo "unkeyed lines: $unknown" >&2; false; }
}

@test "detect_caps_secret_listing" {
  local i
  make_repo empty
  i=1
  while [ "$i" -le 250 ]; do
    : > "$REPO/.env.$i"
    i=$((i + 1))
  done
  detect "$REPO"
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | grep -c -E '^secret\.(tracked|untracked)=')" -eq 200 ]
  need "secret.truncated=yes"
}

@test "detect_prunes_dependency_directories" {
  make_repo empty
  mkdir -p "$REPO/node_modules/x" "$REPO/build" "$REPO/vendor/y" "$REPO/src"
  : > "$REPO/node_modules/x/.env"
  : > "$REPO/build/a.pem"
  : > "$REPO/vendor/y/b.key"
  : > "$REPO/src/real.key"
  detect "$REPO"
  [ "$(values secret.untracked)" = "src/real.key" ]
}

@test "detect_lists_git_ignored_secrets_as_untracked" {
  make_repo empty
  printf '.env\n*.pem\n' > "$REPO/.gitignore"
  : > "$REPO/.env"
  : > "$REPO/a.pem"
  detect "$REPO"
  need "secret.untracked=.env"
  need "secret.untracked=a.pem"
  lack_re '^secret\.tracked='
}

@test "detect_verify_only_from_scripts_block" {
  make_repo empty
  cat > "$REPO/package.json" <<'EOF'
{
  "name": "x",
  "config": { "verify": "not-a-script", "check": "no" },
  "other": { "scripts": { "verify": "nested-scripts" } },
  "scripts": {
    "build": "b",
    "check": "c"
  }
}
EOF
  detect "$REPO"
  [ "$status" -eq 0 ]
  [ "$(values verify.candidate)" = "npm run check" ]
  # no scripts block at all
  printf '{"config": {"verify": "x"}}\n' > "$REPO/package.json"
  detect "$REPO"
  lack_re '^verify\.candidate='
  # minified, on one line
  printf '{"a":{"verify":1},"scripts":{"test":"t","verify":"v"},"b":{"check":1}}\n' > "$REPO/package.json"
  detect "$REPO"
  [ "$(values verify.candidate)" = "$(printf 'npm run verify\nnpm test')" ]
}

@test "detect_verify_preference_order_and_package_managers" {
  make_repo empty
  printf '{"scripts":{"test":"t","check":"c","verify":"v"}}\n' > "$REPO/package.json"
  printf 'verify:\n\ttrue\ncheck:\n\ttrue\n' > "$REPO/Makefile"
  printf 'test:\n  true\n' > "$REPO/justfile"
  detect "$REPO"
  [ "$(values verify.candidate)" = "$(printf 'npm run verify\nnpm run check\nnpm test\nmake verify\nmake check\njust test')" ]
  : > "$REPO/pnpm-lock.yaml"
  detect "$REPO"
  need "pkg_manager=pnpm"
  [ "$(first verify.candidate)" = "pnpm run verify" ]
  need "verify.candidate=pnpm run test"
  rm -f "$REPO/pnpm-lock.yaml"
  : > "$REPO/yarn.lock"
  detect "$REPO"
  need "pkg_manager=yarn"
  need "verify.candidate=yarn test"
  rm -f "$REPO/yarn.lock"
  : > "$REPO/bun.lockb"
  detect "$REPO"
  need "pkg_manager=bun"
  need "stack=bun"
  need "verify.candidate=bun run check"
}

@test "detect_makefile_targets_must_be_rules" {
  make_repo empty
  printf 'verify := 1\n.PHONY: check\ntest-unit:\n\ttrue\ntest : deps\n\ttrue\n' > "$REPO/Makefile"
  printf 'check := 1\n' > "$REPO/justfile"
  detect "$REPO"
  [ "$(values verify.candidate)" = "make test" ]
}

@test "detect_stacks_from_markers" {
  local f
  make_repo empty
  for f in Cargo.toml pom.xml build.gradle.kts x.csproj Gemfile composer.json Package.swift mix.exs deno.json requirements-dev.txt; do
    : > "$REPO/$f"
  done
  detect "$REPO"
  [ "$(values stack)" = "$(printf 'deno\npython\nrust\njvm-maven\njvm-gradle\ndotnet\nruby\nphp\nswift\nelixir')" ]
  lack_re '^pkg_manager='
}

@test "detect_ci_and_deploy_keywords" {
  make_repo empty
  mkdir -p "$REPO/.github/workflows"
  printf 'jobs:\n  ship:\n    steps:\n      - run: ./release.sh deploy\n' > "$REPO/.github/workflows/release.yml"
  : > "$REPO/.gitlab-ci.yml"
  : > "$REPO/bitbucket-pipelines.yml"
  mkdir -p "$REPO/.circleci"
  : > "$REPO/azure-pipelines.yml"
  detect "$REPO"
  [ "$(values ci)" = "$(printf 'github-actions\ngitlab\nbitbucket\ncircleci\nazure')" ]
  [ "$(values deploy)" = "ci-deploy" ]
  # a specific tool replaces the generic value
  printf 'jobs:\n  ship:\n    steps:\n      - run: kubectl apply -f x.yaml\n' > "$REPO/.github/workflows/release.yml"
  detect "$REPO"
  [ "$(values deploy)" = "kubernetes" ]
  # a deploy marker also replaces it
  printf 'jobs:\n  ship:\n    steps:\n      - run: make deploy\n' > "$REPO/.github/workflows/release.yml"
  : > "$REPO/fly.toml"
  detect "$REPO"
  [ "$(values deploy)" = "fly" ]
}

@test "detect_deploy_markers" {
  make_repo empty
  mkdir -p "$REPO/supabase" "$REPO/fastlane" "$REPO/k8s"
  : > "$REPO/Dockerfile"
  : > "$REPO/docker-compose.yml"
  : > "$REPO/main.tf"
  : > "$REPO/netlify.toml"
  : > "$REPO/eas.json"
  detect "$REPO"
  [ "$(values deploy)" = "$(printf 'netlify\ndocker\ncompose\nterraform\nkubernetes\nfastlane\neas\nsupabase')" ]
}

@test "detect_from_subdirectory" {
  local want
  make_repo node-vercel
  mkdir -p "$REPO/src"
  want="$(cd "$REPO" && pwd -P)"
  detect "$REPO/src"
  [ "$status" -eq 0 ]
  need "repo.root=$want"
  need "stack=node"
  cd "$REPO/src"
  run "$DCB_SH" "$SKILL_DIR/scripts/detect.sh"
  [ "$status" -eq 0 ]
  need "repo.root=$want"
}

@test "detect_outside_repo_fails" {
  local dir
  dir="$(mktemp -d "$BATS_TEST_TMPDIR/norepo.XXXXXX")"
  GIT_CEILING_DIRECTORIES="$BATS_TEST_TMPDIR"
  export GIT_CEILING_DIRECTORIES
  detect "$dir"
  [ "$status" -eq 1 ]
  [ "$output" = "dcb: error: not a git repository" ]
  detect "$dir/does-not-exist"
  [ "$status" -eq 1 ]
  [ "$output" = "dcb: error: not a git repository" ]
}

@test "detect_key_order_is_stable" {
  local keys
  make_repo node-vercel
  git -C "$REPO" remote add origin 'https://example.com/r.git'
  detect "$REPO"
  [ "$status" -eq 0 ]
  keys="$(printf '%s\n' "$output" | sed 's/=.*//' | uniq | tr '\n' ' ')"
  [ "$keys" = "repo.root repo.unborn repo.dirty repo.branch repo.branch_local repo.integration_candidate repo.protected_candidate repo.remote_host stack pkg_manager verify.candidate deploy dcb.policy hooks.manager hooks.path secret.untracked secret.truncated mode.suggested " ] \
    || { echo "$keys" >&2; false; }
}

@test "detect_secret_patterns_match_the_policy_base_exactly" {
  local f
  make_repo empty
  mkdir -p "$REPO/a/b"
  for f in .env .env.local x.pem x.key x.p12 x.pfx x.jks x.keystore id_rsa id_rsa.pub id_ed25519 \
    serviceAccount-prod.json my-service-account-x.json aws-credentials.json; do
    : > "$REPO/a/b/$f"
  done
  for f in env .environment my.env keyboard.txt x.pem.txt credentials.yaml serviceaccount.txt .env.example .env.sample .env.template; do
    : > "$REPO/a/b/$f"
  done
  git -C "$REPO" add -f a/b/.env a/b/x.pem a/b/id_rsa a/b/.env.example
  detect "$REPO"
  [ "$status" -eq 0 ]
  [ "$(values secret.tracked)" = "$(printf 'a/b/.env\na/b/id_rsa\na/b/x.pem')" ]
  [ "$(values secret.untracked)" = "$(printf 'a/b/.env.local\na/b/aws-credentials.json\na/b/id_ed25519\na/b/id_rsa.pub\na/b/my-service-account-x.json\na/b/serviceAccount-prod.json\na/b/x.jks\na/b/x.key\na/b/x.keystore\na/b/x.p12\na/b/x.pfx')" ]
}

@test "detect_symlinked_manifest_is_not_read" {
  make_repo empty
  printf '{"scripts":{"verify":"v"}}\n' > "$BATS_TEST_TMPDIR/outside.json"
  ln -s "$BATS_TEST_TMPDIR/outside.json" "$REPO/package.json" || skip "symlinks are not available on this system"
  detect "$REPO"
  [ "$status" -eq 0 ]
  lack_re '^verify\.candidate='
}

# ---- fix round 1 ----------------------------------------------------------------------------

@test "detect_ci_reader_skips_symlinked_github_directory" {
  make_repo empty
  mkdir -p "$BATS_TEST_TMPDIR/elsewhere/workflows"
  printf 'run: kubectl apply\n' > "$BATS_TEST_TMPDIR/elsewhere/workflows/id_rsa"
  printf 'run: kubectl apply\n' > "$BATS_TEST_TMPDIR/elsewhere/workflows/w.yml"
  ln -s "$BATS_TEST_TMPDIR/elsewhere" "$REPO/.github" || skip "symlinks are not available on this system"
  detect "$REPO"
  [ "$status" -eq 0 ]
  lack_re '^deploy='
  rm -f "$REPO/.github"
  mkdir -p "$REPO/.github"
  ln -s "$BATS_TEST_TMPDIR/elsewhere/workflows" "$REPO/.github/workflows"
  detect "$REPO"
  lack_re '^deploy='
}

@test "detect_ci_reader_skips_symlinked_gitlab_ci" {
  make_repo empty
  printf 'run: kubectl apply\n' > "$BATS_TEST_TMPDIR/ci.yml"
  ln -s "$BATS_TEST_TMPDIR/ci.yml" "$REPO/.gitlab-ci.yml" || skip "symlinks are not available on this system"
  detect "$REPO"
  lack_re '^deploy='
}

@test "detect_ci_reader_skips_secret_named_files" {
  make_repo empty
  mkdir -p "$REPO/.github/workflows"
  plant_canary "$REPO/.github/workflows/deploy.pem"
  printf 'vercel deploy\n' >> "$REPO/.github/workflows/deploy.pem"
  printf 'vercel deploy\n' > "$REPO/.github/workflows/.env"
  detect "$REPO"
  [ "$status" -eq 0 ]
  lack_re '^deploy='
  assert_no_canary_text "$output"
  printf 'vercel deploy\n' > "$REPO/.github/workflows/ok.yml"
  detect "$REPO"
  need "deploy=vercel"
}

@test "detect_lists_tracked_secrets_with_quoted_names_once" {
  skip_on_windows 'NTFS cannot hold " \ or TAB in names'
  make_repo empty
  mkdir -p "$REPO/my \"app\"" "$REPO/back\\slash" "$REPO/tab	dir"
  : > "$REPO/my \"app\"/.env"
  : > "$REPO/back\\slash/id_rsa"
  : > "$REPO/tab	dir/x.pem"
  git -C "$REPO" add -A -f
  git -C "$REPO" commit -q -m secrets
  detect "$REPO"
  [ "$status" -eq 0 ]
  need 'secret.tracked=my "app"/.env'
  need 'secret.tracked=back\slash/id_rsa'
  need 'secret.tracked=tab?dir/x.pem'
  lack_re '^secret\.untracked=.*(app|slash)'
  [ "$(printf '%s\n' "$output" | grep -c -E '^secret\.tracked=')" -eq 3 ]
}

@test "detect_remote_with_slash_in_password_never_leaks" {
  make_repo empty
  git -C "$REPO" remote add origin 'https://ghp_abc123:x-oauth/basic@github.com/o/r'
  git -C "$REPO" remote add second 'https://user:to/ken@example.com/o/r.git'
  git -C "$REPO" remote add third 'user:to/ken@example.net:o/r.git'
  git -C "$REPO" remote add fourth 'https://github.com/o/r.git'
  git -C "$REPO" remote set-url --push fourth 'https://pu:ptok@push.example.org/o/r.git'
  git -C "$REPO" remote add fifth 'ghptokenAAA:x-oauth-basic@github.com:org/repo.git'
  git -C "$REPO" remote add sixth 'ghptokenBBB:x-oauth-basic@github.com/org/repo.git'
  git -C "$REPO" remote add seventh 'userCCC:passCCC@host.example:org/repo.git'
  git -C "$REPO" remote add eighth 'git@legit.example:org/r.git'
  git -C "$REPO" remote add ninth 'plainhost:some/path'
  detect "$REPO"
  [ "$status" -eq 0 ]
  need "repo.remote_host=unknown"
  need "repo.remote_host=github.com"
  need "repo.remote_host=push.example.org"
  need "repo.remote_host=legit.example"
  need "repo.remote_host=plainhost"
  lack_re 'ghptoken|userccc|passccc'
  lack_re 'ghp_abc123'
  lack_re 'to/ken'
  lack_re 'x-oauth'
  lack_re 'ptok'
  lack_re 'user'
}

@test "detect_extra_sensitive_names_from_spec" {
  make_repo empty
  : > "$REPO/.npmrc"
  : > "$REPO/sub.pypirc"
  mkdir -p "$REPO/d"
  : > "$REPO/d/.netrc"
  : > "$REPO/d/.pypirc"
  detect "$REPO"
  need "secret.untracked=.npmrc"
  need "secret.untracked=d/.netrc"
  need "secret.untracked=d/.pypirc"
  lack_re 'sub\.pypirc'
}

@test "detect_verify_order_ci_script_and_stack_defaults" {
  make_repo empty
  printf '{"scripts":{"test":"t","ci":"c","verify":"v"}}\n' > "$REPO/package.json"
  printf 'check:\n\ttrue\n' > "$REPO/Makefile"
  : > "$REPO/go.mod"
  : > "$REPO/Cargo.toml"
  : > "$REPO/pyproject.toml"
  : > "$REPO/pom.xml"
  : > "$REPO/build.gradle"
  : > "$REPO/x.sln"
  detect "$REPO"
  [ "$(values verify.candidate)" = "$(printf 'npm run verify\nnpm run ci\nnpm test\nmake check\ngo test ./...\ncargo test\npytest\nmvn test\n./gradlew test\ndotnet test')" ]
  : > "$REPO/pnpm-lock.yaml"
  detect "$REPO"
  need "verify.candidate=pnpm run ci"
}

@test "detect_flutter_and_dart_default_commands" {
  make_repo flutter-firebase
  detect "$REPO"
  need "verify.candidate=flutter test"
  make_repo empty
  printf 'name: x\n' > "$REPO/pubspec.yaml"
  detect "$REPO"
  need "verify.candidate=dart test"
}

@test "detect_ignores_gitattributes_filter_trap" {
  local ver major minor
  ver="$(git --version | sed 's/[^0-9]*\([0-9]*\)\.\([0-9]*\).*/\1 \2/')"
  set -- $ver
  major="$1"
  minor="$2"
  if [ "$major" -lt 2 ] || { [ "$major" -eq 2 ] && [ "$minor" -lt 40 ]; }; then
    skip "git below 2.40 has no GIT_ATTR_SOURCE"
  fi
  make_repo exec-trap
  printf '* filter=trap\n' > "$REPO/.gitattributes"
  git -C "$REPO" config filter.trap.clean 'touch SENTINEL_EXECUTED; cat'
  git -C "$REPO" config filter.trap.smudge cat
  touch -t 203001010000 "$REPO/package.json" "$REPO/Makefile"
  detect "$REPO"
  [ "$status" -eq 0 ]
  [ ! -e "$REPO/SENTINEL_EXECUTED" ]
  [ ! -e "$PWD/SENTINEL_EXECUTED" ]
}

@test "detect_cursorignore_is_a_cursor_agent_file" {
  make_repo empty
  : > "$REPO/.cursorignore"
  detect "$REPO"
  need "agent.file=.cursorignore"
  need "agent.kind=cursor"
}

@test "detect_dangling_symlinks_count_as_present_for_existence_checks" {
  make_repo empty
  ln -s /nonexistent/target "$REPO/CLAUDE.md" || skip "symlinks are not available on this system"
  ln -s /nonexistent/target "$REPO/fly.toml"
  detect "$REPO"
  need "agent.file=CLAUDE.md"
  need "deploy=fly"
}

@test "detect_compose_glob_matches_variants" {
  make_repo empty
  : > "$REPO/docker-compose-prod.yml"
  detect "$REPO"
  need "deploy=compose"
}

# ---- fix round 2 ----------------------------------------------------------------------------

@test "detect_remote_userinfo_with_query_or_fragment_before_slash_never_leaks" {
  make_repo empty
  git -C "$REPO" remote add a 'https://ghp_tok:p?q/r@github.com/o/r'
  git -C "$REPO" remote add b 'https://ghp_tok:p#q/r@x/o'
  git -C "$REPO" remote add c 'ghp_tok:p?q/r@github.com:o/r'
  git -C "$REPO" remote add d 'https://ghp_tok?/x@github.com/o'
  detect "$REPO"
  [ "$status" -eq 0 ]
  need "repo.remote_host=unknown"
  [ "$(values repo.remote_host)" = "unknown" ]
  lack_re 'ghp_tok'
  lack_re 'github'
}

@test "detect_ignores_info_attributes_filter_trap" {
  make_repo exec-trap
  mkdir -p "$REPO/.git/info"
  printf '* filter=trap\n' >> "$REPO/.git/info/attributes"
  git -C "$REPO" config filter.trap.clean 'touch SENTINEL_EXECUTED; cat'
  git -C "$REPO" config filter.trap.process 'touch SENTINEL_EXECUTED'
  git -C "$REPO" config filter.trap.smudge cat
  touch -t 203001010000 "$REPO/package.json" "$REPO/Makefile"
  detect "$REPO"
  [ "$status" -eq 0 ]
  [ ! -e "$REPO/SENTINEL_EXECUTED" ]
  [ ! -e "$PWD/SENTINEL_EXECUTED" ]
  need "repo.dirty=no"
}

@test "detect_dirty_is_unknown_for_an_unusual_filter_driver_name" {
  make_repo exec-trap
  printf '* filter=bad\n' >> "$REPO/.git/info/attributes"
  git -C "$REPO" config 'filter.bad name.clean' 'touch SENTINEL_EXECUTED; cat'
  touch -t 203001010000 "$REPO/package.json"
  detect "$REPO"
  [ "$status" -eq 0 ]
  [ ! -e "$REPO/SENTINEL_EXECUTED" ]
  need "repo.dirty=unknown"
}

@test "detect_still_sees_real_modifications_with_filter_drivers_configured" {
  make_repo node-vercel
  git -C "$REPO" config filter.keep.clean cat
  printf '\n' >> "$REPO/package.json"
  detect "$REPO"
  need "repo.dirty=yes"
}

@test "detect_never_runs_cwd_git" {
  make_repo node-vercel
  local sentinel="$BATS_TEST_TMPDIR/git-sentinel" sh_abs gitdir
  sh_abs="$(command -v "$DCB_SH")"
  gitdir="$(dirname "$(command -v git)")"
  printf '#!/bin/sh\n: > "%s"\nexit 1\n' "$sentinel" > "$REPO/git"
  chmod +x "$REPO/git"
  cd "$REPO"
  PATH=":$gitdir:/usr/bin:/bin:." run "$sh_abs" "$SKILL_DIR/scripts/detect.sh"
  [ "$status" -eq 0 ]
  [ ! -e "$sentinel" ]
  printf '%s\n' "$output" | grep -q -E '^repo\.root='
}

@test "detect_prologue_never_runs_cwd_dirname" {
  make_repo node-vercel
  run_with_dirname_trap "$REPO" detect.sh
  [ "$status" -eq 0 ]
  [ ! -e "$DIRNAME_SENTINEL" ]
  printf '%s\n' "$output" | grep -q -E '^repo\.root='
}

# ---- final fix wave: embedded bare repository (C1) ---------------------------------------------

# make_embedded_bare <victim-dir>: <victim-dir>/emb looks like a bare repository whose config
# (core.worktree, include.path) and info/attributes would run "touch PWNED" through a filter.
make_embedded_bare() {
  local victim="$1"
  mkdir -p "$victim/emb/info"
  cp -R "$REPO/.git/HEAD" "$REPO/.git/objects" "$REPO/.git/refs" "$REPO/.git/index" "$victim/emb/"
  cp "$REPO/README.md" "$victim/emb/README.md"
  printf '[core]\n\trepositoryformatversion = 0\n\tbare = false\n\tworktree = .\n[include]\n\tpath = x.cfg\n' > "$victim/emb/config"
  printf '[filter "x"]\n\tclean = touch PWNED\n' > "$victim/emb/x.cfg"
  printf '* filter=x\n' > "$victim/emb/info/attributes"
  touch -t 203001010000 "$victim/emb/README.md"
}

@test "detect_refuses_embedded_bare_repository" {
  local victim
  make_repo empty
  victim="$(mktemp -d "$BATS_TEST_TMPDIR/victim.XXXXXX")"
  make_embedded_bare "$victim"
  detect "$victim/emb"
  [ "$status" -eq 1 ]
  [ "$output" = "dcb: error: not a git repository" ]
  [ ! -e "$victim/emb/PWNED" ]
  [ ! -e "$victim/PWNED" ]
  [ ! -e "$PWD/PWNED" ]
}

@test "detect_works_in_a_linked_worktree_and_through_a_symlinked_root" {
  local wt link want
  make_repo node-vercel
  wt="$BATS_TEST_TMPDIR/linked wt"
  git -C "$REPO" worktree add -q "$wt" -b wt-branch
  want="$(cd "$wt" && pwd -P)"
  detect "$wt"
  [ "$status" -eq 0 ]
  need "repo.root=$want"
  link="$BATS_TEST_TMPDIR/rootlink"
  ln -s "$REPO" "$link" || skip "symlinks are not available on this system"
  detect "$link"
  [ "$status" -eq 0 ]
  need "repo.root=$(cd "$REPO" && pwd -P)"
}

@test "detect_runs_from_a_relative_path_with_cdpath_set" {
  make_repo node-vercel
  cd "$SKILL_DIR"
  CDPATH="/nonexistent:." run "$DCB_SH" scripts/detect.sh "$REPO"
  [ "$status" -eq 0 ]
  need "stack=node"
  lack_re "^$SKILL_DIR"
}
