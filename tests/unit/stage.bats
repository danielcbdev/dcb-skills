#!/usr/bin/env bats

load ../helpers/common

setup() {
  dcb_test_env
  CONF="$BATS_TEST_TMPDIR/policy input.conf"
  ERR="$BATS_TEST_TMPDIR/stderr"
  TMPDIR="$BATS_TEST_TMPDIR/stage tmp"
  mkdir "$TMPDIR"
  export TMPDIR
  cp "$BATS_TEST_DIRNAME/../fixtures/policy/valid.conf" "$CONF"
}

invoke_stage() {
  local skill_dir="$1"
  shift
  "$DCB_SH" "$skill_dir/scripts/stage.sh" "$CONF" "$@" 2> "$ERR"
}

stage() {
  run invoke_stage "$SKILL_DIR" "$@"
}

stage_copy() {
  run invoke_stage "$SKILL_COPY" "$@"
}

set_policy() {
  awk -v key="$1" '$1 != key' "$CONF" > "$CONF.new"
  if [ "$#" -eq 2 ]; then
    printf '%s = %s\n' "$1" "$2" >> "$CONF.new"
  fi
  mv "$CONF.new" "$CONF"
}

assert_unpublished() {
  [ "$status" -ne 0 ]
  [ -z "$output" ]
  [ -z "$(find "$TMPDIR" -mindepth 1 -print)" ]
}

@test "stage_creates_full_tree_in_tmp" {
  stage
  [ "$status" -eq 0 ]
  [ -d "$output" ]
  staged="$output"
  [ "$(cd "$staged" && pwd -P)" = "$staged" ]
  cmp "$CONF" "$staged/docs/ai/policy.conf"

  while read -r template rel condition ownership; do
    [ "$condition" = always ] || continue
    [ -f "$staged/$rel" ]
    grep -qxF "$ownership $rel" "$staged/.dcb-manifest"
    case "$template" in
      common:*) cmp "$SKILL_DIR/templates/common/${template#common:}" "$staged/$rel" ;;
    esac
  done < "$SKILL_DIR/templates/manifest.txt"
  grep -qxF 'managed docs/ai/policy.conf' "$staged/.dcb-manifest"
  grep -qxF 'managed .claude/settings.json' "$staged/.dcb-manifest"
  grep -qxF 'managed .githooks/pre-commit' "$staged/.dcb-manifest"
  grep -qxF 'block .cursorignore' "$staged/.dcb-manifest"
  grep -qxF 'block .gitattributes' "$staged/.dcb-manifest"
  [ ! -e "$staged/docs/specs" ]
  [ ! -e "$staged/docs/plans" ]

  # Every artifact is listed exactly once, and working files are absent.
  cut -d ' ' -f 2 "$staged/.dcb-manifest" | LC_ALL=C sort > "$BATS_TEST_TMPDIR/manifest-paths"
  (
    cd "$staged" || exit 1
    find . -type f | sed -e 's|^\./||' -e '/^\.dcb-manifest$/d' | LC_ALL=C sort
  ) > "$BATS_TEST_TMPDIR/staged-paths"
  diff "$BATS_TEST_TMPDIR/staged-paths" "$BATS_TEST_TMPDIR/manifest-paths"
  stage
  [ "$status" -eq 0 ]
  cmp "$staged/.dcb-manifest" "$output/.dcb-manifest"
}

@test "stage_respects_agent_list" {
  set_policy agent codex
  stage
  [ "$status" -eq 0 ]
  [ ! -e "$output/.claude" ]
  [ ! -e "$output/CLAUDE.md" ]
  [ ! -e "$output/.cursor" ]
  [ ! -e "$output/.cursorignore" ]
  [ -f "$output/.codex/config.toml" ]
}

@test "stage_build_mode_adds_specs_plans" {
  set_policy mode build
  stage
  [ "$status" -eq 0 ]
  for kind in specs plans; do
    [ -f "$output/docs/$kind/README.md" ]
    grep -qxF "seed docs/$kind/README.md" "$output/.dcb-manifest"
  done
}

@test "stage_touches_nothing_in_repo" {
  make_repo empty
  cd "$REPO"
  [ -z "$(git status --porcelain)" ]
  before_names="$(find . -print | LC_ALL=C sort)"
  before_hash="$(find . -path './.git' -prune -o -type f -exec cksum {} \; | LC_ALL=C sort | cksum)"
  before_home="$(find "$HOME" -print | LC_ALL=C sort)"
  stage
  [ "$status" -eq 0 ] || { cat "$ERR"; false; }
  [ -z "$(git status --porcelain)" ]
  [ "$before_names" = "$(find . -print | LC_ALL=C sort)" ]
  [ "$before_hash" = "$(find . -path './.git' -prune -o -type f -exec cksum {} \; | LC_ALL=C sort | cksum)" ]
  [ "$before_home" = "$(find "$HOME" -print | LC_ALL=C sort)" ]
}

@test "stage_rejects_worktree_root_as_temp_parent" {
  make_repo empty
  cd "$REPO"
  TMPDIR=.
  stage
  [ "$status" -ne 0 ]
  [ -z "$output" ]
  [ -z "$(git status --porcelain)" ]
  grep -F 'TMPDIR must be outside the project worktree' "$ERR"
}

@test "stage_rejects_temp_parent_in_worktree_from_subdirectory" {
  make_repo empty
  TMPDIR="$REPO/project scratch"
  mkdir "$TMPDIR" "$REPO/nested"
  cd "$REPO/nested"
  stage
  assert_unpublished
  grep -F 'TMPDIR must be outside the project worktree' "$ERR"
}

@test "stage_rejects_in_worktree_temp_parent_when_git_discovery_stops_early" {
  make_repo empty
  TMPDIR="$REPO/project scratch"
  mkdir -p "$TMPDIR" "$REPO/nested/caller"
  GIT_CEILING_DIRECTORIES="$(cd "$REPO/nested" && pwd -P)"
  export GIT_CEILING_DIRECTORIES
  cd "$REPO/nested/caller"
  run git rev-parse --show-toplevel
  [ "$status" -eq 128 ]
  stage
  assert_unpublished
  grep -F 'TMPDIR must be outside the project worktree' "$ERR"
}

@test "stage_treats_dangling_git_marker_as_a_worktree_boundary" {
  project="$BATS_TEST_TMPDIR/project"
  TMPDIR="$project/scratch"
  mkdir -p "$TMPDIR"
  if ! ln -s missing "$project/.git" 2> /dev/null || [ ! -L "$project/.git" ]; then
    skip 'symlinks are not available on this system'
  fi
  cd "$project"
  stage
  assert_unpublished
  grep -F 'TMPDIR must be outside the project worktree' "$ERR"
}

@test "stage_rejects_empty_template_manifest" {
  copy_skill_tree
  : > "$SKILL_COPY/templates/manifest.txt"
  stage_copy
  assert_unpublished
  grep -F 'required template output AGENTS.md is missing' "$ERR"
}

@test "stage_rejects_plan_without_selected_protocol_readme" {
  copy_skill_tree
  printf '%s\n' 'AGENTS.md.tmpl AGENTS.md always managed' \
    'ai-README.md.tmpl docs/ai/README.md build managed' > "$SKILL_COPY/templates/manifest.txt"
  stage_copy
  assert_unpublished
  grep -F 'required template output docs/ai/README.md is missing' "$ERR"
}

@test "stage_refuses_oversized_agents_md" {
  set_policy production
  set_policy forbid_rule
  for key in production forbid_rule; do
    for i in {1..10}; do
      # 120 characters per value. Markdown escaping doubles the asterisks.
      printf '%s = %02d' "$key" "$i" >> "$CONF"
      printf '*%.0s' {1..118} >> "$CONF"
      printf '\n' >> "$CONF"
    done
  done
  stage
  assert_unpublished
  grep -F 'AGENTS.md' "$ERR"
  grep -F 'shorten production/forbid_rule values' "$ERR"
}

@test "stage_enforces_protocol_readme_byte_limit" {
  copy_skill_tree
  template="$SKILL_COPY/templates/pt-BR/ai-README.md.tmpl"
  printf '%08191d\n' 0 > "$template"
  stage_copy
  [ "$status" -eq 0 ]
  [ "$(wc -c < "$output/docs/ai/README.md")" -eq 8192 ]
  rm -r "$output"

  printf '%08192d\n' 0 > "$template"
  stage_copy
  assert_unpublished
  grep -F 'docs/ai/README.md' "$ERR"
  grep -F 'shorten production/forbid_rule values' "$ERR"
}

@test "stage_discards_partial_tree_when_generator_fails" {
  copy_skill_tree
  cat > "$SKILL_COPY/scripts/gen-codex.sh" <<'SH'
#!/bin/sh
set -eu
printf 'partial\n' > "$2/partial"
printf 'wrote partial\n'
printf 'gap codex project-hooks\n'
printf 'unstructured generator stdout\n'
printf 'simulated generator error\n' >&2
exit 7
SH
  stage_copy
  assert_unpublished
  grep -qxF 'simulated generator error' "$ERR"
  grep -qxF 'gap codex project-hooks' "$ERR"
  ! grep -qxF 'wrote partial' "$ERR" || false
  ! grep -Fq 'unstructured generator stdout' "$ERR" || false
}

@test "stage_sends_generator_gaps_and_skips_only_to_stderr" {
  copy_skill_tree
  set_cap CODEX_PROJECT_RULES no
  stage_copy --hooks-manager husky
  [ "$status" -eq 0 ]
  [ -d "$output" ]
  [ ! -e "$output/.codex/rules/dcb.rules" ]
  [ ! -e "$output/.githooks" ]
  grep -qxF 'gap codex project-rules' "$ERR"
  grep -qxF 'gap codex project-hooks' "$ERR"
  grep -qxF 'skip githooks husky' "$ERR"
  ! grep -q '^wrote ' "$ERR" || false
}

@test "stage_preserves_static_bytes_and_executable_modes_with_spaces_in_tmpdir" {
  stage
  [ "$status" -eq 0 ]
  case "$output" in
    "$(cd "$TMPDIR" && pwd -P)/dcb."*) ;;
    *) false ;;
  esac
  for rel in docs/ai/hooks/session-start.sh .githooks/pre-commit .githooks/pre-push .githooks/pre-merge-commit; do
    [ -x "$output/$rel" ]
  done
  cmp "$SKILL_DIR/templates/common/session-start.sh" "$output/docs/ai/hooks/session-start.sh"
  for hook in pre-commit pre-push pre-merge-commit; do
    cmp "$SKILL_DIR/templates/common/githooks/$hook" "$output/.githooks/$hook"
  done
}

@test "stage_rejects_multiline_temp_path" {
  skip_on_windows 'newlines in directory names'
  TMPDIR="$TMPDIR/"$'two\nlines'
  mkdir "$TMPDIR"
  stage
  assert_unpublished
  grep -F 'newline' "$ERR"
}

@test "stage_renders_portuguese_and_english_fallbacks" {
  set_policy verify
  set_policy language pt
  stage
  [ "$status" -eq 0 ]
  grep -F 'nenhuma configurada ainda: pergunte' "$output/AGENTS.md"

  set_policy language en-US
  stage
  [ "$status" -eq 0 ]
  grep -F 'none configured yet: ask' "$output/AGENTS.md"
  ! grep -q '^warn lang_fallback' "$ERR" || false

  set_policy language es
  stage
  [ "$status" -eq 0 ]
  grep -F 'none configured yet: ask' "$output/AGENTS.md"
  grep -qxF 'warn lang_fallback es' "$ERR"
}

@test "stage_rejects_unsafe_template_manifest_output" {
  copy_skill_tree
  printf '%s\n' 'common:gitattributes.block docs/../../escaped always managed' >> "$SKILL_COPY/templates/manifest.txt"
  stage_copy
  assert_unpublished
  grep -F 'unsafe output path' "$ERR"
}

@test "stage_rejects_unsafe_generator_wrote_fact" {
  copy_skill_tree
  printf '#!/bin/sh\nprintf "wrote ./AGENTS.md\\n"\n' > "$SKILL_COPY/scripts/gen-codex.sh"
  stage_copy
  assert_unpublished
  grep -F 'unsafe output path' "$ERR"
}

@test "stage_rejects_reserved_staging_metadata_in_template_manifest" {
  copy_skill_tree
  manifest="$SKILL_COPY/templates/manifest.txt"
  for rel in .DCB-state/plan .orig/AGENTS.md; do
    cp "$SKILL_DIR/templates/manifest.txt" "$manifest"
    printf 'common:gitattributes.block %s always managed\n' "$rel" >> "$manifest"
    stage_copy
    assert_unpublished
    grep -F "reserved output path $rel" "$ERR"
  done
}

@test "stage_rejects_unknown_fact_from_successful_generator" {
  copy_skill_tree
  printf '#!/bin/sh\nprintf "unstructured generator stdout\\n"\n' > "$SKILL_COPY/scripts/gen-codex.sh"
  stage_copy
  assert_unpublished
  grep -F 'invalid fact' "$ERR"
  ! grep -Fq 'unstructured generator stdout' "$ERR" || false
}

@test "stage_checks_physical_tmpdir_before_creating_scratch" {
  copy_skill_tree
  make_repo empty
  mkdir "$REPO/inside"
  ln -s "$REPO/inside" "$TMPDIR/link" 2>/dev/null || skip 'symlinks are not available'
  [ -L "$TMPDIR/link" ] || skip 'symlinks are not available'
  tools="$BATS_TEST_TMPDIR/recording tools"
  mkdir "$tools"
  export FIXTURE_MKTEMP_LOG="$BATS_TEST_TMPDIR/mktemp log"
  cat > "$tools/mktemp" <<'SH'
#!/bin/sh
printf '%s\n' 'mktemp called' > "$FIXTURE_MKTEMP_LOG"
exit 1
SH
  chmod +x "$tools/mktemp"
  cd "$REPO"
  PATH="$tools:$PATH" TMPDIR="$TMPDIR/link/.." stage_copy
  [ ! -e "$FIXTURE_MKTEMP_LOG" ]
  [ "$status" -ne 0 ]
  [ -z "$output" ]
  grep -Fxq 'dcb: error: stage: TMPDIR must be outside the project worktree' "$ERR"
}

@test "stage_discards_partial_tree_when_successful_generator_returns_no_facts" {
  copy_skill_tree
  cat > "$SKILL_COPY/scripts/gen-codex.sh" <<'SH'
#!/bin/sh
set -eu
printf 'partial\n' > "$2/partial"
SH
  stage_copy
  assert_unpublished
  grep -Fq 'stage: gen-codex.sh returned no facts' "$ERR"
}
