#!/usr/bin/env bats
# Unit tests for skills/dcb-ai-setup/templates (document templates and manifest).
# Every file a test writes lives under $BATS_TEST_TMPDIR.

load ../helpers/common

TPL_DIR="$SKILL_DIR/templates"
VALID_CONF="$BATS_TEST_DIRNAME/../fixtures/policy/valid.conf"
SPEC05="$DCB_REPO_ROOT/docs/specs/05-generated-artifacts.md"
LANGS="en pt-BR"

# new_conf: copy the valid fixture policy to $CONF.
new_conf() {
  CONF="$BATS_TEST_TMPDIR/policy.conf"
  cp "$VALID_CONF" "$CONF"
}

# conf_drop <key>: remove every line of <key> from $CONF.
conf_drop() {
  grep -v -E -- "^$1 = " "$CONF" > "$CONF.new" || true
  mv "$CONF.new" "$CONF"
}

# conf_add <line>: append a line to $CONF.
conf_add() {
  printf '%s\n' "$1" >> "$CONF"
}

# conf_protect <branch>: add a protected branch with its two base push rules.
conf_protect() {
  conf_add "protected_branch = $1"
  conf_add "forbid_command = git push origin $1"
  conf_add "forbid_command = git push origin HEAD:$1"
}

# conf_all_on: team, build, git hooks and verify on; the longest valid owner (80 characters) and
# long branch names.
conf_all_on() {
  new_conf
  conf_drop owner
  conf_drop team
  conf_drop mode
  conf_drop integration_branch
  conf_drop production
  conf_drop forbid_rule
  conf_drop git_hooks
  conf_add "owner = Maria Fernanda de Albuquerque Cavalcanti e Souza Nogueira Figueiredo Ltda ME"
  conf_add "team = team"
  conf_add "mode = build"
  conf_add "integration_branch = integration/next-major-release-candidate"
  conf_add "git_hooks = yes"
  conf_protect release/long-term-support-stable-2026
  conf_protect production-hotfix-maintenance
  conf_add "production = Production database"
  conf_add "forbid_rule = Never migrate without approval"
}

# prose <letter> <suffix>: one 120-character value of realistic prose (letters, spaces, . , -).
# The letter makes every value unique (exact duplicates are ignored and would not count).
prose() {
  printf '%s' "Item $1 - never touch the live customer database, its replicas, queues or backups, and never run any migration there without written approval from the owner. $2" | cut -c1-120
}

# conf_worst_case: all on, with 10 production and 10 forbid_rule values of 120 characters each.
conf_worst_case() {
  local l
  conf_all_on
  conf_drop production
  conf_drop forbid_rule
  for l in a b c d e f g h i j; do
    conf_add "production = $(prose "$l" 'Production hosts and services.')"
    conf_add "forbid_rule = $(prose "$l" 'Rules of the project.')"
  done
}

# conf_all_off: maintenance, solo, no git hooks, no production, no forbid_rule, codex only.
conf_all_off() {
  new_conf
  conf_drop mode
  conf_drop team
  conf_drop git_hooks
  conf_drop production
  conf_drop forbid_rule
  conf_drop verify
  conf_drop agent
  conf_add "mode = maintenance"
  conf_add "team = solo"
  conf_add "git_hooks = no"
  conf_add "agent = codex"
}

# tpl_render <lang> <template-file> [policy]: run render.sh on a skill template.
tpl_render() {
  run "$DCB_SH" "$SKILL_DIR/scripts/render.sh" "$TPL_DIR/$1/$2" "${3:-$CONF}"
}

# out_size: byte size of $output plus the final newline that command substitution strips.
out_size() {
  printf '%s\n' "$output" | wc -c | tr -d ' '
}

# out_lines: number of lines of $output.
out_lines() {
  printf '%s\n' "$output" | wc -l | tr -d ' '
}

# manifest_rows: print the manifest rows, comments and blank lines removed.
manifest_rows() {
  grep -v -E '^[[:space:]]*(#|$)' "$TPL_DIR/manifest.txt"
}

@test "manifest_templates_exist" {
  local tpl out cond own dir
  manifest_rows > "$BATS_TEST_TMPDIR/rows"
  [ -s "$BATS_TEST_TMPDIR/rows" ]
  while read -r tpl out cond own; do
    case "$tpl" in
      common:*)
        [ -f "$TPL_DIR/common/${tpl#common:}" ] || {
          echo "missing common template: $tpl" >&2
          return 1
        }
        ;;
      *)
        for dir in $LANGS; do
          [ -f "$TPL_DIR/$dir/$tpl" ] || {
            echo "missing $dir template: $tpl" >&2
            return 1
          }
        done
        ;;
    esac
  done < "$BATS_TEST_TMPDIR/rows"
}

@test "manifest_rows_are_well_formed" {
  local tpl out cond own extra
  manifest_rows > "$BATS_TEST_TMPDIR/rows"
  while read -r tpl out cond own extra; do
    if [ -z "$tpl" ] || [ -z "$out" ] || [ -z "$cond" ] || [ -z "$own" ]; then
      echo "row with fewer than 4 fields: $tpl" >&2
      return 1
    fi
    [ -z "$extra" ] || {
      echo "row with more than 4 fields: $tpl" >&2
      return 1
    }
    case "$cond" in always | claude | build) ;; *)
      echo "bad condition '$cond' for $tpl" >&2
      return 1
      ;;
    esac
    case "$own" in managed | seed | block) ;; *)
      echo "bad ownership '$own' for $tpl" >&2
      return 1
      ;;
    esac
    case "$out" in /* | *..*)
      echo "bad output path '$out'" >&2
      return 1
      ;;
    esac
  done < "$BATS_TEST_TMPDIR/rows"
}

@test "manifest_has_the_agreed_rows" {
  manifest_rows | tr -s ' \t' '  ' > "$BATS_TEST_TMPDIR/norm"
  [ "$(grep -c . "$BATS_TEST_TMPDIR/norm")" -eq 14 ]
  grep -q -x -F 'common:session-start.sh docs/ai/hooks/session-start.sh always managed' "$BATS_TEST_TMPDIR/norm"
  grep -q -x -F 'AGENTS.md.tmpl AGENTS.md always managed' "$BATS_TEST_TMPDIR/norm"
  grep -q -x -F 'CLAUDE.md.tmpl CLAUDE.md claude managed' "$BATS_TEST_TMPDIR/norm"
  grep -q -x -F 'ai-README.md.tmpl docs/ai/README.md always managed' "$BATS_TEST_TMPDIR/norm"
  grep -q -x -F 'STATUS.md.tmpl docs/ai/STATUS.md always seed' "$BATS_TEST_TMPDIR/norm"
  grep -q -x -F 'work-README.md.tmpl docs/ai/work/README.md always managed' "$BATS_TEST_TMPDIR/norm"
  grep -q -x -F 'decisions-template.md.tmpl docs/ai/decisions/_template.md always managed' "$BATS_TEST_TMPDIR/norm"
  grep -q -x -F 'questions-README.md.tmpl docs/ai/questions/README.md always seed' "$BATS_TEST_TMPDIR/norm"
  grep -q -x -F 'work-template.md.tmpl docs/ai/work/_template.md always managed' "$BATS_TEST_TMPDIR/norm"
  grep -q -x -F 'decisions-README.md.tmpl docs/ai/decisions/README.md always seed' "$BATS_TEST_TMPDIR/norm"
  grep -q -x -F 'questions-template.md.tmpl docs/ai/questions/_template.md always managed' "$BATS_TEST_TMPDIR/norm"
  grep -q -x -F 'specs-README.md.tmpl docs/specs/README.md build seed' "$BATS_TEST_TMPDIR/norm"
  grep -q -x -F 'plans-README.md.tmpl docs/plans/README.md build seed' "$BATS_TEST_TMPDIR/norm"
  grep -q -x -F 'common:gitattributes.block .gitattributes always block' "$BATS_TEST_TMPDIR/norm"
}

@test "en_and_ptbr_have_same_markers" {
  local name
  ls "$TPL_DIR/en" > "$BATS_TEST_TMPDIR/en.list"
  ls "$TPL_DIR/pt-BR" > "$BATS_TEST_TMPDIR/pt.list"
  [ -s "$BATS_TEST_TMPDIR/en.list" ]
  diff "$BATS_TEST_TMPDIR/en.list" "$BATS_TEST_TMPDIR/pt.list"
  while IFS= read -r name; do
    { grep -o '@@[^@]*@@' "$TPL_DIR/en/$name" || true; } | sort > "$BATS_TEST_TMPDIR/en.markers"
    { grep -o '@@[^@]*@@' "$TPL_DIR/pt-BR/$name" || true; } | sort > "$BATS_TEST_TMPDIR/pt.markers"
    diff "$BATS_TEST_TMPDIR/en.markers" "$BATS_TEST_TMPDIR/pt.markers" || {
      echo "marker mismatch in $name" >&2
      return 1
    }
    [ "$(grep -c '^## ' "$TPL_DIR/en/$name" || true)" = "$(grep -c '^## ' "$TPL_DIR/pt-BR/$name" || true)" ] || {
      echo "heading count mismatch in $name" >&2
      return 1
    }
    [ "$(wc -l < "$TPL_DIR/en/$name" | tr -d ' ')" = "$(wc -l < "$TPL_DIR/pt-BR/$name" | tr -d ' ')" ] || {
      echo "line count mismatch in $name" >&2
      return 1
    }
  done < "$BATS_TEST_TMPDIR/en.list"
}

@test "templates_are_lf_only_and_end_with_a_newline" {
  local dir f cr
  cr="$(printf '\r')"
  for dir in $LANGS common; do
    for f in "$TPL_DIR/$dir"/*; do
      [ -f "$f" ] || continue
      if LC_ALL=C grep -q "$cr" "$f"; then
        echo "CR byte in $f" >&2
        return 1
      fi
      [ -z "$(tail -c 1 "$f")" ] || {
        echo "no final newline in $f" >&2
        return 1
      }
    done
  done
}

@test "templates_have_no_personal_data_or_local_paths" {
  run grep -r -n -E '/Users/|/home/|[A-Za-z0-9._-]+@[A-Za-z0-9-]+\.[A-Za-z]+' "$TPL_DIR"
  [ "$status" -eq 1 ]
}

# spec_block <heading-line> <fence-open>: print the first fenced block after the heading in spec 05.
spec_block() {
  awk -v head="$1" -v open="$2" '
    $0 == head { inspec = 1; next }
    infence && $0 == "```" { infence = 0; done = 1; next }
    inspec && $0 == open && !infence && !done { infence = 1; next }
    infence { print }
  ' "$SPEC05"
}

@test "agents_md_en_is_the_spec_block" {
  spec_block '## `AGENTS.md`' '```markdown' > "$BATS_TEST_TMPDIR/agents.expected"
  [ -s "$BATS_TEST_TMPDIR/agents.expected" ]
  diff "$BATS_TEST_TMPDIR/agents.expected" "$TPL_DIR/en/AGENTS.md.tmpl"
}

@test "claude_md_en_is_the_spec_block" {
  spec_block '## `CLAUDE.md`' '```markdown' > "$BATS_TEST_TMPDIR/claude.expected"
  [ -s "$BATS_TEST_TMPDIR/claude.expected" ]
  diff "$BATS_TEST_TMPDIR/claude.expected" "$TPL_DIR/en/CLAUDE.md.tmpl"
}

@test "gitattributes_block_is_the_spec_block" {
  spec_block '## `.gitattributes` (block)' '```' > "$BATS_TEST_TMPDIR/ga.expected"
  [ -s "$BATS_TEST_TMPDIR/ga.expected" ]
  diff "$BATS_TEST_TMPDIR/ga.expected" "$TPL_DIR/common/gitattributes.block"
}

@test "agents_md_under_6kb_worst_case" {
  local lang size
  conf_worst_case
  for lang in $LANGS; do
    tpl_render "$lang" AGENTS.md.tmpl
    [ "$status" -eq 0 ]
    size="$(out_size)"
    echo "AGENTS.md $lang worst case: $size bytes" >&3
    [ "$size" -le 6144 ]
    [ "$(printf '%s\n' "$output" | grep -c -F -e '   - Item ')" -eq 20 ]
  done
}

@test "agents_md_size_with_markdown_specials_is_recorded" {
  local lang l size
  conf_all_on
  conf_drop production
  conf_drop forbid_rule
  for l in a b c d e f g h i j; do
    conf_add "production = $(printf '%s' "Item $l *prod* [host] <x> | a_b ~c~ \`d\` #1 live database and its replicas, queues and backups of the project. Never touch it." | cut -c1-120)"
    conf_add "forbid_rule = $(printf '%s' "Item $l *rule* [see] <x> | a_b ~c~ \`d\` #1 never migrate, drop or truncate tables of the shared database without approval. Ask." | cut -c1-120)"
  done
  for lang in $LANGS; do
    tpl_render "$lang" AGENTS.md.tmpl
    [ "$status" -eq 0 ]
    size="$(out_size)"
    echo "AGENTS.md $lang specials case: $size bytes" >&3
    [ "$size" -gt 0 ]
  done
}

@test "agents_md_every_session_is_section_3_in_both_languages" {
  local lang mode
  for mode in on off; do
    if [ "$mode" = on ]; then conf_all_on; else conf_all_off; fi
    for lang in $LANGS; do
      tpl_render "$lang" AGENTS.md.tmpl
      [ "$status" -eq 0 ]
      # The session-start hook points to "section 3" in every language: the third heading, and the
      # only one numbered 3, is the every-session section.
      [ "$(printf '%s\n' "$output" | grep -c '^## 3\. ')" -eq 1 ]
      [ "$(printf '%s\n' "$output" | grep '^## ' | sed -n 3p | cut -c1-5)" = "## 3." ]
      printf '%s\n' "$output" | grep '^## ' | sed -n 1p | grep -q '^## 1\. '
      printf '%s\n' "$output" | grep '^## ' | sed -n 2p | grep -q '^## 2\. '
    done
  done
}

@test "readme_slug_examples_match_dcb_slug" {
  local lang tpl ex slug
  conf_all_on
  for lang in $LANGS; do
    for tpl in ai-README.md.tmpl work-README.md.tmpl; do
      tpl_render "$lang" "$tpl"
      [ "$status" -eq 0 ]
      # Every "`branch` → `...file.md`" example in the text must be what dcb_slug produces.
      printf '%s\n' "$output" | grep -c -F 'fix/correção-login' | grep -q -v '^0$'
      printf '%s\n' "$output" | grep -o '`[a-z]*/[^`]*` → `[^`]*\.md`' > "$BATS_TEST_TMPDIR/examples"
      [ "$(wc -l < "$BATS_TEST_TMPDIR/examples" | tr -d ' ')" -ge 2 ]
      while IFS= read -r ex; do
        branch="${ex#\`}"
        branch="${branch%%\`*}"
        file="${ex##* → \`}"
        file="${file%\`}"
        slug="$("$DCB_SH" -c '. "$1/scripts/lib/common.sh"; dcb_slug "$2"' sh "$SKILL_DIR" "$branch")"
        [ "${file##*/}" = "$slug.md" ] || {
          echo "$lang $tpl: $branch -> $file, dcb_slug says $slug" >&2
          return 1
        }
      done < "$BATS_TEST_TMPDIR/examples"
    done
  done
}

@test "templates_never_use_branch_as_work_file_name" {
  local lang
  conf_all_on
  for lang in $LANGS; do
    tpl_render "$lang" AGENTS.md.tmpl
    lack_re 'work/<branch>'
    printf '%s\n' "$output" | grep -q -F 'docs/ai/work/<slug>.md'
  done
}

@test "readme_under_8kb" {
  local lang size
  conf_worst_case
  for lang in $LANGS; do
    tpl_render "$lang" ai-README.md.tmpl
    [ "$status" -eq 0 ]
    size="$(out_size)"
    echo "docs/ai/README.md $lang all on: $size bytes" >&3
    [ "$size" -le 8192 ]
    [ "$(printf '%s\n' "$output" | grep -c '^## ')" -eq 11 ]
  done
}

@test "readme_conditional_sections_follow_the_policy" {
  local lang on off
  for lang in $LANGS; do
    conf_all_on
    tpl_render "$lang" ai-README.md.tmpl
    [ "$status" -eq 0 ]
    on="$(out_lines)"
    printf '%s\n' "$output" | grep -q -F 'git config core.hooksPath .githooks'
    printf '%s\n' "$output" | grep -q -F 'fix--double-refund.md'
    printf '%s\n' "$output" | grep -q -F 'awaiting-approval'
    printf '%s\n' "$output" | grep -q -F -e '--no-ff'
    conf_all_off
    tpl_render "$lang" ai-README.md.tmpl
    [ "$status" -eq 0 ]
    off="$(out_lines)"
    # Sections 9 to 11 (team, build, git hooks) disappear whole: heading and body.
    [ "$(printf '%s\n' "$output" | grep -c '^## ')" -eq 8 ]
    lack_re 'core\.hooksPath'
    [ "$off" -lt "$on" ]
  done
}

@test "every_template_renders_with_all_conditions_on" {
  local lang name
  conf_worst_case
  for lang in $LANGS; do
    ls "$TPL_DIR/$lang" > "$BATS_TEST_TMPDIR/list"
    while IFS= read -r name; do
      tpl_render "$lang" "$name"
      [ "$status" -eq 0 ] || {
        echo "render failed: $lang/$name" >&2
        echo "$output" >&2
        return 1
      }
      if printf '%s\n' "$output" | grep -q -F '@@'; then
        echo "stray @@ in $lang/$name" >&2
        return 1
      fi
    done < "$BATS_TEST_TMPDIR/list"
  done
}

@test "every_template_renders_with_all_conditions_off" {
  local lang name
  conf_all_off
  for lang in $LANGS; do
    ls "$TPL_DIR/$lang" > "$BATS_TEST_TMPDIR/list"
    while IFS= read -r name; do
      tpl_render "$lang" "$name"
      [ "$status" -eq 0 ] || {
        echo "render failed: $lang/$name" >&2
        echo "$output" >&2
        return 1
      }
      if printf '%s\n' "$output" | grep -q -F '@@'; then
        echo "stray @@ in $lang/$name" >&2
        return 1
      fi
    done < "$BATS_TEST_TMPDIR/list"
  done
}

@test "agents_md_all_off_drops_lists_and_the_specs_row" {
  local lang
  conf_all_off
  for lang in $LANGS; do
    tpl_render "$lang" AGENTS.md.tmpl
    [ "$status" -eq 0 ]
    lack_re '^   - '
    lack_re '^\| Specs / '
    case "$lang" in
      pt-BR) printf '%s\n' "$output" | grep -q -F "as verificações do projeto (nenhuma configurada ainda: pergunte)" ;;
      *) printf '%s\n' "$output" | grep -q -F "the project's checks (none configured yet: ask)" ;;
    esac
  done
}

@test "claude_md_contains_the_agents_import" {
  local lang
  conf_all_on
  for lang in $LANGS; do
    tpl_render "$lang" CLAUDE.md.tmpl
    [ "$status" -eq 0 ]
    need '@AGENTS.md'
  done
}

@test "work_template_keeps_the_next_step_heading_in_both_languages" {
  local lang
  conf_all_on
  for lang in $LANGS; do
    tpl_render "$lang" work-template.md.tmpl
    [ "$status" -eq 0 ]
    need '## Next step (exact)'
    printf "%s\n" "$output" | grep -q -F -e in-progress
  done
}

@test "agents_md_renders_the_policy_values" {
  local lang
  conf_all_on
  for lang in $LANGS; do
    tpl_render "$lang" AGENTS.md.tmpl
    [ "$status" -eq 0 ]
    printf '%s\n' "$output" | grep -q -F -e '`integration/next-major-release-candidate`'
    printf '%s\n' "$output" | grep -q -F -e '`release/long-term-support-stable-2026`'
    printf '%s\n' "$output" | grep -q -F -e '`make verify`'
    printf '%s\n' "$output" | grep -q -F -e '| Specs / '
  done
}

# conf_combo <team|solo> <build|maintenance> <yes|no>: all-off policy with the three switches set.
conf_combo() {
  conf_all_off
  conf_drop team
  conf_drop mode
  conf_drop git_hooks
  conf_add "team = $1"
  conf_add "mode = $2"
  conf_add "git_hooks = $3"
}

@test "agents_md_blank_line_precedes_the_forbid_rule_list" {
  local lang marker
  conf_all_on
  for lang in $LANGS; do
    case "$lang" in en) marker='   Also never:' ;; *) marker='   Além disso, nunca:' ;; esac
    tpl_render "$lang" AGENTS.md.tmpl
    [ "$status" -eq 0 ]
    printf '%s\n' "$output" | awk -v m="$marker" '
      $0 == m { found = 1; if (prev != "") bad = 1 }
      { prev = $0 }
      END { exit (found && !bad) ? 0 : 1 }'
  done
}

@test "readme_never_ends_with_an_empty_line_in_any_combination" {
  local lang team build hooks last
  for lang in $LANGS; do
    for team in team solo; do
      for build in build maintenance; do
        for hooks in yes no; do
          conf_combo "$team" "$build" "$hooks"
          run "$DCB_SH" "$SKILL_DIR/scripts/render.sh" "$TPL_DIR/$lang/ai-README.md.tmpl" "$CONF" > /dev/null
          [ "$status" -eq 0 ]
          "$DCB_SH" "$SKILL_DIR/scripts/render.sh" "$TPL_DIR/$lang/ai-README.md.tmpl" "$CONF" > "$BATS_TEST_TMPDIR/readme.out"
          last="$(tail -n 1 "$BATS_TEST_TMPDIR/readme.out")"
          [ -n "$last" ] || {
            echo "README ends with an empty line: $lang $team $build $hooks" >&2
            return 1
          }
          # No doubled blank lines either.
          [ "$(awk 'NF == 0 && prev == 1 { n++ } { prev = NF == 0 } END { print n + 0 }' "$BATS_TEST_TMPDIR/readme.out")" -eq 0 ]
        done
      done
    done
  done
}

@test "readme_mixed_policy_team_on_build_off_hooks_off" {
  local lang
  conf_combo team maintenance no
  for lang in $LANGS; do
    tpl_render "$lang" ai-README.md.tmpl
    [ "$status" -eq 0 ]
    [ "$(printf '%s\n' "$output" | grep -c '^## ')" -eq 9 ]
    lack_re 'core\.hooksPath'
    lack_re 'E0'
    printf '%s\n' "$output" | grep -q -F 'awaiting-approval'
  done
}

@test "readme_hooks_section_checks_the_global_setting_and_asks_the_owner" {
  local lang
  conf_all_on
  for lang in $LANGS; do
    tpl_render "$lang" ai-README.md.tmpl
    [ "$status" -eq 0 ]
    printf '%s\n' "$output" | grep -q -F 'git config --get core.hooksPath'
    printf '%s\n' "$output" | grep -q -F 'Maria Fernanda'
    case "$lang" in
      en) printf '%s\n' "$output" | grep -q -F 'do not override it: ask Maria' ;;
      *) printf '%s\n' "$output" | grep -q -F 'não o sobrescreva: pergunte antes a Maria' ;;
    esac
  done
}

@test "ptbr_readme_accepts_both_approval_words" {
  conf_all_on
  tpl_render pt-BR ai-README.md.tmpl
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | grep -c -F '"aprovado" (ou "approved")')" -eq 2 ]
}

@test "ptbr_work_template_keeps_english_keys" {
  conf_all_on
  tpl_render pt-BR work-template.md.tmpl
  [ "$status" -eq 0 ]
  need '- Type: <feat|fix|chore|docs|refactor|test>'
  need '- State: in-progress'
  need '- Started: YYYY-MM-DD'
}
