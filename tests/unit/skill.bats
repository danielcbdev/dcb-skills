#!/usr/bin/env bats

setup() {
    cd "$BATS_TEST_DIRNAME/../../skills/dcb-ai-setup" || return 1
    [ -f SKILL.md ] || return 1
    frontmatter=$(tr -d '\r' < SKILL.md | awk 'NR == 1 { if ($0 != "---") exit 1; next }
        /^---$/ { closed = 1; exit } { print } END { if (!closed) exit 1 }')
}

@test "skill_md_under_500_lines" {
    [ "$(awk 'END { print NR }' SKILL.md)" -le 500 ]
}

@test "skill_description_starts_with_use_when_and_fits" {
    description=$(printf '%s\n' "$frontmatter" | sed -n 's/^description: //p')
    [[ "$description" == "Use when "* ]]
    [ "${#description}" -le 1024 ]
}

@test "skill_version_matches_VERSION" {
    version=$(printf '%s\n' "$frontmatter" | awk '/^metadata:$/ { meta=1; next }
        /^[^ ]/ { meta=0 } meta && /^  version: / { print $2 }')
    [ "$version" = "$(tr -d '\r' < VERSION)" ]
}

@test "skill_references_exist" {
    links=$(grep -Eo '\]\([^)]+\)' SKILL.md | sed 's/^](//;s/)$//')
    [ -n "$links" ]
    while IFS= read -r link; do
        [ -f "${link%%#*}" ] || return 1
    done <<< "$links"
}

@test "skill_scripts_referenced_exist" {
    scripts=$(grep -Eo 'scripts/[[:alnum:]_./-]+\.sh' SKILL.md)
    while IFS= read -r script; do
        [ -f "$script" ] || return 1
    done <<< "$scripts"
}

@test "skill_links_every_reference_file" {
    for ref in agents interview migration production-tools security; do
        grep -Fq "](references/$ref.md)" SKILL.md || return 1
    done
}

@test "skill_names_every_user_facing_script" {
    for script in detect inspect-host policy-write stage apply branch verify commit; do
        grep -Fq "scripts/$script.sh" SKILL.md || return 1
    done
}
