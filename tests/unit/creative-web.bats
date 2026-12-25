#!/usr/bin/env bats
# Unit tests for the dcb-creative-web skill folder: text only, no scripts.

load ../helpers/common

CREATIVE_WEB_DIR="$DCB_REPO_ROOT/skills/dcb-creative-web"

@test "creative_web_is_text_only" {
  local file
  [ -f "$CREATIVE_WEB_DIR/SKILL.md" ] || return 1
  [ -f "$CREATIVE_WEB_DIR/VERSION" ] || return 1
  cd "$CREATIVE_WEB_DIR"
  while IFS= read -r file; do
    case $file in
      ./SKILL.md | ./VERSION) ;;
      ./references/*/*) echo "unexpected file: $file"; return 1 ;;
      ./references/*.md) ;;
      *) echo "unexpected file: $file"; return 1 ;;
    esac
  done <<< "$(find . ! -type d)"
}
