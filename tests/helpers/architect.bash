# Helper for the dcb-architect tests. Loaded with: load ../helpers/architect (after load
# ../helpers/common). Bash only (bats). Avoid bash-4-only features: macOS may run bats under bash 3.2.

ARCH_DIR="$DCB_REPO_ROOT/skills/dcb-architect"
ARCH_FIXTURES="$DCB_TESTS_DIR/fixtures/architect"
export ARCH_DIR ARCH_FIXTURES

# arch_awk FILE ARG...: run awk with ARG... on a description, with the date and commit of the
# expected files.
arch_awk() {
  local file="$1"
  shift
  DCB_MAP_DATE=2026-01-15 DCB_MAP_COMMIT=abc1234 LC_ALL=C awk "$@" < "$file"
}

# arch_page FILE: the HTML page of a description. arch_mermaid FILE: its Mermaid text.
arch_page() {
  arch_awk "$1" -f "$ARCH_DIR/scripts/lib/map.awk"
}

arch_mermaid() {
  DCB_MAP_FORMAT=mermaid arch_awk "$1" -f "$ARCH_DIR/scripts/lib/map.awk" -f "$ARCH_DIR/scripts/lib/mermaid.awk"
}

# arch_script NAME ARG...: run a dcb-architect script with the shell under test.
arch_script() {
  local name="$1"
  shift
  run --separate-stderr "$DCB_SH" "$ARCH_DIR/scripts/$name" "$@"
}

# arch_design PATH [COMMIT [STATUS [USE]]]: write a design document with a valid head in $REPO.
arch_design() {
  local commit="${2:-none}" status="${3:-draft}" use="${4:-change}"
  case $1 in */*) mkdir -p "$REPO/${1%/*}" || return 1 ;; esac
  printf '%s\n' '# Design' '' '<!-- dcb-architect:design -->' "- Status: $status" "- Use: $use" \
    '- Date: 2026-01-15' "- Read at: $commit" '' > "$REPO/$1"
}
