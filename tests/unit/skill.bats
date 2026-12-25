#!/usr/bin/env bats

setup() {
    skills=("$BATS_TEST_DIRNAME"/../../skills/dcb-*)
    [ -d "${skills[0]}" ]
}

skill_frontmatter() {
    tr -d '\r' < "$1/SKILL.md" | awk 'NR == 1 { if ($0 != "---") exit 1; next }
        /^---$/ { closed = 1; exit } { print } END { if (!closed) exit 1 }'
}

@test "skill_md_under_500_lines" {
    for skill in "${skills[@]}"; do
        [ -f "$skill/SKILL.md" ] || return 1
        [ "$(awk 'END { print NR }' "$skill/SKILL.md")" -le 500 ] || return 1
    done
}

@test "skill_description_starts_with_use_when_and_fits" {
    for skill in "${skills[@]}"; do
        frontmatter=$(skill_frontmatter "$skill") || return 1
        name=$(printf '%s\n' "$frontmatter" | sed -n 's/^name: //p')
        description=$(printf '%s\n' "$frontmatter" | sed -n 's/^description: //p')
        [ "$name" = "${skill##*/}" ] || return 1
        [[ "$description" == "Use when "* ]] || return 1
        [ "${#description}" -le 1024 ] || return 1
    done
}

@test "skill_frontmatter_is_plain_yaml" {
    # An unquoted YAML value with ": " or a final ":" is refused by a strict parser; " #" cuts it.
    for skill in "${skills[@]}"; do
        frontmatter=$(skill_frontmatter "$skill") || return 1
        for key in name description; do
            value=$(printf '%s\n' "$frontmatter" | sed -n "s/^$key: //p")
            case $value in
                *': '* | *' #'* | *:) echo "${skill##*/}: $key is not a plain YAML value"; return 1 ;;
            esac
        done
    done
}

@test "skill_version_matches_VERSION" {
    for skill in "${skills[@]}"; do
        frontmatter=$(skill_frontmatter "$skill") || return 1
        version=$(printf '%s\n' "$frontmatter" | awk '/^metadata:$/ { meta=1; next }
            /^[^ ]/ { meta=0 } meta && /^  version: / { print $2 }')
        [ -n "$version" ] && [ "$version" = "$(tr -d '\r' < "$skill/VERSION")" ] || return 1
    done
}

@test "skill_references_exist" {
    for skill in "${skills[@]}"; do
        links=$(grep -Eo '\]\([^)]+\)' "$skill/SKILL.md" | sed 's/^](//;s/)$//')
        while IFS= read -r link; do
            [ -z "$link" ] || [ -f "$skill/${link%%#*}" ] || return 1
        done <<< "$links"
    done
}

# skill_scripts_ok DIR: the scripts that DIR/SKILL.md names and the scripts of DIR agree.
skill_scripts_ok() {
    local skill=$1 scripts script
    scripts=$(grep -Eo 'scripts/[[:alnum:]_./-]+\.sh' "$skill/SKILL.md") || true
    if [ ! -d "$skill/scripts" ]; then
        [ -z "$scripts" ]
        return
    fi
    [ -n "$scripts" ] || return 1
    while IFS= read -r script; do
        [ -f "$skill/$script" ] || return 1
    done <<< "$scripts"
}

@test "skill_scripts_referenced_exist" {
    for skill in "${skills[@]}"; do
        skill_scripts_ok "$skill" || return 1
    done
}

# scripts_case NAME SCRIPT NAMED: a skill folder whose SKILL.md names NAMED and that holds SCRIPT.
# An empty argument means none.
scripts_case() {
    local dir="$BATS_TEST_TMPDIR/$1"
    mkdir -p "$dir"
    printf 'Run %s\n' "${3:-nothing}" > "$dir/SKILL.md"
    if [ -n "$2" ]; then
        mkdir -p "$dir/${2%/*}"
        : > "$dir/$2"
    fi
    run skill_scripts_ok "$dir"
}

@test "skill_scripts_rule" {
    scripts_case exists_named scripts/a.sh scripts/a.sh
    [ "$status" -eq 0 ]
    scripts_case exists_unnamed scripts/a.sh ''
    [ "$status" -ne 0 ]
    scripts_case other_named scripts/a.sh scripts/b.sh
    [ "$status" -ne 0 ]
    scripts_case none_unnamed '' ''
    [ "$status" -eq 0 ]
    scripts_case none_named '' scripts/a.sh
    [ "$status" -ne 0 ]
}

@test "skill_links_every_reference_file" {
    for skill in "${skills[@]}"; do
        for ref in "$skill"/references/*.md; do
            [ -f "$ref" ] || continue
            grep -Fq "](references/${ref##*/})" "$skill/SKILL.md" || return 1
        done
    done
}

@test "skill_names_every_user_facing_script" {
    for skill in "${skills[@]}"; do
        for path in "$skill"/scripts/*.sh; do
            [ -f "$path" ] || continue
            case ${path##*/} in
                gen-*.sh|render.sh) continue ;; # Internal setup generators.
            esac
            grep -Fq "scripts/${path##*/}" "$skill/SKILL.md" || return 1
        done
    done
}
