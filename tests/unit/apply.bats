#!/usr/bin/env bats

load ../helpers/common

setup() {
  make_repo empty
  copy_skill_tree
  TMPDIR="$BATS_TEST_TMPDIR/temp dir"
  mkdir "$TMPDIR"
  export TMPDIR
  STAGE="$BATS_TEST_TMPDIR/stage dir"
  mkdir -p "$STAGE/docs/ai"
  CONF="$BATS_TEST_TMPDIR/input policy"
  cp "$BATS_TEST_DIRNAME/../fixtures/policy/valid.conf" "$CONF"
  cp "$CONF" "$STAGE/docs/ai/policy.conf"
  printf '%s\n' 'managed docs/ai/policy.conf' > "$STAGE/.dcb-manifest"
}

artifact() {
  mkdir -p "$(dirname "$STAGE/$2")"
  printf '%s\n' "$3" > "$STAGE/$2"
  printf '%s %s\n' "$1" "$2" >> "$STAGE/.dcb-manifest"
}

stage_all() {
  STAGE="$(cd "$REPO" && "$DCB_SH" "$SKILL_COPY/scripts/stage.sh" "$CONF")"
}

plan() {
  run_script_copy apply.sh --plan "$STAGE" "$REPO"
}

apply() {
  run_script_copy apply.sh "$STAGE" "$REPO" "$@"
}

block() {
  printf '# >>> dcb-ai-setup\n%s\n# <<< dcb-ai-setup\n' "$1"
}

stage_block() {
  artifact block "$1" placeholder
  block generated > "$STAGE/$1"
}

@test "apply_plan_classifies_create_unchanged_merge" {
  artifact managed Z z
  artifact managed A a
  artifact managed B b
  printf 'old\n' > "$REPO/A"
  cp "$STAGE/B" "$REPO/B"
  plan
  [ "$status" -eq 0 ]
  [ "$output" = "$(printf '%s\n' 'merge A' 'unchanged B' 'create Z' 'create docs/ai/policy.conf')" ]
  [ ! -e "$STAGE/.orig" ]
}

@test "apply_plan_classifies_block_and_migrate" {
  stage_block .gitattributes
  artifact managed AGENTS.md generated
  printf 'user\n' > "$REPO/.gitattributes"
  printf 'user\n' > "$REPO/AGENTS.md"
  plan
  [ "$status" -eq 0 ]
  need 'block .gitattributes'
  need 'migrate AGENTS.md'
}

@test "apply_keeps_seed_files" {
  artifact seed docs/ai/STATUS.md generated
  mkdir -p "$REPO/docs/ai"
  printf 'user\n' > "$REPO/docs/ai/STATUS.md"
  apply
  [ "$status" -eq 0 ]
  need 'kept docs/ai/STATUS.md'
  [ "$(cat "$REPO/docs/ai/STATUS.md")" = user ]
  [ ! -e "$STAGE/.orig/docs/ai/STATUS.md" ]
}

@test "apply_block_appends_when_absent" {
  stage_block .gitattributes
  printf 'user' > "$REPO/.gitattributes"
  { printf 'user\n'; block generated; } > "$BATS_TEST_TMPDIR/expected"
  apply
  [ "$status" -eq 0 ]
  need 'block-updated .gitattributes'
  cmp "$BATS_TEST_TMPDIR/expected" "$REPO/.gitattributes"
}

@test "apply_block_replaces_existing" {
  stage_block .gitattributes
  printf 'first\r\n# >>> dcb-ai-setup\r\nold\r\n# <<< dcb-ai-setup\r\nlast' > "$REPO/.gitattributes"
  chmod 640 "$REPO/.gitattributes"
  skip_on_windows 'POSIX permissions and hard links'
  ln "$REPO/.gitattributes" "$BATS_TEST_TMPDIR/hard link"
  { printf 'first\r\n'; block generated; printf 'last'; } > "$BATS_TEST_TMPDIR/expected"
  apply
  [ "$status" -eq 0 ]
  cmp "$BATS_TEST_TMPDIR/expected" "$REPO/.gitattributes"
  cmp "$BATS_TEST_TMPDIR/hard link" "$STAGE/.orig/.gitattributes"
  [ "$(ls -l "$REPO/.gitattributes" | cut -c 1-10)" = '-rw-r-----' ]
}

@test "apply_preserves_binary_bytes_outside_markers" {
  stage_block .cursorignore
  { printf 'prefix\000\r\n'; block old; printf 'tail\377'; } > "$REPO/.cursorignore"
  { printf 'prefix\000\r\n'; block generated; printf 'tail\377'; } > "$BATS_TEST_TMPDIR/expected"
  apply
  [ "$status" -eq 0 ]
  cmp "$BATS_TEST_TMPDIR/expected" "$REPO/.cursorignore"
}

@test "apply_block_duplicate_markers_refused" {
  stage_block .gitattributes
  artifact managed A generated
  { block old; block repeated; } > "$REPO/.gitattributes"
  apply
  [ "$status" -eq 1 ]
  [ ! -e "$REPO/A" ]
  [ ! -e "$REPO/docs/ai/policy.conf" ]
}

@test "apply_refuses_reversed_unbalanced_and_malformed_blocks" {
  stage_block .gitattributes
  for markers in '# <<< dcb-ai-setup' '# >>> dcb-ai-setup'; do
    printf '%s\n' "$markers" > "$REPO/.gitattributes"
    apply
    [ "$status" -eq 1 ]
  done
  printf '# <<< dcb-ai-setup\n# >>> dcb-ai-setup\n' > "$REPO/.gitattributes"
  apply
  [ "$status" -eq 1 ]
  rm "$REPO/.gitattributes"
  printf 'outside\n' >> "$STAGE/.gitattributes"
  apply
  [ "$status" -eq 1 ]
  [ ! -e "$REPO/.gitattributes" ]
}

@test "apply_prepends_cursorignore_block" {
  stage_block .cursorignore
  printf '!project-path' > "$REPO/.cursorignore"
  { block generated; printf '!project-path'; } > "$BATS_TEST_TMPDIR/expected"
  apply
  [ "$status" -eq 0 ]
  cmp "$BATS_TEST_TMPDIR/expected" "$REPO/.cursorignore"
}

@test "apply_creates_missing" {
  artifact managed path/new generated
  chmod +x "$STAGE/path/new"
  apply
  [ "$status" -eq 0 ]
  need 'created path/new'
  cmp "$STAGE/path/new" "$REPO/path/new"
  if [[ "$(uname -s)" != MINGW* && "$(uname -s)" != MSYS* ]]; then
    [ -x "$REPO/path/new" ]
  fi
}

@test "apply_never_overwrites" {
  artifact managed .claude/settings.json generated
  mkdir "$REPO/.claude"
  printf 'user\n' > "$REPO/.claude/settings.json"
  apply
  [ "$status" -eq 0 ]
  [ "$(cat "$REPO/.claude/settings.json")" = user ]
  need 'proposed .claude/settings.json.dcb-new'
}

@test "apply_writes_dcb_new_for_merge" {
  artifact managed B new
  printf 'old\n' > "$REPO/B"
  apply
  [ "$status" -eq 0 ]
  cmp "$STAGE/B" "$REPO/B.dcb-new"
}

@test "apply_saves_originals_for_verify" {
  artifact managed B new
  artifact managed AGENTS.md new
  stage_block .gitattributes
  printf 'old\n' > "$REPO/B"
  printf 'user\n' > "$REPO/AGENTS.md"
  printf 'original\n' > "$REPO/.gitattributes"
  git -C "$REPO" config --local core.hooksPath 'user hooks'
  apply
  [ "$status" -eq 0 ]
  cmp "$REPO/B" "$STAGE/.orig/B"
  cmp "$REPO/AGENTS.md" "$STAGE/.orig/AGENTS.md"
  [ "$(cat "$STAGE/.orig/.gitattributes")" = original ]
  [ "$(cat "$STAGE/.orig/.hookspath")" = 'user hooks' ]
}

@test "apply_refuses_symlinked_dir" {
  make_symlink_escape "$REPO"
  apply
  [ "$status" -eq 1 ]
  [ "$output" = 'unsafe docs/ai/policy.conf' ]
}

@test "apply_refuses_dotdot" {
  printf '%s\n' 'managed ../x' >> "$STAGE/.dcb-manifest"
  apply
  [ "$status" -eq 1 ]
  [ "$output" = 'unsafe ../x' ]
  [ ! -e "$REPO/docs" ]
}

@test "apply_writes_nothing_outside_root" {
  make_fake_home
  make_symlink_escape "$REPO"
  printf 'user\n' > "$SYMLINK_OUTSIDE/policy.conf"
  apply
  [ "$status" -eq 1 ]
  [ -z "$(find "$HOME" -mindepth 1 -print)" ]
  [ "$(cat "$SYMLINK_OUTSIDE/policy.conf")" = user ]
  [ ! -e "$SYMLINK_OUTSIDE/policy.conf.dcb-new" ]
}

@test "apply_preflights_all_targets_and_protects_existing_proposals" {
  artifact managed A new
  artifact managed Z new
  printf 'old\n' > "$REPO/Z"
  printf 'pending\n' > "$REPO/Z.dcb-new"
  apply
  [ "$status" -eq 1 ]
  [ ! -e "$REPO/A" ]
  [ "$(cat "$REPO/Z.dcb-new")" = pending ]
}

@test "apply_refuses_non_directory_intermediate_and_manifest_case_collisions" {
  artifact managed Z/child new
  printf 'file\n' > "$REPO/Z"
  apply
  [ "$status" -eq 1 ]
  [ "$output" = 'unsafe Z/child' ]
  rm "$REPO/Z"
  artifact managed z/other new
  plan
  [ "$status" -eq 1 ]
  [[ "$output" == unsafe\ * ]]
}

@test "apply_refuses_preexisting_snapshot_before_writing" {
  mkdir "$STAGE/.orig"
  printf 'prior\n' > "$STAGE/.orig/.hookspath"
  apply
  [ "$status" -eq 1 ]
  [ ! -e "$REPO/docs" ]
  [ "$(cat "$STAGE/.orig/.hookspath")" = prior ]
}

@test "apply_refuses_staging_inside_root" {
  mv "$STAGE" "$REPO/staging"
  STAGE="$REPO/staging"
  apply
  [ "$status" -eq 1 ]
  [ ! -e "$REPO/docs" ]
}

@test "apply_refuses_staged_policy_secret_targets" {
  artifact managed private/example.txt generated
  printf 'secret_path = **/private/example.txt\n' >> "$STAGE/docs/ai/policy.conf"
  mkdir "$REPO/private"
  plant_canary "$REPO/private/example.txt"
  apply
  [ "$status" -eq 1 ]
  [ "$output" = 'unsafe private/example.txt' ]
  [ ! -e "$STAGE/.orig" ]
  [ ! -e "$REPO/docs" ]
}

@test "apply_effective_read_exceptions_respect_explicit_secret_paths" {
  artifact managed nested/.env.example new
  mkdir "$REPO/nested"
  printf 'EXAMPLE=placeholder\n' > "$REPO/nested/.env.example"
  plan
  [ "$status" -eq 0 ]
  need 'merge nested/.env.example'
  printf 'secret_path = other/.env.example\n' >> "$STAGE/docs/ai/policy.conf"
  plan
  [ "$status" -eq 1 ]
  [ "$output" = 'unsafe nested/.env.example' ]
}

@test "apply_keeps_effective_global_hooks_path" {
  git config --file "$GIT_CONFIG_GLOBAL" core.hooksPath 'global hooks'
  stage_all
  apply --enable-hooks
  [ "$status" -eq 0 ]
  lack 'hooks-enabled .githooks'
  [ "$(cat "$STAGE/.orig/.hookspath")" = 'global hooks' ]
  ! git -C "$REPO" config --local --get core.hooksPath || false
}

@test "apply_keeps_default_executable_hook" {
  printf '#!/bin/sh\nexit 42\n' > "$REPO/.git/hooks/pre-commit"
  chmod +x "$REPO/.git/hooks/pre-commit"
  stage_all
  apply --enable-hooks
  [ "$status" -eq 0 ]
  lack 'hooks-enabled .githooks'
  ! git -C "$REPO" config --local --get core.hooksPath || false
}

@test "apply_keeps_executable_hook_at_explicit_empty_hooks_path" {
  git -C "$REPO" config --local core.hooksPath ''
  printf '#!/bin/sh\nexit 42\n' > "$REPO/pre-push"
  chmod +x "$REPO/pre-push"
  stage_all
  apply --enable-hooks
  [ "$status" -eq 0 ]
  lack 'hooks-enabled .githooks'
  [ -z "$(git -C "$REPO" config --local --get core.hooksPath)" ]
  [ "$(wc -c < "$STAGE/.orig/.hookspath" | tr -d ' ')" = 1 ]
}

@test "apply_activates_complete_hooks_with_no_pending_proposals" {
  stage_all
  apply --enable-hooks
  [ "$status" -eq 0 ]
  need 'hooks-enabled .githooks'
  [ "$(git -C "$REPO" config --local --get core.hooksPath)" = .githooks ]
  [ -e "$STAGE/.orig/.hooks-enabled" ]
  [ ! -s "$STAGE/.orig/.hookspath" ]
}

@test "apply_activates_hooks_when_only_an_unrelated_migration_is_pending" {
  stage_all
  printf 'user\n' > "$REPO/AGENTS.md"
  apply --enable-hooks
  [ "$status" -eq 0 ]
  need 'proposed AGENTS.md.dcb-new'
  need 'hooks-enabled .githooks'
  [ "$(git -C "$REPO" config --local --get core.hooksPath)" = .githooks ]
}

@test "apply_second_run_all_unchanged" {
  stage_all
  printf 'user rules\n' > "$REPO/.gitattributes"
  printf 'old\n' > "$REPO/AGENTS.md"
  apply
  [ "$status" -eq 0 ]
  cp "$REPO/AGENTS.md.dcb-new" "$REPO/AGENTS.md"
  rm "$REPO/AGENTS.md.dcb-new"
  stage_all
  plan
  [ "$status" -eq 0 ]
  lack_re '^(create|block|merge|migrate|unsafe) '
  need 'unchanged .gitattributes'
  need 'keep docs/ai/STATUS.md'
}

@test "apply_explicit_empty_hooks_path_ignores_unrelated_executables" {
  git -C "$REPO" config --local core.hooksPath ''
  printf '#!/bin/sh\nexit 42\n' > "$REPO/task-runner"
  chmod +x "$REPO/task-runner"
  stage_all
  apply --enable-hooks
  [ "$status" -eq 0 ]
  need 'hooks-enabled .githooks'
}

@test "apply_existing_nonexecutable_generated_hook_prevents_activation" {
  skip_on_windows 'POSIX executable modes'
  stage_all
  mkdir "$REPO/.githooks"
  cp "$STAGE/.githooks/pre-commit" "$REPO/.githooks/pre-commit"
  chmod -x "$REPO/.githooks/pre-commit"
  apply --enable-hooks
  [ "$status" -eq 0 ]
  need 'unchanged .githooks/pre-commit'
  lack 'hooks-enabled .githooks'
}

@test "apply_runtime_publication_failure_retains_originals" {
  artifact managed A new
  artifact managed Z new
  printf 'old\n' > "$REPO/Z"
  mkdir "$BATS_TEST_TMPDIR/bin"
  for cmd in ln link; do
    printf '#!/bin/sh\nexit 1\n' > "$BATS_TEST_TMPDIR/bin/$cmd"
    chmod +x "$BATS_TEST_TMPDIR/bin/$cmd"
  done
  PATH="$BATS_TEST_TMPDIR/bin:$PATH" apply
  [ "$status" -eq 1 ]
  [ ! -e "$REPO/A" ]
  [ ! -e "$REPO/Z.dcb-new" ]
  cmp "$REPO/Z" "$STAGE/.orig/Z"
}

@test "apply_refuses_case_variant_of_existing_destination" {
  artifact managed alternate/file new
  mkdir "$REPO/Alternate"
  apply
  [ "$status" -eq 1 ]
  [ "$output" = 'unsafe alternate/file' ]
  [ ! -e "$REPO/Alternate/file" ]
}

@test "apply_uses_exact_target_ln_when_link_is_unavailable" {
  skip_on_windows 'the restricted PATH fixture needs symbolic links'
  artifact managed nested/file generated
  tool_dir="$BATS_TEST_TMPDIR/no link bin"
  mkdir "$tool_dir"
  for cmd in awk cat cmp cp git grep mkdir mktemp rm rmdir sh sort tr; do
    ln -s "$(command -v "$cmd")" "$tool_dir/$cmd"
  done
  case $DCB_SH in
    sh | */*) ;;
    *) ln -s "$(command -v "$DCB_SH")" "$tool_dir/$DCB_SH" ;;
  esac
  # BSD ln has no -T; emulate the exact-target operation with the host link utility.
  # On a host lacking link, use the actual GNU or BusyBox ln -T.
  publisher="$(command -v link || true)"
  if [ -n "$publisher" ]; then
    printf '#!/bin/sh\n[ "$1" = -T ] || exit 42\nshift\nexec "%s" "$@"\n' "$publisher" > "$tool_dir/ln"
    chmod +x "$tool_dir/ln"
  else
    ln -s "$(command -v ln)" "$tool_dir/ln"
  fi
  PATH="$tool_dir" apply
  [ "$status" -eq 0 ]
  need 'created nested/file'
  cmp "$STAGE/nested/file" "$REPO/nested/file"
}

@test "apply_does_not_activate_when_a_generated_hook_has_a_proposal" {
  stage_all
  mkdir "$REPO/.githooks"
  printf 'existing hook\n' > "$REPO/.githooks/pre-commit"
  apply --enable-hooks
  [ "$status" -eq 0 ]
  need 'proposed .githooks/pre-commit.dcb-new'
  lack 'hooks-enabled .githooks'
  ! git -C "$REPO" config --local --get core.hooksPath || false
}

@test "apply_refuses_newline_root_without_touching_the_stripped_sibling" {
  stray="$REPO"$'\n'
  if ! mkdir "$stray" 2> /dev/null; then skip 'filesystem refuses trailing newline'; fi
  artifact managed new-file generated
  run_script_copy apply.sh "$STAGE" "$stray"
  [ "$status" -eq 1 ]
  [ ! -e "$REPO/new-file" ]
  [ ! -e "$STAGE/.orig" ]
}

@test "apply_refuses_newline_staging_without_consuming_the_stripped_sibling" {
  stray="$STAGE"$'\n'
  if ! mkdir "$stray" 2> /dev/null; then skip 'filesystem refuses trailing newline'; fi
  artifact managed new-file generated
  run_script_copy apply.sh "$stray" "$REPO"
  [ "$status" -eq 1 ]
  [ ! -e "$REPO/new-file" ]
  [ ! -e "$STAGE/.orig" ]
}

@test "apply_preserves_configuration_with_an_additional_executable_hook" {
  skip_on_windows 'POSIX executable modes'
  stage_all
  mkdir "$REPO/.githooks"
  printf '#!/bin/sh\nexit 42\n' > "$REPO/.githooks/post-checkout"
  chmod +x "$REPO/.githooks/post-checkout"
  apply --enable-hooks
  [ "$status" -eq 0 ]
  lack 'hooks-enabled .githooks'
  [[ "$output" == *'additional executable Git hook'* ]]
  ! git -C "$REPO" config --local --get core.hooksPath || false
}

@test "apply_preserves_configuration_with_a_symlinked_additional_hook" {
  skip_on_windows 'POSIX executable modes and symbolic links'
  stage_all
  mkdir "$REPO/.githooks"
  printf '#!/bin/sh\nexit 42\n' > "$BATS_TEST_TMPDIR/extra hook"
  chmod +x "$BATS_TEST_TMPDIR/extra hook"
  if ! ln -s "$BATS_TEST_TMPDIR/extra hook" "$REPO/.githooks/post-checkout"; then
    skip 'symbolic links unavailable'
  fi
  apply --enable-hooks
  [ "$status" -eq 0 ]
  lack 'hooks-enabled .githooks'
  [[ "$output" == *'additional executable Git hook'* ]]
  ! git -C "$REPO" config --local --get core.hooksPath || false
}

@test "apply_preserves_executable_default_hook_in_search_only_directory" {
  skip_on_windows 'POSIX directory permissions'
  [ "$(id -u)" != 0 ] || skip 'requires an unprivileged user'
  stage_all
  printf '#!/bin/sh\nexit 42\n' > "$REPO/.git/hooks/pre-commit"
  chmod +x "$REPO/.git/hooks/pre-commit"
  chmod 100 "$REPO/.git/hooks"
  apply --enable-hooks
  chmod 700 "$REPO/.git/hooks"
  [ "$status" -eq 0 ]
  lack 'hooks-enabled .githooks'
  ! git -C "$REPO" config --local --get core.hooksPath || false
}

@test "apply_skips_local_activation_under_empty_worktree_override" {
  WORKTREE="$BATS_TEST_TMPDIR/linked worktree"
  git -C "$REPO" config --local extensions.worktreeConfig true
  git -C "$REPO" worktree add -qb linked "$WORKTREE"
  git -C "$WORKTREE" config --worktree core.hooksPath ''
  REPO="$WORKTREE"
  stage_all
  apply --enable-hooks
  [ "$status" -eq 0 ]
  lack 'hooks-enabled .githooks'
  [[ "$output" == *'worktree configuration overrides local Git hooks'* ]]
  [ ! -e "$STAGE/.orig/.hooks-enabled" ]
  [ "$(git -C "$REPO" config --get core.hooksPath)" = '' ]
  ! git -C "$REPO" config --local --get core.hooksPath || false
}

@test "apply_rechecks_additional_hooks_after_publishing" {
  skip_on_windows 'POSIX executable modes'
  stage_all
  real_git="$(command -v git)"
  mkdir "$BATS_TEST_TMPDIR/git stub"
  cat > "$BATS_TEST_TMPDIR/git stub/git" <<'EOF'
#!/bin/sh
case " $*" in
  *' config --get core.hooksPath')
    if [ -f "$APPLY_TEST_ROOT/.githooks/pre-commit" ]; then
      printf '#!/bin/sh\nexit 42\n' > "$APPLY_TEST_ROOT/.githooks/post-checkout"
      chmod +x "$APPLY_TEST_ROOT/.githooks/post-checkout"
    fi
    ;;
esac
exec "$APPLY_REAL_GIT" "$@"
EOF
  chmod +x "$BATS_TEST_TMPDIR/git stub/git"
  APPLY_REAL_GIT="$real_git" APPLY_TEST_ROOT="$REPO" PATH="$BATS_TEST_TMPDIR/git stub:$PATH" apply --enable-hooks
  [ "$status" -eq 0 ]
  [ -x "$REPO/.githooks/post-checkout" ]
  lack 'hooks-enabled .githooks'
  [[ "$output" == *'additional executable Git hook'* ]]
  ! git -C "$REPO" config --local --get core.hooksPath || false
}

@test "apply_does_not_record_activation_when_the_effective_path_is_overridden_after_write" {
  WORKTREE="$BATS_TEST_TMPDIR/linked worktree"
  git -C "$REPO" config --local extensions.worktreeConfig true
  git -C "$REPO" worktree add -qb linked "$WORKTREE"
  REPO="$WORKTREE"
  stage_all
  real_git="$(command -v git)"
  mkdir "$BATS_TEST_TMPDIR/git stub"
  cat > "$BATS_TEST_TMPDIR/git stub/git" <<'EOF'
#!/bin/sh
case " $*" in
  *' config --local core.hooksPath .githooks')
    "$APPLY_REAL_GIT" "$@" || exit 1
    exec "$APPLY_REAL_GIT" -C "$APPLY_TEST_ROOT" config --worktree core.hooksPath ''
    ;;
esac
exec "$APPLY_REAL_GIT" "$@"
EOF
  chmod +x "$BATS_TEST_TMPDIR/git stub/git"
  APPLY_REAL_GIT="$real_git" APPLY_TEST_ROOT="$REPO" PATH="$BATS_TEST_TMPDIR/git stub:$PATH" apply --enable-hooks
  [ "$status" -eq 1 ]
  lack 'hooks-enabled .githooks'
  [[ "$output" == *'effective value is still overridden'* ]]
  [ ! -e "$STAGE/.orig/.hooks-enabled" ]
  [ "$(git -C "$REPO" config --local --get core.hooksPath)" = .githooks ]
  [ "$(git -C "$REPO" config --get core.hooksPath)" = '' ]
}

@test "apply_preserves_default_exe_hooks_for_git_for_windows" {
  stage_all
  printf 'synthetic Windows hook fixture\n' > "$REPO/.git/hooks/post-checkout.exe"
  DCB_UNAME=MINGW64_NT-10.0 apply --enable-hooks
  [ "$status" -eq 0 ]
  lack 'hooks-enabled .githooks'
  [ ! -e "$STAGE/.orig/.hooks-enabled" ]
  ! git -C "$REPO" config --local --get core.hooksPath || false
}

@test "apply_preserves_additional_exe_hooks_for_git_for_windows" {
  stage_all
  mkdir "$REPO/.githooks"
  printf 'synthetic Windows hook fixture\n' > "$REPO/.githooks/post-checkout.exe"
  DCB_UNAME=MINGW64_NT-10.0 apply --enable-hooks
  [ "$status" -eq 0 ]
  lack 'hooks-enabled .githooks'
  [[ "$output" == *'additional executable Git hook post-checkout.exe'* ]]
  [ ! -e "$STAGE/.orig/.hooks-enabled" ]
  ! git -C "$REPO" config --local --get core.hooksPath || false
}

@test "apply_refuses_windows_exe_alias_before_publication" {
  stage_all
  mkdir "$REPO/.githooks"
  hook="$REPO/.githooks/pre-push.exe"
  printf 'synthetic Windows hook fixture\n' > "$hook"
  before="$(git -C "$REPO" status --short -uall)"
  DCB_UNAME=MINGW64_NT-10.0 plan
  [ "$status" -eq 1 ]
  [ "$output" = 'unsafe .githooks/pre-push' ]
  DCB_UNAME=MINGW64_NT-10.0 apply --enable-hooks
  [ "$status" -eq 1 ]
  [ "$output" = 'unsafe .githooks/pre-push' ]
  [ ! -e "$STAGE/.orig" ]
  [ ! -e "$STAGE/.dcb-applied" ]
  [ ! -e "$REPO/.githooks/pre-push.dcb-new" ]
  [ "$(git -C "$REPO" status --short -uall)" = "$before" ]
  [ "$(cat "$hook")" = 'synthetic Windows hook fixture' ]
  ! git -C "$REPO" config --local --get core.hooksPath || false
}

@test "apply_refuses_case_folded_windows_exe_alias" {
  artifact managed path/123 generated
  mkdir "$REPO/path"
  printf 'synthetic Windows hook fixture\n' > "$REPO/path/123.ExE"
  DCB_UNAME=MINGW64_NT-10.0 apply
  [ "$status" -eq 1 ]
  [ "$output" = 'unsafe path/123' ]
  [ ! -e "$STAGE/.orig" ]
  [ ! -e "$REPO/docs" ]
}

@test "apply_preserves_exe_sibling_of_a_literal_generated_hook_for_git_for_windows" {
  stage_all
  mkdir "$REPO/.githooks"
  cp "$STAGE/.githooks/pre-push" "$REPO/.githooks/pre-push"
  printf 'synthetic Windows hook fixture\n' > "$REPO/.githooks/pre-push.exe"
  DCB_UNAME=MINGW64_NT-10.0 apply --enable-hooks
  [ "$status" -eq 0 ]
  need 'unchanged .githooks/pre-push'
  lack 'hooks-enabled .githooks'
  [[ "$output" == *'additional executable Git hook pre-push.exe'* ]]
  [ ! -e "$STAGE/.orig/.hooks-enabled" ]
  ! git -C "$REPO" config --local --get core.hooksPath || false
}

@test "apply_resolves_physical_root_and_staging_through_symlink_parent" {
  actual_repo="$REPO"
  make_repo empty
  mkdir "$actual_repo/inner" "$STAGE/inner"
  alternate_stage="$BATS_TEST_TMPDIR/alternate stage"
  cp -R "$STAGE" "$alternate_stage"
  artifact managed physical.txt physical
  printf 'managed logical.txt\n' >> "$alternate_stage/.dcb-manifest"
  printf 'logical\n' > "$alternate_stage/logical.txt"
  ln -s "$actual_repo/inner" "$REPO/link" 2>/dev/null || skip 'symlinks are not available'
  ln -s "$STAGE/inner" "$alternate_stage/link" 2>/dev/null || skip 'symlinks are not available'
  [ -L "$REPO/link" ] && [ -L "$alternate_stage/link" ] || skip 'symlinks are not available'
  run_script_copy apply.sh "$alternate_stage/link/.." "$REPO/link/.."
  [ "$status" -eq 0 ]
  need 'created physical.txt'
  [ -f "$actual_repo/physical.txt" ]
  [ ! -e "$REPO/physical.txt" ]
  [ ! -e "$REPO/logical.txt" ]
  [ ! -e "$alternate_stage/.orig" ]
}

@test "apply_refuses_carriage_return_in_physical_root_and_staging_paths" {
  skip_on_windows 'carriage returns in directory names'
  bad_root="$REPO"$'\r'
  bad_stage="$STAGE"$'\r'
  mkdir "$bad_root"
  cp -R "$REPO/.git" "$bad_root/.git"
  cp -R "$STAGE" "$bad_stage"
  run_script_copy apply.sh --plan "$STAGE" "$bad_root"
  [ "$status" -eq 1 ]
  run_script_copy apply.sh --plan "$bad_stage" "$REPO"
  [ "$status" -eq 1 ]
  [ ! -e "$bad_stage/.orig" ]
}

@test "apply_refuses_a_symlinked_git_marker_before_discovery" {
  metadata="$BATS_TEST_TMPDIR/scratch metadata"
  mv "$REPO/.git" "$metadata"
  ln -s "$metadata" "$REPO/.git" 2>/dev/null || skip 'symlinks are not available'
  [ -L "$REPO/.git" ] || skip 'symlinks are not available'
  apply
  [ "$status" -eq 1 ]
  [ ! -e "$REPO/docs" ]
  [ ! -e "$STAGE/.orig" ]
}

@test "apply_refuses_a_symlinked_local_config_before_publishing" {
  stage_all
  config="$REPO/.git/config"
  mkdir "$BATS_TEST_TMPDIR/scratch metadata"
  outside="$BATS_TEST_TMPDIR/scratch metadata/config"
  mv "$config" "$outside"
  cp "$outside" "$outside.before"
  ln -s "$outside" "$config" 2>/dev/null || skip 'symlinks are not available'
  [ -L "$config" ] || skip 'symlinks are not available'
  apply --enable-hooks
  [ "$status" -eq 1 ]
  [ -L "$config" ]
  cmp "$outside" "$outside.before"
  [ ! -e "$REPO/.githooks" ]
  [ ! -e "$STAGE/.orig" ]
}

@test "apply_checks_common_config_and_activates_in_a_linked_worktree" {
  main="$REPO"
  REPO="$BATS_TEST_TMPDIR/linked worktree"
  git -C "$main" worktree add --detach "$REPO" HEAD
  stage_all
  apply --enable-hooks
  [ "$status" -eq 0 ]
  need 'hooks-enabled .githooks'
  [ "$(git -C "$main" config --local --get core.hooksPath)" = .githooks ]
  run_script_copy verify.sh "$REPO" "$STAGE"
  [ "$status" -eq 0 ]
}

@test "apply_refuses_a_symlinked_common_config_in_a_linked_worktree" {
  main="$REPO"
  REPO="$BATS_TEST_TMPDIR/linked worktree"
  git -C "$main" worktree add --detach "$REPO" HEAD
  stage_all
  config="$main/.git/config"
  mkdir "$BATS_TEST_TMPDIR/common scratch metadata"
  outside="$BATS_TEST_TMPDIR/common scratch metadata/config"
  mv "$config" "$outside"
  cp "$outside" "$outside.before"
  ln -s "$outside" "$config" 2>/dev/null || skip 'symlinks are not available'
  [ -L "$config" ] || skip 'symlinks are not available'
  apply --enable-hooks
  [ "$status" -eq 1 ]
  [ -L "$config" ]
  cmp "$outside" "$outside.before"
  [ ! -e "$REPO/.githooks" ]
  [ ! -e "$STAGE/.orig" ]
}

@test "apply_refuses_direct_symlinked_local_config_before_git_discovery" {
  mkdir "$BATS_TEST_TMPDIR/scratch metadata" "$BATS_TEST_TMPDIR/git recorder"
  config="$REPO/.git/config"
  outside="$BATS_TEST_TMPDIR/scratch metadata/config"
  mv "$config" "$outside"
  ln -s "$outside" "$config" 2>/dev/null || skip 'symlinks are not available'
  [ -L "$config" ] || skip 'symlinks are not available'
  export FIXTURE_GIT_LOG="$BATS_TEST_TMPDIR/git discovery log"
  cat > "$BATS_TEST_TMPDIR/git recorder/git" <<'SH'
#!/bin/sh
printf '%s\n' 'git called' > "$FIXTURE_GIT_LOG"
exit 1
SH
  chmod +x "$BATS_TEST_TMPDIR/git recorder/git"
  PATH="$BATS_TEST_TMPDIR/git recorder:$PATH" plan
  [ "$status" -eq 1 ]
  [ ! -e "$FIXTURE_GIT_LOG" ]
  [ ! -e "$STAGE/.orig" ]
}

@test "apply_refuses_an_existing_local_config_lock_before_publishing" {
  stage_all
  config="$REPO/.git/config"
  lock="$REPO/.git/config.lock"
  cp "$config" "$STAGE/config-before"
  printf 'fixture lock\n' > "$lock"
  apply --enable-hooks
  [ "$status" -eq 1 ]
  cmp "$config" "$STAGE/config-before"
  [ "$(cat "$lock")" = 'fixture lock' ]
  [ ! -e "$REPO/.githooks" ]
  [ ! -e "$STAGE/.orig" ]
}

@test "apply_refuses_a_symlinked_local_config_lock_before_publishing" {
  stage_all
  config="$REPO/.git/config"
  lock="$REPO/.git/config.lock"
  cp "$config" "$STAGE/config-before"
  outside="$BATS_TEST_TMPDIR/scratch config.lock"
  printf 'fixture lock\n' > "$outside"
  ln -s "$outside" "$lock" 2>/dev/null || skip 'symlinks are not available'
  [ -L "$lock" ] || skip 'symlinks are not available'
  apply --enable-hooks
  [ "$status" -eq 1 ]
  cmp "$config" "$STAGE/config-before"
  [ -L "$lock" ]
  [ "$(cat "$outside")" = 'fixture lock' ]
  [ ! -e "$REPO/.githooks" ]
  [ ! -e "$STAGE/.orig" ]
}

@test "apply_clears_inherited_git_trace_before_discovery_and_activation" {
  stage_all
  trace="$BATS_TEST_TMPDIR/git trace"
  GIT_TRACE="$trace" GIT_TRACE2_EVENT="$trace" apply --enable-hooks
  [ "$status" -eq 0 ]
  need 'hooks-enabled .githooks'
  [ ! -e "$trace" ]
}

@test "apply_refuses_new_cursor_exceptions_after_user_rules" {
  stage_block .cursorignore
  block '!fixture.txt' > "$STAGE/.cursorignore"
  { printf 'fixture*\n'; block 'fixture.old'; } > "$REPO/.cursorignore"
  cp "$REPO/.cursorignore" "$STAGE/original"
  plan
  [ "$status" -eq 1 ]
  apply
  [ "$status" -eq 1 ]
  [ ! -e "$STAGE/.orig" ]
  [ ! -e "$REPO/docs" ]
  cmp "$REPO/.cursorignore" "$STAGE/original"
}

@test "apply_updates_cursor_block_in_place_when_existing_negation_is_unchanged" {
  stage_block .cursorignore
  block $'fixture.new\n!fixture.txt' > "$STAGE/.cursorignore"
  { printf 'fixture*\n'; block $'fixture.old\n!fixture.txt'; printf 'user.txt\n'; } > "$REPO/.cursorignore"
  apply
  [ "$status" -eq 0 ]
  need 'block-updated .cursorignore'
  { printf 'fixture*\n'; cat "$STAGE/.cursorignore"; printf 'user.txt\n'; } > "$STAGE/expected"
  cmp "$REPO/.cursorignore" "$STAGE/expected"
}

@test "apply_adds_cursor_exception_after_comments_without_moving_the_block" {
  stage_block .cursorignore
  block '!fixture.txt' > "$STAGE/.cursorignore"
  { printf '# user comment\n\n'; block 'fixture.old'; printf 'user.txt\n'; } > "$REPO/.cursorignore"
  apply
  [ "$status" -eq 0 ]
  need 'block-updated .cursorignore'
  { printf '# user comment\n\n'; cat "$STAGE/.cursorignore"; printf 'user.txt\n'; } > "$STAGE/expected"
  cmp "$REPO/.cursorignore" "$STAGE/expected"
}

@test "apply_preserves_an_empty_command_scope_hooks_path" {
  stage_all
  GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0='' apply --enable-hooks
  [ "$status" -eq 0 ]
  lack 'hooks-enabled .githooks'
  [[ "$output" == *'command configuration overrides local Git hooks'* ]]
  [ ! -e "$STAGE/.orig/.hooks-enabled" ]
  ! git -C "$REPO" config --local --get core.hooksPath || false
}

# A sandbox may hold one folder read-only: Codex does it with .codex. The stub refuses to make it.
refuse_codex_folder() {
  real_mkdir="$(command -v mkdir)"
  mkdir "$BATS_TEST_TMPDIR/sandbox bin"
  {
    printf '%s\n' '#!/bin/sh' 'for last do :; done'
    printf '%s\n' 'case $last in .codex | */.codex) echo "Operation not permitted" >&2; exit 1 ;; esac'
    printf 'exec "%s" "$@"\n' "$real_mkdir"
  } > "$BATS_TEST_TMPDIR/sandbox bin/mkdir"
  chmod +x "$BATS_TEST_TMPDIR/sandbox bin/mkdir"
}

@test "apply_writes_nothing_when_one_folder_cannot_be_written" {
  artifact managed .claude/settings.json claude
  artifact managed .codex/config.toml codex
  refuse_codex_folder
  PATH="$BATS_TEST_TMPDIR/sandbox bin:$PATH" apply
  [ "$status" -eq 1 ]
  [[ "$output" == *'cannot write in .codex; nothing was changed'* ]] || { echo "$output"; return 1; }
  [ -z "$(git -C "$REPO" status --porcelain)" ]
  [ ! -e "$REPO/.claude" ]
  [ ! -e "$STAGE/.orig" ]
}

@test "apply_can_run_again_after_a_folder_was_refused" {
  artifact managed .codex/config.toml codex
  refuse_codex_folder
  PATH="$BATS_TEST_TMPDIR/sandbox bin:$PATH" apply
  [ "$status" -eq 1 ]
  apply
  [ "$status" -eq 0 ]
  need 'created .codex/config.toml'
  [ -z "$(find "$REPO" -name '.dcb-apply.*')" ]
}
