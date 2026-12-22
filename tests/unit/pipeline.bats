#!/usr/bin/env bats

load ../helpers/common

# Check both streams before consuming them or showing a command failure.
pipeline_step_expect() {
  local expected="$1" phase="$2" script="$3" stream rc=0
  shift 3
  "$DCB_SH" "$SKILL_DIR/scripts/$script" "$@" > "$scratch/$phase.out" 2> "$scratch/$phase.err" || rc=$?
  # No script wrote the global git configuration (the tests point it at an empty file). Read it
  # here, before assert_no_canary runs dcb_test_env, which empties the file again.
  if [ ! -f "$GIT_CONFIG_GLOBAL" ] || [ -s "$GIT_CONFIG_GLOBAL" ]; then
    printf '%s changed the global git configuration\n' "$phase" >&2
    return 1
  fi
  for stream in out err; do
    assert_no_canary "$scratch/$phase.$stream" || return 1
    assert_no_canary_text "$(cat "$scratch/$phase.$stream")" || return 1
  done
  if [ "$rc" -ne "$expected" ]; then
    printf '%s exited %s (expected %s)\n' "$phase" "$rc" "$expected" >&2
    cat "$scratch/$phase.out" "$scratch/$phase.err" >&2
    return 1
  fi
}

pipeline_step() {
  pipeline_step_expect 0 "$@"
}

detection_values() {
  awk -v key="$1=" 'index($0, key) == 1 { print substr($0, length(key) + 1) }' "$scratch/detect.out"
}

write_answers() {
  local verify deploy
  verify="$(detection_values verify.candidate | sed -n '1p')"
  deploy="$(detection_values deploy)"
  printf '%s\n' \
    'language=en' 'owner=Maintainer' 'team=solo' 'mode=maintenance' \
    "integration_branch=$integration" "protected_branch=$protected" \
    "git_hooks=$hooks" 'agent=claude' 'agent=codex' 'agent=cursor'
  if [ -n "$verify" ]; then printf 'verify=%s\n' "$verify"; fi
  if [ -n "$deploy" ]; then printf 'production=%s\n' "$deploy"; fi
}

resolve_existing_ai() {
  local settings=.claude/settings.json
  cmp "$staging/.orig/$settings" "$scratch/settings.before"
  cmp "$staging/.orig/CLAUDE.md" "$scratch/claude.before"

  # For the fixed fixture, carry its sole deny and allow into the generated
  # permissions object. The generated settings supply all other entries.
  grep -Fxq '      "Bash(curl:*)"' "$scratch/settings.before"
  grep -Fxq '      "Bash(npm test:*)"' "$scratch/settings.before"
  awk '
    /^    "deny": \[$/ {
      print "    \"allow\": [\"Bash(npm test:*)\"],"
      print
      print "      \"Bash(curl:*)\","
      next
    }
    { print }
  ' "$REPO/$settings.dcb-new" > "$REPO/$settings"
  grep -Fq '"Bash(curl:*)"' "$REPO/$settings"
  grep -Fq '"Bash(npm test:*)"' "$REPO/$settings"
  grep -Fq '"Bash(git push --force' "$REPO/$settings"

  # Carry the original test guidance into the reviewed protocol README.
  # Leave the old deployment permission in the migration baseline.
  mv "$REPO/CLAUDE.md.dcb-new" "$REPO/CLAUDE.md"
  {
    printf '\n## Existing project guidance\n\n'
    grep -Fx 'Run the tests before every commit.' "$scratch/claude.before"
  } >> "$REPO/docs/ai/README.md"
  rm "$REPO/$settings.dcb-new"
}

check_hooks() {
  local hook
  cmp "$scratch/hookspath.before" "$staging/.orig/.hookspath"
  if [ "$manager" = husky ]; then
    [ ! -e "$staging/.githooks" ]
    [ ! -e "$REPO/.githooks" ]
    [ ! -e "$staging/.orig/.hooks-enabled" ]
    cmp "$scratch/husky.before" "$REPO/.husky/pre-commit"
    [ "$(git config --get core.hooksPath)" = .husky ]
    [ "$(git config --local --get core.hooksPath)" = .husky ]
    grep -Fxq 'skip githooks disabled' "$scratch/stage.err"
  else
    [ -f "$staging/.orig/.hooks-enabled" ]
    [ ! -s "$staging/.orig/.hooks-enabled" ]
    [ "$(git config --get core.hooksPath)" = .githooks ]
    [ "$(git config --local --get core.hooksPath)" = .githooks ]
    for hook in pre-commit pre-merge-commit pre-push; do
      [ -x "$REPO/.githooks/$hook" ]
    done
  fi
}

pipeline() {
  local fixture="$1" expected_stack="$2" expected_verify="$3" expected_deploy="$4"
  local expected_mode="${5:-create}" expected_manager="${6:-none}"
  local scratch integration protected manager hooks=yes staging integration_base protected_base
  local expected_dirty=no branch=chore/dcb-ai-setup action path mode message head rel
  local -a exceptions=() branch_options=() targets=()

  make_fake_home fake-home
  make_repo "$fixture"
  cd "$REPO" || return 1
  scratch="$BATS_TEST_TMPDIR/pipeline evidence"
  TMPDIR="$BATS_TEST_TMPDIR/external tmp"
  export TMPDIR LC_ALL=C GIT_OPTIONAL_LOCKS=0
  mkdir "$scratch" "$TMPDIR"
  cp -R "$HOME" "$scratch/home.before"
  cp -R "$APPDATA" "$scratch/appdata.before"

  # Develop and main start from distinct commits with the same tree.
  git commit --quiet --allow-empty -m 'Integration baseline'
  git switch --quiet main
  if [ "$expected_manager" = husky ]; then
    git config --local core.hooksPath .husky
    cp .husky/pre-commit "$scratch/husky.before"
    mkdir "$scratch/bin"
    cat > "$scratch/bin/npm" <<'EOF'
#!/bin/sh
[ "$#" -eq 1 ] && [ "$1" = test ] || exit 1
printf '%s\n' 'Fixture Husky hook ran'
EOF
    chmod +x "$scratch/bin/npm"
    export PATH="$scratch/bin:$PATH"
  fi
  : > "$scratch/hookspath.before"
  if [ "$expected_manager" = husky ]; then
    git config --get core.hooksPath > "$scratch/hookspath.before"
  fi
  if [ "$expected_mode" = migrate ]; then
    expected_dirty=yes
    printf '\nLocal notes in progress.\n' >> .cursorrules
    printf 'User-staged content.\n' > user-staged.txt
    git add -- user-staged.txt
    printf 'User-untracked content.\n' > user-untracked.txt
    for path in .cursorrules user-staged.txt user-untracked.txt; do
      cp "$path" "$scratch/$path.before"
    done
    cp CLAUDE.md "$scratch/claude.before"
    cp .claude/settings.json "$scratch/settings.before"
  fi
  cp .git/config "$scratch/config.before"
  git status --porcelain=v1 --untracked-files=all > "$scratch/status.before"
  git diff --cached --binary > "$scratch/index.before"

  pipeline_step detect detect.sh "$REPO"
  [ "$(detection_values repo.branch)" = main ]
  [ "$(detection_values repo.dirty)" = "$expected_dirty" ]
  [ "$(detection_values stack)" = "$expected_stack" ]
  [ "$(detection_values verify.candidate | sed -n '1p')" = "$expected_verify" ]
  [ "$(detection_values deploy)" = "$expected_deploy" ]
  [ "$(detection_values mode.suggested)" = "$expected_mode" ]
  integration="$(detection_values repo.integration_candidate)"
  protected="$(detection_values repo.protected_candidate)"
  manager="$(detection_values hooks.manager)"
  [ "$integration" = develop ]
  [ "$protected" = main ]
  [ "$manager" = "$expected_manager" ]
  integration_base="$(git rev-parse "refs/heads/$integration")"
  protected_base="$(git rev-parse "refs/heads/$protected")"
  [ "$integration_base" != "$protected_base" ]
  if [ "$manager" != none ]; then hooks=no; fi

  write_answers > "$scratch/answers"
  pipeline_step policy policy-write.sh "$scratch/policy.conf" < "$scratch/answers"
  pipeline_step stage stage.sh "$scratch/policy.conf" --hooks-manager "$manager"
  staging="$(cat "$scratch/stage.out")"
  printf '%s\n' "$staging" > "$scratch/stage-path.expected"
  cmp "$scratch/stage-path.expected" "$scratch/stage.out"
  case "$staging" in "$(cd "$TMPDIR" && pwd -P)"/dcb.*) ;; *) false ;; esac
  [ -d "$staging" ]
  awk 'NF != 3 || $1 !~ /^(gap|skip)$/ || $2 !~ /^[a-z0-9-]+$/ || $3 !~ /^[a-z0-9-]+$/ {
    exit 1
  }' "$scratch/stage.err"
  pipeline_step plan apply.sh --plan "$staging" "$REPO"
  [ ! -e docs/ai/policy.conf ]
  [ "$(git symbolic-ref --short HEAD)" = "$protected" ]
  git status --porcelain=v1 --untracked-files=all > "$scratch/status.planned"
  cmp "$scratch/status.before" "$scratch/status.planned"
  cmp "$scratch/config.before" .git/config

  # The fixture approves the reviewed plan and hook choice at this point.
  if [ "$expected_dirty" = yes ]; then branch_options=(--allow-dirty "$staging"); fi
  pipeline_step branch branch.sh --policy "$scratch/policy.conf" "$REPO" "$branch" "${branch_options[@]}"
  [ "$(cat "$scratch/branch.out")" = "branch $branch from $integration@$(git rev-parse --short "$integration_base")" ]
  [ "$(git rev-parse HEAD)" = "$integration_base" ]
  if [ "$hooks" = yes ]; then
    pipeline_step apply apply.sh "$staging" "$REPO" --enable-hooks
  else
    pipeline_step apply apply.sh "$staging" "$REPO"
  fi
  cmp "$scratch/plan.out" "$staging/.dcb-applied"
  awk '
    $1 == "create" { print "created " $2; next }
    $1 == "block" { print "block-updated " $2; next }
    $1 == "merge" || $1 == "migrate" { print "proposed " $2 ".dcb-new"; next }
    $1 == "keep" { print "kept " $2; next }
    $1 == "unchanged" { print; next }
    { exit 1 }
  ' "$scratch/plan.out" > "$scratch/apply.expected"
  if [ "$hooks" = yes ]; then printf '%s\n' 'hooks-enabled .githooks' >> "$scratch/apply.expected"; fi
  cmp "$scratch/apply.expected" "$scratch/apply.out"
  if [ "$expected_mode" = migrate ]; then
    grep -Fxq 'merge .claude/settings.json' "$scratch/plan.out"
    grep -Fxq 'migrate CLAUDE.md' "$scratch/plan.out"
    resolve_existing_ai
  fi

  while read -r action path; do
    case "$action" in
      created | block-updated) targets+=("$path") ;;
      proposed)
        [ ! -e "$REPO/$path" ]
        targets+=("${path%.dcb-new}")
        ;;
      unchanged | kept | hooks-enabled) ;;
      *) false ;;
    esac
  done < "$scratch/apply.out"

  check_hooks
  cmp "$scratch/policy.conf" "$REPO/docs/ai/policy.conf"
  for path in AGENTS.md CLAUDE.md docs/ai/README.md docs/ai/STATUS.md .gitattributes \
    .claude/settings.json .codex/config.toml .codex/rules/dcb.rules .cursorignore .cursor/hooks.json; do
    [ -f "$REPO/$path" ]
  done
  [ -x "$REPO/docs/ai/hooks/session-start.sh" ]
  assert_no_canary "$staging"
  pipeline_step verify verify.sh "$REPO" "$staging"
  awk '
    BEGIN {
      split("policy expected_files no_leftovers generated_present nothing_removed no_new_permissions posture_not_weaker hookspath lf_only agents_md_size json_valid inside_root", items)
    }
    NR == 11 && $1 == "warn" && $2 == "json_unvalidated" && NF >= 3 { next }
    $1 != "ok" && $1 != "warn" { exit 1 }
    $2 != items[NR] || NF < 3 { exit 1 }
    END { if (NR != 12) exit 1 }
  ' "$scratch/verify.out"

  message="chore(ai): configure AI agent layer (dcb-ai-setup@$(cat "$SKILL_DIR/VERSION"))"
  pipeline_step commit commit.sh --policy "$REPO/docs/ai/policy.conf" "$REPO" "$message" "${targets[@]}"
  [ "$(git symbolic-ref --short HEAD)" = "$branch" ]
  head="$(git rev-parse HEAD)"
  [ "$(cat "$scratch/commit.out")" = "$(git rev-parse --short "$head")" ]
  [ "$(git rev-parse HEAD^)" = "$integration_base" ]
  [ "$(git rev-list --count "$integration_base..$head")" -eq 1 ]
  git log -1 --format=format:%B "$head" > "$scratch/commit-message"
  printf '%s\n' "$message" > "$scratch/commit-message.expected"
  cmp "$scratch/commit-message.expected" "$scratch/commit-message"
  assert_no_canary "$staging"
  [ "$(git rev-parse "refs/heads/$integration")" = "$integration_base" ]
  [ "$(git rev-parse "refs/heads/$protected")" = "$protected_base" ]
  printf '%s\n' "${targets[@]}" | sort > "$scratch/targets"
  git diff --name-only "$integration_base" "$head" > "$scratch/commit-paths"
  assert_no_canary "$scratch/commit-paths"
  sort "$scratch/commit-paths" > "$scratch/commit-paths.sorted"
  cmp "$scratch/targets" "$scratch/commit-paths.sorted"
  if [ "$manager" = husky ]; then
    grep -Fxq 'Fixture Husky hook ran' "$scratch/commit.err"
  else
    for path in .githooks/pre-commit .githooks/pre-merge-commit .githooks/pre-push; do
      mode="$(git ls-tree "$head" -- "$path" | awk '{ print $1 }')"
      [ "$mode" = 100755 ]
    done
  fi
  check_hooks

  git status --porcelain=v1 --untracked-files=all > "$scratch/status.after"
  git diff --cached --binary > "$scratch/index.after"
  cmp "$scratch/status.before" "$scratch/status.after"
  cmp "$scratch/index.before" "$scratch/index.after"
  if [ "$expected_dirty" = yes ]; then
    for path in .cursorrules user-staged.txt user-untracked.txt; do
      cmp "$scratch/$path.before" "$REPO/$path"
    done
    grep -Fxq 'Run the tests before every commit.' "$REPO/docs/ai/README.md"
  fi
  git show --format=raw --no-ext-diff --binary "$head" > "$scratch/commit.patch"
  assert_no_canary "$scratch/commit.patch"
  if [ -f "$DCB_TESTS_DIR/fixtures/$fixture/.dcb-untracked" ]; then
    while IFS= read -r rel; do
      [ -n "$rel" ] || continue
      [ -f "$REPO/$rel" ]
      exceptions+=(--except "$REPO/$rel")
    done < "$DCB_TESTS_DIR/fixtures/$fixture/.dcb-untracked"
  fi
  assert_no_canary "$REPO" "${exceptions[@]}"
  diff -qr "$scratch/home.before" "$HOME"
  diff -qr "$scratch/appdata.before" "$APPDATA"
}

@test "pipeline_empty" {
  pipeline empty '' '' ''
}

@test "pipeline_node_vercel" {
  pipeline node-vercel node 'npm run verify' vercel
}

@test "pipeline_python_fly" {
  pipeline python-fly python 'make verify' fly
}

@test "pipeline_flutter_firebase" {
  pipeline flutter-firebase flutter 'flutter test' firebase
}

@test "pipeline_go_plain" {
  pipeline go-plain go 'go test ./...' ''
}

@test "pipeline_existing_ai" {
  pipeline existing-ai '' '' '' migrate
}

@test "pipeline_husky" {
  pipeline husky node 'npm test' '' create husky
}

@test "pipeline_respects_a_rejecting_effective_custom_hooks_path" {
  make_fake_home fake-home
  make_repo empty
  cd "$REPO"
  scratch="$BATS_TEST_TMPDIR/custom hook evidence"
  TMPDIR="$BATS_TEST_TMPDIR/custom hook temp"
  export TMPDIR
  mkdir "$scratch" "$TMPDIR" "$REPO/custom-hooks"
  cat > "$REPO/custom-hooks/pre-commit" <<'SH'
#!/bin/sh
printf '%s\n' 'Fixture custom hook rejected the commit' >&2
exit 1
SH
  chmod +x "$REPO/custom-hooks/pre-commit"
  git config --local core.hooksPath custom-hooks
  git switch -q -c chore/dcb-ai-setup
  before="$(git rev-parse HEAD)"
  policy="$BATS_TEST_TMPDIR/custom hook policy"
  cp "$DCB_TESTS_DIR/fixtures/policy/valid.conf" "$policy"
  pipeline_step stage stage.sh "$policy"
  staging="$(cat "$scratch/stage.out")"
  pipeline_step apply apply.sh "$staging" "$REPO" --enable-hooks
  pipeline_step verify verify.sh "$REPO" "$staging"
  [ "$(git config --get core.hooksPath)" = custom-hooks ]
  ! grep -q '^hooks-enabled ' "$scratch/apply.out" || false
  pipeline_step_expect 1 commit commit.sh --policy "$REPO/docs/ai/policy.conf" \
    "$REPO" 'chore: synthetic setup' AGENTS.md
  assert_no_canary "$staging"
  [ ! -s "$scratch/commit.out" ]
  grep -Fxq 'Fixture custom hook rejected the commit' "$scratch/commit.err"
  [ "$(git rev-parse HEAD)" = "$before" ]
}

@test "pipeline_hostile_names" {
  local test_cwd="$BATS_TEST_TMPDIR/hostile working directory" name
  mkdir -p "$test_cwd"
  cd "$test_cwd"
  pipeline hostile-names '' '' ''
  for name in 'a b.txt' '$(touch pwned).md' ';rm.md' 'ç.md'; do
    cmp "$DCB_TESTS_DIR/fixtures/hostile-names/$name" "$REPO/$name"
  done
  [ -z "$(find "$REPO" "$TMPDIR" "$test_cwd" -name pwned -print)" ]
}
