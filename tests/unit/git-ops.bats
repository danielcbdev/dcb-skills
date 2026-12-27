#!/usr/bin/env bats

load ../helpers/common

setup() {
  local config_index
  for (( config_index = 0; config_index < ${GIT_CONFIG_COUNT:-0}; config_index++ )); do
    unset "GIT_CONFIG_KEY_$config_index" "GIT_CONFIG_VALUE_$config_index"
  done
  unset GIT_CONFIG_COUNT GIT_CONFIG_PARAMETERS
  make_repo empty
  copy_skill_tree
  CONF="$BATS_TEST_TMPDIR/input policy"
  cp "$BATS_TEST_DIRNAME/../fixtures/policy/valid.conf" "$CONF"
  STAGE="$BATS_TEST_TMPDIR/stage dir"
  mkdir -p "$STAGE/docs/ai"
  cp "$CONF" "$STAGE/docs/ai/policy.conf"
  printf '%s\n' 'managed docs/ai/policy.conf' > "$STAGE/.dcb-manifest"
}

g() {
  git -C "$REPO" "$@"
}

new_branch() {
  run_script_copy branch.sh --policy "$CONF" "$REPO" "$@"
}

new_commit() {
  run_script_copy commit.sh --policy "$CONF" "$REPO" 'chore: setup fixture' "$@"
}

contains_output() {
  case $output in
    *"$1"*) return 0 ;;
    *) printf 'expected output to contain %s\nActual output:\n%s\n' "$1" "$output" >&2; return 1 ;;
  esac
}

topic() {
  g switch -q -c chore/setup
  printf 'setup\n' > "$REPO/setup.txt"
}

unborn() {
  local fixture_email
  fixture_email="$(g config user.email)"
  REPO="$BATS_TEST_TMPDIR/unborn repo"
  mkdir "$REPO"
  g init -q
  g symbolic-ref HEAD refs/heads/initial
  g config user.name dcb-test
  g config user.email "$fixture_email"
  g config commit.gpgsign false
}

paired_roots() {
  ACTUAL="$REPO"
  make_repo empty
  OTHER="$REPO"
  mkdir "$ACTUAL/inner"
  ln -s "$ACTUAL/inner" "$OTHER/link" 2> /dev/null || skip 'symlinks are not available'
  [ -L "$OTHER/link" ] || skip 'symlinks are not available'
  ALIAS="$OTHER/link/.."
}

@test "branch_from_integration" {
  printf 'base\n' > "$REPO/base"
  g add base
  g commit -qm 'integration change'
  base="$(g rev-parse --short HEAD)"
  g switch -q main
  new_branch chore/setup
  [ "$status" -eq 0 ]
  [ "$output" = "branch chore/setup from develop@$base" ]
  [ "$(g symbolic-ref HEAD)" = refs/heads/chore/setup ]
  [ "$(g rev-parse --short HEAD)" = "$base" ]
}

@test "branch_resolves_symlink_then_parent_before_selecting_repository" {
  paired_roots
  REPO="$ALIAS"
  new_branch chore/setup
  [ "$status" -eq 0 ]
  [ "$(git -C "$ACTUAL" symbolic-ref HEAD)" = refs/heads/chore/setup ]
  [ "$(git -C "$OTHER" symbolic-ref HEAD)" = refs/heads/develop ]
  [ -z "$(git -C "$OTHER" for-each-ref --format='%(refname)' refs/heads/chore/setup)" ]
}

@test "branch_refuses_existing" {
  g branch chore/setup
  new_branch chore/setup
  [ "$status" -eq 1 ]
  [ "$(g symbolic-ref HEAD)" = refs/heads/develop ]
  contains_output 'exists' || return 1
  new_branch CHORE/SETUP
  [ "$status" -eq 1 ]
  contains_output 'exists' || return 1
}

@test "branch_refuses_protected_name" {
  new_branch MAIN
  [ "$status" -eq 1 ]
  contains_output 'protected' || return 1
  new_branch DEVELOP
  [ "$status" -eq 1 ]
  contains_output 'integration' || return 1
  [ "$(g symbolic-ref HEAD)" = refs/heads/develop ]
}

@test "branch_refuses_dirty_unless_allowed" {
  printf 'local\n' >> "$REPO/README.md"
  new_branch chore/setup
  [ "$status" -eq 1 ]
  contains_output 'dirty' || return 1
  new_branch chore/setup --allow-dirty "$STAGE"
  [ "$status" -eq 0 ]
  [ "$(g diff --name-only)" = README.md ]
}

@test "branch_refuses_dirty_collision" {
  mkdir -p "$REPO/docs/ai"
  : > "$REPO/docs/ai/policy.conf"
  g add docs/ai/policy.conf
  new_branch chore/setup --allow-dirty "$STAGE"
  [ "$status" -eq 1 ]
  contains_output 'collision' || return 1
  [ "$(g diff --cached --name-only)" = docs/ai/policy.conf ]
  [ "$(g symbolic-ref HEAD)" = refs/heads/develop ]
}

@test "branch_refuses_untracked_case_alias_of_proposal" {
  mkdir -p "$REPO/DOCS/ai"
  : > "$REPO/DOCS/ai/POLICY.conf.DCB-NEW"
  new_branch chore/setup --allow-dirty "$STAGE"
  [ "$status" -eq 1 ]
  contains_output 'collision' || return 1
  [ "$(g symbolic-ref HEAD)" = refs/heads/develop ]
}

@test "branch_refuses_collision_with_rename_source" {
  mkdir -p "$REPO/docs/ai"
  printf 'old\n' > "$REPO/docs/ai/policy.conf"
  g add docs/ai/policy.conf
  g commit -qm 'add policy fixture'
  g mv docs/ai/policy.conf moved
  new_branch chore/setup --allow-dirty "$STAGE"
  [ "$status" -eq 1 ]
  contains_output 'collision' || return 1
  [ "$(g diff --cached --name-status)" = "$(printf 'R100\tdocs/ai/policy.conf\tmoved')" ]
}

@test "branch_uses_exact_integration_ref_with_same_named_tag" {
  g tag develop main
  printf 'integration\n' > "$REPO/base"
  g add base
  g commit -qm 'advance integration'
  new_branch chore/setup
  [ "$status" -eq 0 ]
  [ "$(g rev-parse HEAD)" = "$(g rev-parse refs/heads/develop)" ]
  [ "$(g rev-parse HEAD)" != "$(g rev-parse refs/tags/develop)" ]
}

@test "branch_distinguishes_missing_integration_from_ref_check_failure" {
  g switch -q main
  g branch -d develop
  g tag develop
  new_branch chore/setup
  [ "$status" -eq 1 ]
  contains_output 'missing local integration branch' || return 1

  real_git="$(command -v git)"
  mkdir "$BATS_TEST_TMPDIR/git-stub"
  cat > "$BATS_TEST_TMPDIR/git-stub/git" <<'STUB'
#!/bin/sh
for arg do
  if [ "$arg" = show-ref ]; then
    printf '%s\n' 'fixture ref read failure' >&2
    exit 41
  fi
done
exec "$DCB_REAL_GIT" "$@"
STUB
  chmod +x "$BATS_TEST_TMPDIR/git-stub/git"
  DCB_REAL_GIT="$real_git" PATH="$BATS_TEST_TMPDIR/git-stub:$PATH" new_branch chore/setup
  [ "$status" -eq 1 ]
  contains_output 'cannot resolve local integration ref' || return 1
  [ "$(g symbolic-ref HEAD)" = refs/heads/main ]
}

@test "branch_preserves_ignored_file_in_switch_path" {
  printf 'integration\n' > "$REPO/base"
  g add base
  g commit -qm 'advance integration'
  g switch -q main
  printf '/base\n' >> "$REPO/.git/info/exclude"
  printf 'private\n' > "$REPO/base"
  new_branch chore/setup
  [ "$status" -eq 1 ]
  [ "$(g symbolic-ref HEAD)" = refs/heads/main ]
  [ -z "$(g branch --list chore/setup)" ]
  [ "$(cat "$REPO/base")" = private ]
}

@test "branch_refuses_git_status_failure_even_when_allowing_dirty" {
  real_git="$(command -v git)"
  mkdir "$BATS_TEST_TMPDIR/git-stub"
  cat > "$BATS_TEST_TMPDIR/git-stub/git" <<'STUB'
#!/bin/sh
for arg do
  if [ "$arg" = status ]; then
    printf '%s\n' 'fixture status failure' >&2
    exit 41
  fi
done
exec "$DCB_REAL_GIT" "$@"
STUB
  chmod +x "$BATS_TEST_TMPDIR/git-stub/git"
  DCB_REAL_GIT="$real_git" PATH="$BATS_TEST_TMPDIR/git-stub:$PATH" new_branch chore/setup --allow-dirty "$STAGE"
  [ "$status" -eq 1 ]
  contains_output 'fixture status failure' || return 1
  [ "$(g symbolic-ref HEAD)" = refs/heads/develop ]
}

@test "branch_status_does_not_run_clean_filters" {
  printf 'tracked\n' > "$REPO/filtered.txt"
  printf 'filtered.txt filter=fixture\n' > "$REPO/.gitattributes"
  g add filtered.txt .gitattributes
  g commit -qm 'track filtered file'
  g config filter.fixture.clean 'printf checked > .git/filter-ran; cat'
  printf 'changed\n' > "$REPO/filtered.txt"
  touch -t 200001010000 "$REPO/filtered.txt"
  new_branch chore/setup
  [ "$status" -eq 1 ]
  contains_output 'dirty' || return 1
  [ ! -e "$REPO/.git/filter-ran" ]
}

@test "branch_unborn_creates_integration" {
  unborn
  : > "$REPO/user.txt"
  new_branch chore/setup --unborn
  [ "$status" -eq 0 ]
  [ "$(g symbolic-ref HEAD)" = refs/heads/chore/setup ]
  [ "$(g log -1 --format=%s refs/heads/develop)" = 'chore: initial commit' ]
  [ -z "$(g ls-tree -r --name-only refs/heads/develop)" ]
  [ "$(g branch --list main)" = '' ]
  [ "$(g status --porcelain=v1)" = '?? user.txt' ]
}

@test "branch_unborn_refuses_staged_file" {
  unborn
  printf 'user\n' > "$REPO/user.txt"
  g add user.txt
  new_branch chore/setup --unborn
  [ "$status" -eq 1 ]
  contains_output 'index' || return 1
  [ "$(g symbolic-ref HEAD)" = refs/heads/initial ]
  [ -z "$(g branch --list)" ]
  [ "$(g ls-files)" = user.txt ]
}

@test "branch_unborn_refuses_other_local_branch" {
  g symbolic-ref HEAD refs/heads/initial
  g read-tree --empty
  new_branch chore/setup --unborn
  [ "$status" -eq 1 ]
  contains_output 'local branch' || return 1
  [ "$(g symbolic-ref HEAD)" = refs/heads/initial ]
  [ -n "$(g branch --list develop)" ]
}

@test "branch_unborn_refuses_prefix_overlap_with_integration" {
  unborn
  new_branch develop/setup --unborn
  [ "$status" -eq 1 ]
  contains_output 'conflicts' || return 1
  [ "$(g symbolic-ref HEAD)" = refs/heads/initial ]
  [ -z "$(g branch --list)" ]
}

@test "branch_unborn_rejects_invalid_integration_policy_without_writing_refs" {
  unborn
  for invalid in bad..name HEAD; do
    sed "s/^integration_branch = develop$/integration_branch = $invalid/" \
      "$BATS_TEST_DIRNAME/../fixtures/policy/valid.conf" > "$CONF"
    new_branch chore/setup --unborn
    [ "$status" -eq 1 ]
    contains_output 'invalid branch name' || return 1
    [ "$(g symbolic-ref HEAD)" = refs/heads/initial ]
    [ -z "$(g for-each-ref --format='%(refname)')" ]
  done
}

@test "branch_unborn_checks_the_integration_value_used_for_the_ref_write" {
  unborn
  # Keep normal policy validation and substitute only the value supplied by the
  # reader in this copied skill to exercise the final ref check independently.
  cat >> "$SKILL_COPY/scripts/lib/policy.sh" <<'STUB'
dcb_policy_get() {
  printf '%s\n' "$DCB_TEST_INTEGRATION_NAME"
}
STUB
  for invalid in HEAD bad..name; do
    DCB_TEST_INTEGRATION_NAME="$invalid" new_branch chore/setup --unborn
    [ "$status" -eq 1 ]
    contains_output 'invalid integration branch name' || return 1
    [ "$(g symbolic-ref HEAD)" = refs/heads/initial ]
    [ -z "$(g for-each-ref --format='%(refname)')" ]
  done
}

@test "branch_refuses_operation_in_progress" {
  g rev-parse HEAD > "$REPO/.git/MERGE_HEAD"
  new_branch chore/setup
  [ "$status" -eq 1 ]
  contains_output 'operation in progress' || return 1
  [ "$(g symbolic-ref HEAD)" = refs/heads/develop ]
}

@test "commit_adds_only_listed" {
  topic
  printf 'local\n' > "$REPO/user.txt"
  new_commit setup.txt
  [ "$status" -eq 0 ]
  [ "$output" = "$(g rev-parse --short HEAD)" ]
  [ "$(g diff-tree --no-commit-id --name-only -r HEAD)" = setup.txt ]
  [ "$(g status --porcelain=v1)" = '?? user.txt' ]
}

@test "commit_resolves_symlink_then_parent_before_selecting_repository" {
  paired_roots
  REPO="$ACTUAL"
  topic
  printf 'physical\n' > "$REPO/setup.txt"
  actual_base="$(g rev-parse HEAD)"
  REPO="$OTHER"
  topic
  printf 'logical\n' > "$REPO/setup.txt"
  other_base="$(g rev-parse HEAD)"
  REPO="$ALIAS"
  new_commit setup.txt
  [ "$status" -eq 0 ]
  [ "$(git -C "$ACTUAL" rev-parse HEAD)" != "$actual_base" ]
  [ "$(git -C "$ACTUAL" show HEAD:setup.txt)" = physical ]
  [ "$(git -C "$OTHER" rev-parse HEAD)" = "$other_base" ]
  [ "$(git -C "$OTHER" status --porcelain=v1 -- setup.txt)" = '?? setup.txt' ]
}

@test "commit_preserves_unrelated_index_entries" {
  topic
  printf 'staged\n' > "$REPO/user.txt"
  g add user.txt
  printf 'unstaged\n' >> "$REPO/user.txt"
  before="$(g ls-files --stage -- user.txt)"
  new_commit setup.txt
  [ "$status" -eq 0 ]
  [ "$(g diff-tree --no-commit-id --name-only -r HEAD)" = setup.txt ]
  [ "$(g ls-files --stage -- user.txt)" = "$before" ]
  [ "$(g status --porcelain=v1)" = 'AM user.txt' ]
}

@test "commit_refuses_to_replace_an_indexed_directory" {
  topic
  mkdir "$REPO/newdir"
  : > "$REPO/newdir/other.txt"
  g add newdir/other.txt
  rm "$REPO/newdir/other.txt"
  rmdir "$REPO/newdir"
  : > "$REPO/newdir"
  before="$(g ls-files --stage)"
  new_commit setup.txt newdir
  [ "$status" -eq 1 ]
  contains_output 'indexed path conflicts' || return 1
  [ "$(g ls-files --stage)" = "$before" ]
}

@test "commit_uses_supplied_physical_root_despite_git_env_overrides" {
  topic
  override="$BATS_TEST_TMPDIR/incorrect index"
  GIT_DIR="$BATS_TEST_TMPDIR/no git" GIT_WORK_TREE="$BATS_TEST_TMPDIR" GIT_INDEX_FILE="$override" \
    new_commit setup.txt
  [ "$status" -eq 0 ]
  [ "$output" = "$(g rev-parse --short HEAD)" ]
  [ "$(g diff-tree --no-commit-id --name-only -r HEAD)" = setup.txt ]
  [ ! -e "$override" ]
}

@test "wrappers_refuse_inherited_command_scope_config_before_writing" {
  topic
  before="$(g rev-parse HEAD)"
  GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.hooksPath GIT_CONFIG_VALUE_0=.fixture-hooks \
    new_branch chore/other
  [ "$status" -eq 1 ]
  contains_output 'command-scope Git configuration' || return 1
  [ "$(g symbolic-ref HEAD)" = refs/heads/chore/setup ]
  [ -z "$(g branch --list chore/other)" ]

  GIT_CONFIG_PARAMETERS="'core.hooksPath'='.fixture-hooks'" new_commit setup.txt
  [ "$status" -eq 1 ]
  contains_output 'command-scope Git configuration' || return 1
  [ "$(g rev-parse HEAD)" = "$before" ]
  [ -z "$(g diff --cached --name-only)" ]
}

@test "wrappers_accept_inherited_transport_keys_in_command_scope" {
  GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=http.followRedirects GIT_CONFIG_VALUE_0=false \
    GIT_CONFIG_KEY_1=credential.useHttpPath GIT_CONFIG_VALUE_1=true new_branch chore/setup
  [ "$status" -eq 0 ]
  [ "$(g symbolic-ref HEAD)" = refs/heads/chore/setup ]

  cat > "$REPO/.git/hooks/pre-commit" <<'HOOK'
#!/bin/sh
test -z "${GIT_CONFIG_KEY_0+x}${GIT_CONFIG_VALUE_0+x}"
HOOK
  chmod +x "$REPO/.git/hooks/pre-commit"
  printf 'setup\n' > "$REPO/setup.txt"
  GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=http.sslVerify GIT_CONFIG_VALUE_0=true new_commit setup.txt
  [ "$status" -eq 0 ]
  [ "$output" = "$(g rev-parse --short HEAD)" ]
}

@test "wrappers_accept_inherited_quotepath_in_command_scope" {
  GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.quotePath GIT_CONFIG_VALUE_0=false new_branch chore/setup
  [ "$status" -eq 0 ]
  [ "$(g symbolic-ref HEAD)" = refs/heads/chore/setup ]

  printf 'setup\n' > "$REPO/setup.txt"
  GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=core.quotePath GIT_CONFIG_VALUE_0=false new_commit setup.txt
  [ "$status" -eq 0 ]
  [ "$output" = "$(g rev-parse --short HEAD)" ]
}

@test "wrappers_name_the_refused_command_scope_key_without_its_value" {
  topic
  GIT_CONFIG_COUNT=2 GIT_CONFIG_KEY_0=core.quotePath GIT_CONFIG_VALUE_0=false \
    GIT_CONFIG_KEY_1=core.hooksPath GIT_CONFIG_VALUE_1=.private-value new_branch chore/other
  [ "$status" -eq 1 ]
  contains_output 'inherited command-scope Git configuration: core.hookspath' || return 1
  [[ "$output" != *private-value* ]] || return 1

  # The middle of a key can be a URL that carries credentials.
  GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=url.https://user:private-token@host.invalid/.insteadOf \
    GIT_CONFIG_VALUE_0=private-value new_branch chore/other
  [ "$status" -eq 1 ]
  contains_output 'inherited command-scope Git configuration: url.*.insteadof' || return 1
  [[ "$output" != *private* ]] || return 1

  GIT_CONFIG_COUNT=1 GIT_CONFIG_KEY_0=$'private\nkey' GIT_CONFIG_VALUE_0=x new_branch chore/other
  [ "$status" -eq 1 ]
  contains_output 'inherited command-scope Git configuration: unrecognized key' || return 1
  [[ "$output" != *private* ]] || return 1
  [ -z "$(g branch --list chore/other)" ]
}

@test "commit_refuses_protected_branch" {
  g switch -q main
  printf 'setup\n' > "$REPO/setup.txt"
  new_commit setup.txt
  [ "$status" -eq 1 ]
  contains_output 'protected' || return 1
  [ -z "$(g diff --cached --name-only)" ]
}

@test "commit_refuses_integration_branch" {
  printf 'setup\n' > "$REPO/setup.txt"
  new_commit setup.txt
  [ "$status" -eq 1 ]
  contains_output 'integration' || return 1
  [ -z "$(g diff --cached --name-only)" ]
}

@test "commit_refuses_secret_path" {
  topic
  plant_canary "$REPO/.env"
  new_commit setup.txt .env
  [ "$status" -eq 1 ]
  contains_output 'secret path' || return 1
  assert_no_canary_text "$output"
  [ -z "$(g diff --cached --name-only)" ]
}

@test "commit_uses_secret_exceptions_and_honors_explicit_matches" {
  topic
  : > "$REPO/.env.example"
  new_commit .env.example
  [ "$status" -eq 0 ]
  printf 'secret_path = nested/.env.example\n' >> "$CONF"
  new_commit setup.txt .env.example
  [ "$status" -eq 1 ]
  contains_output 'secret path' || return 1
  [ -z "$(g diff --cached --name-only)" ]
}

@test "commit_refuses_unsafe_or_proposal_paths_before_staging" {
  topic
  : > "$REPO/setup.txt.dcb-new"
  : > "$BATS_TEST_TMPDIR/outside"
  new_commit setup.txt setup.txt.dcb-new
  [ "$status" -eq 1 ]
  contains_output 'proposal' || return 1
  new_commit setup.txt ../outside
  [ "$status" -eq 1 ]
  contains_output 'unsafe' || return 1
  [ -z "$(g diff --cached --name-only)" ]
}

@test "commit_ignored_files_are_never_force_added" {
  topic
  printf '/ignored.txt\n' >> "$REPO/.git/info/exclude"
  : > "$REPO/ignored.txt"
  before="$(g rev-parse HEAD)"
  objects="$(g count-objects)"
  new_commit setup.txt ignored.txt
  [ "$status" -eq 1 ]
  contains_output 'ignored' || return 1
  [ "$(g rev-parse HEAD)" = "$before" ]
  [ "$(g count-objects)" = "$objects" ]
  [ -z "$(g ls-files -- ignored.txt)" ]
}

@test "commit_never_no_verify" {
  topic
  before="$(g rev-parse HEAD)"
  cat > "$REPO/.git/hooks/pre-commit" <<'HOOK'
#!/bin/sh
printf '%s\n' 'fixture hook rejected commit' >&2
printf '%s\n' ran >> .git/hook-runs
exit 1
HOOK
  chmod +x "$REPO/.git/hooks/pre-commit"
  new_commit setup.txt
  [ "$status" -eq 1 ]
  contains_output 'fixture hook rejected commit' || return 1
  [ "$(g rev-parse HEAD)" = "$before" ]
  [ "$(cat "$REPO/.git/hook-runs")" = ran ]
  [ "$(grep -c -- '--no-verify' "$SKILL_COPY/scripts/commit.sh" || true)" = 0 ]
}

@test "commit_preserves_generated_hook_modes_when_filemode_is_false" {
  topic
  g config core.filemode false
  mkdir -p "$REPO/.githooks"
  for hook in pre-commit pre-merge-commit pre-push; do
    printf '#!/bin/sh\nexit 0\n' > "$REPO/.githooks/$hook"
    chmod +x "$REPO/.githooks/$hook"
  done
  new_commit setup.txt .githooks/pre-commit .githooks/pre-merge-commit .githooks/pre-push
  [ "$status" -eq 0 ]
  [ "$(g ls-tree HEAD:.githooks | cut -d' ' -f1)" = "$(printf '%s\n' 100755 100755 100755)" ]
  [ -z "$(g diff --cached --name-only)" ]
}

@test "commit_requires_literal_windows_artifact_entries_before_index_mutation" {
  topic
  before="$(g rev-parse HEAD)"
  printf 'synthetic Windows artifact\n' > "$REPO/tool.ExE"
  DCB_UNAME=MINGW64_NT-10.0 new_commit setup.txt tool
  [ "$status" -eq 1 ]
  contains_output 'unsafe or missing regular file: tool'
  [ -z "$(g diff --cached --name-only)" ]
  [ "$(g rev-parse HEAD)" = "$before" ]
}

@test "commit_includes_only_the_literal_windows_artifact_when_the_exe_sibling_exists" {
  topic
  literal="$BATS_TEST_TMPDIR/literal fixture"
  suffix="$BATS_TEST_TMPDIR/suffix fixture"
  printf 'literal fixture\n' > "$literal"
  printf 'synthetic Windows artifact\n' > "$suffix"
  # Create the unsuffixed name first. Git Bash can open tool.ExE through tool
  # when only the suffixed name exists.
  cp "$literal" "$REPO/tool"
  cp "$suffix" "$REPO/tool.ExE"
  entries=("$REPO"/tool*)
  [ "$(printf '%s\n' "${entries[@]##*/}" | LC_ALL=C sort)" = "$(printf '%s\n' tool tool.ExE)" ]
  cmp "$literal" "$REPO/tool"
  cmp "$suffix" "$REPO/tool.ExE"

  DCB_UNAME=MINGW64_NT-10.0 new_commit tool
  [ "$status" -eq 0 ]
  [ "$(g diff-tree --no-commit-id --name-only -r HEAD)" = tool ]
  g show HEAD:tool > "$BATS_TEST_TMPDIR/committed fixture"
  cmp "$literal" "$BATS_TEST_TMPDIR/committed fixture"
  cmp "$suffix" "$REPO/tool.ExE"
}

@test "secret_path_matcher_refuses_partial_list_reads" {
  mkdir "$BATS_TEST_TMPDIR/read tools"
  list="$BATS_TEST_TMPDIR/harmless patterns"
  printf 'public-fixture\nother-fixture\n' > "$list"
  cat > "$BATS_TEST_TMPDIR/read tools/cat" <<'SH'
#!/bin/sh
printf 'public-fixture\n'
exit 1
SH
  chmod +x "$BATS_TEST_TMPDIR/read tools/cat"
  PATH="$BATS_TEST_TMPDIR/read tools:$PATH" run "$DCB_SH" -c '
    . "$1"
    dcb_matches_path_list "$2" "$3"
  ' sh "$SKILL_COPY/scripts/lib/secret-paths.sh" other-fixture "$list"
  [ "$status" -eq 2 ]
  [ -z "$output" ]
}

@test "commit_refuses_windows_case_alias_of_a_file" {
  topic
  before="$(g rev-parse HEAD)"
  printf 'different spelling\n' > "$REPO/Tool"
  DCB_UNAME=MINGW64_NT-10.0 new_commit setup.txt tool
  [ "$status" -eq 1 ]
  contains_output 'unsafe or missing regular file: tool'
  [ -z "$(g diff --cached --name-only)" ]
  [ "$(g rev-parse HEAD)" = "$before" ]
}

@test "commit_can_select_an_exact_literal_among_distinct_unix_case_variants" {
  case "$(uname -s)" in MINGW*|MSYS*|CYGWIN*) skip 'Unix filesystem required' ;; esac
  topic
  printf 'fixture lower\n' > "$REPO/tool"
  [ ! -e "$REPO/Tool" ] || skip 'case-sensitive filesystem required'
  printf 'fixture upper\n' > "$REPO/Tool"
  new_commit tool
  [ "$status" -eq 0 ]
  [ "$(g show HEAD:tool)" = 'fixture lower' ]
  [ "$(g status --porcelain -- Tool)" = '?? Tool' ]
}

@test "commit_secret_list_read_error_exits_2" {
  topic
  before="$(g rev-parse HEAD)"
  mkdir -p "$BATS_TEST_TMPDIR/read tools"
  real_cat="$(command -v cat)"
  cat > "$BATS_TEST_TMPDIR/read tools/cat" <<SH
#!/bin/sh
if [ "\$#" -eq 0 ]; then
  printf '%s\\n' '.env'
  exit 1
fi
exec '$real_cat' "\$@"
SH
  chmod +x "$BATS_TEST_TMPDIR/read tools/cat"
  PATH="$BATS_TEST_TMPDIR/read tools:$PATH" new_commit setup.txt
  [ "$status" -eq 2 ]
  contains_output 'commit: cannot check secret paths'
  [ "$(g rev-parse HEAD)" = "$before" ]
  [ -z "$(g diff --cached --name-only)" ]
}
