#!/usr/bin/env bats
# README.md, README.pt-BR.md and docs/guide.md: links that exist, and images up to date.

load ../helpers/common

ROOT_DIR="$DCB_TESTS_DIR/.."

# local_links <file>: every link and image of the file that is not an address, one per line.
local_links() {
  grep -oE '\]\([^)]+\)|(href|src|srcset)="[^"]+"' "$1" |
    sed -e 's/^](//' -e 's/)$//' -e 's/^[a-z]*="//' -e 's/"$//' | grep -vE '^(https?:|mailto:)'
}

# anchors <file>: the anchor GitHub gives to each heading.
anchors() {
  sed -n 's/^##* //p' "$1" | tr '[:upper:]' '[:lower:]' | sed -e 's/[^a-z0-9 _-]//g' -e 's/ /-/g'
}

@test "readme_links_exist" {
  for file in README.md README.pt-BR.md docs/guide.md; do
    dir="$ROOT_DIR/$file"
    dir="${dir%/*}"
    local_links "$ROOT_DIR/$file" > "$BATS_TEST_TMPDIR/links"
    [ -s "$BATS_TEST_TMPDIR/links" ]
    while IFS= read -r link; do
      path="${link%%#*}"
      target="$dir/$path"
      [ -n "$path" ] || target="$ROOT_DIR/$file"
      [ -e "$target" ] || { echo "$file: broken link: $link"; false; }
      case $link in
        *.md#*)
          anchors "$target" | grep -qxF -e "${link#*#}" || { echo "$file: no such heading: $link"; false; }
          ;;
      esac
    done < "$BATS_TEST_TMPDIR/links"
  done
}

@test "readme_translation_has_the_same_parts" {
  for file in README.md README.pt-BR.md; do
    grep -oE '^(#+|\||-) |^(```|<img|    <img)|\]\([^)]+\)' "$ROOT_DIR/$file" > "$BATS_TEST_TMPDIR/$file.parts"
  done
  diff "$BATS_TEST_TMPDIR/README.md.parts" "$BATS_TEST_TMPDIR/README.pt-BR.md.parts"
}

@test "readme_names_every_skill" {
  for dir in "$ROOT_DIR"/skills/dcb-*; do
    for file in README.md README.pt-BR.md; do
      grep -qF -e "[\`${dir##*/}\`]" "$ROOT_DIR/$file" || { echo "$file: missing ${dir##*/}"; false; }
    done
  done
}

@test "readme_images_match_the_generator" {
  command -v python3 > /dev/null || skip "python3 not found"
  mkdir "$BATS_TEST_TMPDIR/images"
  python3 "$ROOT_DIR/docs/assets/readme/build.py" "$BATS_TEST_TMPDIR/images"
  for image in "$ROOT_DIR"/docs/assets/readme/*.svg; do
    cmp "$image" "$BATS_TEST_TMPDIR/images/${image##*/}"
  done
  [ "$(ls "$BATS_TEST_TMPDIR/images" | wc -l)" -eq "$(ls "$ROOT_DIR"/docs/assets/readme/*.svg | wc -l)" ]
}

@test "readme_images_hold_no_script_or_external_file" {
  for image in "$ROOT_DIR"/docs/assets/readme/*.svg; do
    if grep -E '<script|<foreignObject|href=|url\(|@import' "$image"; then false; fi
    grep -q 'prefers-reduced-motion' "$image"
  done
}
