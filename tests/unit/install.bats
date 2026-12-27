#!/usr/bin/env bats

load ../helpers/common

# The repository copy lives under a path with a space (Windows profiles do), and HOME is a fake
# home: install.sh never touches the real one.
setup() {
  make_fake_home
  unset CODEX_HOME DCB_UNAME
  REPO="$BATS_TEST_TMPDIR/repo dir/dcb-skills"
  mkdir -p "$REPO/skills"
  cp "$DCB_REPO_ROOT/install.sh" "$REPO/install.sh"
  cp -R "$DCB_REPO_ROOT/skills/dcb-ai-setup" "$REPO/skills/"
  REAL="$(cd -P "$REPO" && pwd -P)"
  SKILL=dcb-ai-setup
  mkdir -p "$HOME/.claude" "$HOME/.codex" "$HOME/.cursor"
}

inst() {
  run "$DCB_SH" "$REPO/install.sh" "$@"
}

# The symlink at $1 resolves to this repository's skill.
points_to_repo() {
  [ -L "$1" ] && [ "$(cd -P "$1" && pwd -P)" = "$REAL/skills/$SKILL" ]
}

@test "install_links_on_unix" {
  export DCB_UNAME=Linux
  inst install
  [ "$status" -eq 0 ]
  points_to_repo "$HOME/.claude/skills/$SKILL"
  points_to_repo "$HOME/.codex/skills/$SKILL"
  points_to_repo "$HOME/.cursor/skills/$SKILL"
  need "claude $SKILL installed $HOME/.claude/skills/$SKILL"
  # A second run keeps the links and reports an update.
  inst install
  [ "$status" -eq 0 ]
  need "claude $SKILL updated $HOME/.claude/skills/$SKILL"
  points_to_repo "$HOME/.claude/skills/$SKILL"
}

@test "install_copies_on_windows" {
  export DCB_UNAME=MINGW64_NT-10.0
  inst install --agent claude
  [ "$status" -eq 0 ]
  t="$HOME/.claude/skills/$SKILL"
  [ -d "$t" ]
  ! [ -L "$t" ] || false
  [ -f "$t/SKILL.md" ]
  [ -f "$t/.dcb-skills-install" ]
  grep -q -x -F "source=$REAL" "$t/.dcb-skills-install"
  grep -q -x -F "version=$(cat "$REPO/skills/$SKILL/VERSION")" "$t/.dcb-skills-install"
  need "claude $SKILL installed $t"
  for u in MSYS_NT-10.0 CYGWIN_NT-10.0; do
    rm -rf "$t"
    DCB_UNAME=$u inst install --agent claude
    [ -f "$t/.dcb-skills-install" ]
  done
}

@test "install_refuses_foreign_dir" {
  export DCB_UNAME=Linux
  t="$HOME/.claude/skills/$SKILL"
  mkdir -p "$t"
  printf '%s\n' mine > "$t/SKILL.md"
  inst install --agent claude
  [ "$status" -ne 0 ]
  echo "$output" | grep -F "claude $SKILL refused $t"
  [ "$(cat "$t/SKILL.md")" = mine ]
  ! [ -L "$t" ] || false
  # A plain file in the way is refused too, and uninstall leaves both alone.
  rm -rf "$t"
  printf '%s\n' file > "$t"
  inst install --agent claude
  [ "$status" -ne 0 ]
  [ "$(cat "$t")" = file ]
  inst uninstall --agent claude
  [ "$(cat "$t")" = file ]
}

@test "install_only_detected_agents" {
  export DCB_UNAME=Linux
  rm -rf "$HOME/.codex" "$HOME/.cursor"
  inst install
  [ "$status" -eq 0 ]
  points_to_repo "$HOME/.claude/skills/$SKILL"
  [ ! -e "$HOME/.codex" ]
  [ ! -e "$HOME/.cursor" ]
  need "codex $SKILL skipped $HOME/.codex/skills/$SKILL"
  need "cursor $SKILL skipped $HOME/.cursor/skills/$SKILL"
  # Asking for one undetected agent by name does not create its folder either.
  inst install --agent cursor
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.cursor" ]
  need "cursor $SKILL skipped $HOME/.cursor/skills/$SKILL"
}

@test "install_dry_run_lists_each_skill_for_each_agent" {
  cp -R "$DCB_REPO_ROOT/skills/dcb-resume" "$DCB_REPO_ROOT/skills/dcb-handoff" \
    "$DCB_REPO_ROOT/skills/dcb-decide" "$DCB_REPO_ROOT/skills/dcb-ship" \
    "$DCB_REPO_ROOT/skills/dcb-learn" "$DCB_REPO_ROOT/skills/dcb-architect" \
    "$DCB_REPO_ROOT/skills/dcb-creative-web" "$REPO/skills/"
  find "$HOME" | sort > "$BATS_TEST_TMPDIR/before"
  inst install --dry-run
  [ "$status" -eq 0 ]
  for agent in claude codex cursor; do
    for skill in dcb-ai-setup dcb-resume dcb-handoff dcb-decide dcb-ship dcb-learn dcb-architect \
      dcb-creative-web; do
      need "$agent $skill installed $HOME/.$agent/skills/$skill"
    done
  done
  find "$HOME" | sort > "$BATS_TEST_TMPDIR/after"
  cmp "$BATS_TEST_TMPDIR/before" "$BATS_TEST_TMPDIR/after"
}

@test "install_dry_run_changes_nothing" {
  export DCB_UNAME=Linux
  find "$HOME" | sort > "$BATS_TEST_TMPDIR/before"
  inst install --dry-run
  [ "$status" -eq 0 ]
  find "$HOME" | sort > "$BATS_TEST_TMPDIR/after"
  cmp "$BATS_TEST_TMPDIR/before" "$BATS_TEST_TMPDIR/after"
  echo "$output" | grep -F "claude $SKILL installed"
  echo "$output" | grep -i "dry-run"
  # Dry run of uninstall and of a Windows copy change nothing either.
  inst install
  find "$HOME" | sort > "$BATS_TEST_TMPDIR/before"
  inst uninstall --dry-run
  [ "$status" -eq 0 ]
  echo "$output" | grep -F "claude $SKILL removed"
  find "$HOME" | sort > "$BATS_TEST_TMPDIR/after"
  cmp "$BATS_TEST_TMPDIR/before" "$BATS_TEST_TMPDIR/after"
  DCB_UNAME=MINGW64_NT-10.0 inst install --dry-run
  find "$HOME" | sort > "$BATS_TEST_TMPDIR/after"
  cmp "$BATS_TEST_TMPDIR/before" "$BATS_TEST_TMPDIR/after"
}

@test "uninstall_removes_only_ours" {
  export DCB_UNAME=Linux
  inst install
  mkdir -p "$HOME/.claude/skills/dcb-other"
  printf '%s\n' keep > "$HOME/.claude/skills/dcb-other/SKILL.md"
  mkdir -p "$HOME/.claude/skills/not-dcb"
  inst uninstall
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.claude/skills/$SKILL" ]
  [ ! -L "$HOME/.claude/skills/$SKILL" ]
  [ ! -L "$HOME/.codex/skills/$SKILL" ]
  [ "$(cat "$HOME/.claude/skills/dcb-other/SKILL.md")" = keep ]
  [ -d "$HOME/.claude/skills/not-dcb" ]
  need "claude $SKILL removed $HOME/.claude/skills/$SKILL"
  # Nothing of ours left: absent.
  inst uninstall
  need "claude $SKILL absent $HOME/.claude/skills/$SKILL"
  # A foreign skill with our name is not removed.
  mkdir "$HOME/.claude/skills/$SKILL"
  inst uninstall --agent claude
  [ -d "$HOME/.claude/skills/$SKILL" ]
  echo "$output" | grep -F "claude $SKILL refused"
}

@test "uninstall_removes_marked_copy" {
  export DCB_UNAME=MINGW64_NT-10.0
  inst install --agent claude
  [ -f "$HOME/.claude/skills/$SKILL/.dcb-skills-install" ]
  inst uninstall --agent claude
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.claude/skills/$SKILL" ]
  need "claude $SKILL removed $HOME/.claude/skills/$SKILL"
}

@test "install_status_table" {
  export DCB_UNAME=Linux
  rm -rf "$HOME/.cursor"
  inst install --agent claude
  mkdir -p "$HOME/.codex/skills/$SKILL"
  inst status
  [ "$status" -eq 0 ]
  need "claude $SKILL installed $HOME/.claude/skills/$SKILL"
  echo "$output" | grep -F "codex $SKILL refused $HOME/.codex/skills/$SKILL"
  need "cursor $SKILL skipped $HOME/.cursor/skills/$SKILL"
  # status changes nothing
  [ -d "$HOME/.codex/skills/$SKILL" ]
  rmdir "$HOME/.codex/skills/$SKILL"
  inst status
  need "codex $SKILL absent $HOME/.codex/skills/$SKILL"
}

@test "install_creates_only_skills_dir" {
  export DCB_UNAME=Linux
  rm -rf "$HOME/.codex" "$HOME/.cursor"
  [ ! -e "$HOME/.claude/skills" ]
  inst install
  [ "$status" -eq 0 ]
  [ -d "$HOME/.claude/skills" ]
  # Inside the agent folder only skills/ and our link appeared.
  [ "$(find "$HOME/.claude" -mindepth 1 | wc -l | tr -d ' ')" = 2 ]
  # Nothing else in HOME appeared.
  [ "$(find "$HOME" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ')" = 1 ]
}

@test "install_replaces_own_dangling_link" {
  export DCB_UNAME=Linux
  mkdir -p "$HOME/.claude/skills"
  ln -s "$BATS_TEST_TMPDIR/old clone/skills/$SKILL" "$HOME/.claude/skills/$SKILL"
  [ ! -e "$HOME/.claude/skills/$SKILL" ]
  inst install --agent claude
  [ "$status" -eq 0 ]
  points_to_repo "$HOME/.claude/skills/$SKILL"
  need "claude $SKILL updated $HOME/.claude/skills/$SKILL"
}

@test "install_refuses_foreign_link" {
  export DCB_UNAME=Linux
  mkdir -p "$HOME/.claude/skills" "$BATS_TEST_TMPDIR/elsewhere"
  # Dangling link to a path that is not <something>/skills/<skill>.
  ln -s "$BATS_TEST_TMPDIR/elsewhere/gone" "$HOME/.claude/skills/$SKILL"
  inst install --agent claude
  [ "$status" -ne 0 ]
  echo "$output" | grep -F "claude $SKILL refused"
  [ -L "$HOME/.claude/skills/$SKILL" ]
  # A live link into another checkout is refused too, and uninstall keeps it.
  rm "$HOME/.claude/skills/$SKILL"
  mkdir -p "$BATS_TEST_TMPDIR/other clone/skills/$SKILL"
  ln -s "$BATS_TEST_TMPDIR/other clone/skills/$SKILL" "$HOME/.claude/skills/$SKILL"
  inst install --agent claude
  [ "$status" -ne 0 ]
  echo "$output" | grep -F "claude $SKILL refused"
  inst uninstall --agent claude
  [ -L "$HOME/.claude/skills/$SKILL" ]
  [ -d "$BATS_TEST_TMPDIR/other clone/skills/$SKILL" ]
  # A link to a file with our skill's name is not ours either.
  rm "$HOME/.claude/skills/$SKILL"
  printf '%s\n' x > "$BATS_TEST_TMPDIR/$SKILL"
  ln -s "$BATS_TEST_TMPDIR/$SKILL" "$HOME/.claude/skills/$SKILL"
  inst install --agent claude
  [ "$status" -ne 0 ]
  [ "$(cat "$BATS_TEST_TMPDIR/$SKILL")" = x ]
}

@test "install_respects_codex_home" {
  export DCB_UNAME=Linux
  export CODEX_HOME="$BATS_TEST_TMPDIR/custom codex"
  mkdir -p "$CODEX_HOME"
  rm -rf "$HOME/.codex"
  inst install --agent codex
  [ "$status" -eq 0 ]
  points_to_repo "$CODEX_HOME/skills/$SKILL"
  [ ! -e "$HOME/.codex" ]
  need "codex $SKILL installed $CODEX_HOME/skills/$SKILL"
  # CODEX_HOME set but missing: not detected, even when ~/.codex exists; nothing is created.
  mkdir -p "$HOME/.codex"
  export CODEX_HOME="$BATS_TEST_TMPDIR/missing codex"
  inst install --agent codex
  [ "$status" -eq 0 ]
  [ ! -e "$CODEX_HOME" ]
  [ ! -e "$HOME/.codex/skills" ]
  need "codex $SKILL skipped $CODEX_HOME/skills/$SKILL"
}

@test "install_windows_update_warns_local_changes" {
  export DCB_UNAME=MINGW64_NT-10.0
  t="$HOME/.claude/skills/$SKILL"
  inst install --agent claude
  # Untouched copy: update without warning.
  inst install --agent claude
  [ "$status" -eq 0 ]
  need "claude $SKILL updated $t"
  ! echo "$output" | grep -i "local changes" || false
  # Modified copy: replaced, and the installer says so.
  printf '%s\n' 'user edit' >> "$t/SKILL.md"
  printf '%s\n' extra > "$t/my-notes.txt"
  inst install --agent claude
  [ "$status" -eq 0 ]
  echo "$output" | grep -i "local changes"
  need "claude $SKILL updated $t"
  [ ! -e "$t/my-notes.txt" ]
  cmp "$t/SKILL.md" "$REPO/skills/$SKILL/SKILL.md"
}

@test "install_uses_no_network_tools" {
  for w in curl wget nc ssh scp; do
    ! grep -E "(^|[^A-Za-z0-9_-])$w([^A-Za-z0-9_-]|$)" "$REPO/install.sh" || false
  done
  grep -v '^ *#' "$REPO/install.sh" > "$BATS_TEST_TMPDIR/nogit"
  ! grep -E '(^|[^A-Za-z0-9_-])git([^A-Za-z0-9_-]|$)' "$BATS_TEST_TMPDIR/nogit" || false
  # Forbidden constructs, outside comment lines.
  grep -v '^ *#' "$REPO/install.sh" > "$BATS_TEST_TMPDIR/code"
  ! grep -E '(^|[;&|(] *)(eval|source|realpath|stat) ' "$BATS_TEST_TMPDIR/code" || false
  ! grep -E 'readlink|sed +-i|grep +-P|echo +-[en]|\[\[|<<<|print0' "$BATS_TEST_TMPDIR/code" || false
  head -n 1 "$REPO/install.sh" | grep -x -F '#!/bin/sh'
  grep -x -F 'set -eu' "$REPO/install.sh"
}

@test "install_passes_repo_lint" {
  d="$BATS_TEST_TMPDIR/lint target"
  mkdir -p "$d"
  cp "$REPO/install.sh" "$d/install.sh"
  run "$DCB_SH" "$DCB_REPO_ROOT/tests/lint.sh" "$d"
  [ "$status" -eq 0 ]
}

@test "install_rejects_bad_usage" {
  inst frobnicate
  [ "$status" -eq 2 ]
  inst install --agent nope
  [ "$status" -eq 2 ]
  inst install --bogus
  [ "$status" -eq 2 ]
  inst install --agent
  [ "$status" -eq 2 ]
}

@test "install_skips_dirs_without_skill_md" {
  export DCB_UNAME=Linux
  mkdir -p "$REPO/skills/dcb-empty" "$REPO/skills/other-skill"
  printf '%s\n' x > "$REPO/skills/other-skill/SKILL.md"
  inst install --agent claude
  [ "$status" -eq 0 ]
  [ ! -e "$HOME/.claude/skills/dcb-empty" ]
  [ ! -e "$HOME/.claude/skills/other-skill" ]
}

@test "install_validates_skill_names_before_use" {
  export DCB_UNAME=Linux
  mkdir -p "$HOME/.claude/skills"
  # User entries that a split of "dcb-foo bar" would hit.
  ln -s /nowhere/skills/bar "$HOME/.claude/skills/bar"
  mkdir "$HOME/.claude/skills/other"
  for n in "dcb-foo bar" "dcb-a*b" "dcb-q?" "dcb-x;y" "dcb-"; do
    mkdir -p "$REPO/skills/$n"
    printf '%s\n' x > "$REPO/skills/$n/SKILL.md"
  done
  find "$HOME" | sort > "$BATS_TEST_TMPDIR/before"
  for c in install uninstall; do
    inst "$c" --agent claude
    [ "$status" -ne 0 ]
    echo "$output" | grep -F "unsafe skill name"
    ! echo "$output" | grep -E 'claude (bar|foo|other|a|b|dcb-foo) ' || false
  done
  inst status --agent claude
  [ "$status" -eq 0 ]
  # install linked only the valid skill; uninstall removed only it; user entries untouched.
  inst install --agent claude
  points_to_repo "$HOME/.claude/skills/$SKILL"
  [ -L "$HOME/.claude/skills/bar" ]
  [ -d "$HOME/.claude/skills/other" ]
  [ "$(find "$HOME/.claude/skills" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ')" = 3 ]
  inst uninstall --agent claude
  find "$HOME" | sort > "$BATS_TEST_TMPDIR/after"
  cmp "$BATS_TEST_TMPDIR/before" "$BATS_TEST_TMPDIR/after"
}

# Make $1 unwritable; skip the test when that has no effect (root, some Windows filesystems).
lock_dir() {
  [ "$(id -u)" != 0 ] || skip 'running as root'
  chmod 555 "$1"
  if touch "$1/.probe" 2> /dev/null; then
    rm -f "$1/.probe"
    chmod 755 "$1"
    skip 'chmod has no effect here'
  fi
}

@test "install_windows_update_keeps_copy_on_failure" {
  export DCB_UNAME=MINGW64_NT-10.0
  sd="$HOME/.claude/skills"
  t="$sd/$SKILL"
  inst install --agent claude
  [ "$status" -eq 0 ]
  lock_dir "$sd"
  inst install --agent claude
  chmod 755 "$sd"
  [ "$status" -ne 0 ]
  echo "$output" | grep -F "claude $SKILL refused $t"
  [ -f "$t/.dcb-skills-install" ]
  [ -f "$t/SKILL.md" ]
  [ "$(find "$sd" -mindepth 1 -maxdepth 1 | wc -l | tr -d ' ')" = 1 ]
}

@test "install_windows_update_warns_when_old_copy_cannot_be_deleted" {
  export DCB_UNAME=MINGW64_NT-10.0
  sd="$HOME/.claude/skills"
  t="$sd/$SKILL"
  inst install --agent claude
  mkdir "$t/locked"
  printf '%s\n' x > "$t/locked/f"
  lock_dir "$t/locked"
  inst install --agent claude
  chmod -R u+w "$sd"
  [ "$status" -eq 0 ]
  need "claude $SKILL updated $t"
  echo "$output" | grep -i "warning: could not delete"
  [ -f "$t/.dcb-skills-install" ]
  [ -f "$t/SKILL.md" ]
  [ ! -e "$t/locked" ]
  # No stray staging folder next to the skill.
  [ -z "$(find "$sd" -mindepth 1 -maxdepth 1 -name '*.new.*')" ]
}

@test "install_dry_run_warning_says_would_be_replaced" {
  export DCB_UNAME=MINGW64_NT-10.0
  inst install --agent claude
  printf '%s\n' edit >> "$HOME/.claude/skills/$SKILL/SKILL.md"
  inst install --agent claude --dry-run
  echo "$output" | grep -F "would be replaced"
  ! echo "$output" | grep -F "they are replaced" || false
}

# --- Windows swap, driven by a stub `mv` (chmod is a no-op on Git Bash; there the #! line makes the stub executable) -----------------------

# mv_stub <body>: put an executable `mv` stub first on PATH. The body runs with $A (the source)
# and $B (the destination) of a `mv -- A B` call; falling off its end runs the real mv.
tool_stub() {
  local tool="$1" body="$2" real
  real="$(command -v "$tool")"
  mkdir -p "$BATS_TEST_TMPDIR/stub"
  {
    printf '%s\n' '#!/bin/sh'
    printf '%s\n' 'A=${2-}' 'B=${3-}' 'for LAST do :; done'
    printf '%s\n' "$body"
    printf 'exec %s "$@"\n' "'$real'"
  } > "$BATS_TEST_TMPDIR/stub/$tool"
  chmod 755 "$BATS_TEST_TMPDIR/stub/$tool"
  hermetic_path "$BATS_TEST_TMPDIR/stub"
}
mv_stub() { tool_stub mv "$1"; }

# No swap leftovers next to the skill.
no_swap_leftovers() {
  [ -z "$(find "$1" -mindepth 1 -maxdepth 1 \( -name '*.new.*' -o -name '*.old.*' \))" ]
}

@test "install_windows_update_refuses_copy_in_use" {
  export DCB_UNAME=MINGW64_NT-10.0
  sd="$HOME/.claude/skills"
  t="$sd/$SKILL"
  inst install --agent claude
  [ "$status" -eq 0 ]
  mv_stub "case \$A in \"$t\") exit 1 ;; esac"
  inst install --agent claude
  [ "$status" -eq 1 ]
  need "claude $SKILL refused $t (copy in use; close the agent and retry)"
  [ -f "$t/SKILL.md" ]
  [ -f "$t/.dcb-skills-install" ]
  no_swap_leftovers "$sd"
}

@test "install_windows_update_moves_previous_copy_back" {
  export DCB_UNAME=MINGW64_NT-10.0
  sd="$HOME/.claude/skills"
  t="$sd/$SKILL"
  inst install --agent claude
  [ "$status" -eq 0 ]
  printf '%s\n' x > "$t/old-marker"
  mv_stub "case \$B in \"$t\") case \$A in *.new.*) exit 1 ;; esac ;; esac"
  inst install --agent claude
  [ "$status" -eq 1 ]
  need "claude $SKILL refused $t (cannot move the new copy into place)"
  [ -f "$t/old-marker" ]
  [ -f "$t/SKILL.md" ]
  [ -f "$t/.dcb-skills-install" ]
  no_swap_leftovers "$sd"
}

@test "install_windows_update_names_stranded_copy" {
  export DCB_UNAME=MINGW64_NT-10.0
  sd="$HOME/.claude/skills"
  t="$sd/$SKILL"
  inst install --agent claude
  [ "$status" -eq 0 ]
  printf '%s\n' x > "$t/old-marker"
  mv_stub "case \$B in \"$t\") exit 1 ;; esac"
  inst install --agent claude
  [ "$status" -eq 1 ]
  need "claude $SKILL refused $t (cannot move the new copy into place)"
  line="$(printf '%s\n' "$output" | grep -F 'warning: the previous copy is kept in ')"
  dir="${line#warning: the previous copy is kept in }"
  dir="${dir%/prev; move it back to *}"
  [ "$line" = "warning: the previous copy is kept in $dir/prev; move it back to $t by hand" ]
  [ -f "$dir/prev/old-marker" ]
  [ ! -e "$t" ]
}

@test "install_windows_update_defers_interrupt" {
  skip_if_sigint_ignored
  export DCB_UNAME=MINGW64_NT-10.0
  sd="$HOME/.claude/skills"
  t="$sd/$SKILL"
  inst install --agent claude
  [ "$status" -eq 0 ]
  printf '%s\n' x > "$t/old-marker"
  # On the first rename only: do it for real, then interrupt install.sh (the stub's parent).
  mv_stub "case \$A in \"$t\") '$(command -v mv)' \"\$@\"; kill -INT \"\$PPID\"; exit 0 ;; esac"
  inst install --agent claude
  [ "$status" -eq 130 ]
  # The swap finished before the signal was acted on: the new copy is in place. The previous copy
  # is deleted before exiting, so no *.old.* is left either.
  [ -f "$t/SKILL.md" ]
  [ -f "$t/.dcb-skills-install" ]
  [ ! -e "$t/old-marker" ]
  no_swap_leftovers "$sd"
}

# A terminal Ctrl-C reaches the whole foreground process group, `mv` included. The stub does the
# real rename, then signals install.sh and itself (as group delivery would) and exits 0: a `mv`
# that does not ignore INT dies here with a non-zero status after the rename has happened, and
# the swap would be misclassified. Expected: the swap is judged by what happened, the new copy
# is in place, the previous copy is deleted, the status is 130.
group_interrupt_case() {
  skip_if_sigint_ignored
  export DCB_UNAME=MINGW64_NT-10.0
  sd="$HOME/.claude/skills"
  t="$sd/$SKILL"
  inst install --agent claude
  [ "$status" -eq 0 ]
  printf '%s\n' x > "$t/old-marker"
  mv_stub "$1"
  inst install --agent claude
  [ "$status" -eq 130 ]
  need "claude $SKILL updated $t"
  [ -f "$t/SKILL.md" ]
  [ -f "$t/.dcb-skills-install" ]
  [ ! -e "$t/old-marker" ]
  [ ! -e "$t/prev" ]
  no_swap_leftovers "$sd"
}

@test "install_windows_update_survives_group_interrupt_on_first_rename" {
  group_interrupt_case "case \$A in \"$HOME/.claude/skills/$SKILL\") '$(command -v mv)' \"\$@\"; kill -INT \"\$PPID\"; kill -INT \$\$; exit 0 ;; esac"
}

@test "install_windows_update_survives_group_interrupt_on_second_rename" {
  group_interrupt_case "case \$B in \"$HOME/.claude/skills/$SKILL\") case \$A in *.new.*) '$(command -v mv)' \"\$@\"; kill -INT \"\$PPID\"; kill -INT \$\$; exit 0 ;; esac ;; esac"
}


@test "install_windows_update_defers_terminate" {
  skip_if_sigint_ignored
  export DCB_UNAME=MINGW64_NT-10.0
  sd="$HOME/.claude/skills"; t="$sd/$SKILL"
  inst install --agent claude
  [ "$status" -eq 0 ]
  touch "$t/old-marker"
  mv_stub "case \$A in \"$t\") '$(command -v mv)' \"\$@\"; kill -TERM \"\$PPID\"; exit 0 ;; esac"
  inst install --agent claude
  [ "$status" -eq 143 ]
  [ -f "$t/SKILL.md" ] && [ -f "$t/.dcb-skills-install" ]
  [ ! -e "$t/old-marker" ]
  no_swap_leftovers "$sd"
}

child_interrupt_case() {
  skip_if_sigint_ignored
  export DCB_UNAME=MINGW64_NT-10.0
  sd="$HOME/.claude/skills"; t="$sd/$SKILL"
  inst install --agent claude
  [ "$status" -eq 0 ]
  touch "$t/old-marker"
  tool_stub "$1" "$2"
  inst install --agent claude
  [ "$status" -eq 130 ]
  need "claude $SKILL updated $t"
  [ -f "$t/SKILL.md" ] && [ -f "$t/.dcb-skills-install" ]
  [ ! -e "$t/old-marker" ]
  no_swap_leftovers "$sd"
}

@test "install_windows_update_survives_group_interrupt_on_old_mktemp" {
  child_interrupt_case mktemp "case \$LAST in *.old.*) made=\$('$(command -v mktemp)' \"\$@\"); kill -INT \"\$PPID\"; kill -INT \$\$; printf '%s\\n' \"\$made\"; exit 0 ;; esac"
}
@test "install_windows_update_survives_group_interrupt_on_old_rm" {
  child_interrupt_case rm "case \$LAST in *.old.*) '$(command -v rm)' \"\$@\"; kill -INT \"\$PPID\"; kill -INT \$\$; exit 0 ;; esac"
}
@test "install_windows_update_survives_group_interrupt_on_move_back_rmdir" {
  skip_if_sigint_ignored
  export DCB_UNAME=MINGW64_NT-10.0
  sd="$HOME/.claude/skills"; t="$sd/$SKILL"
  inst install --agent claude
  [ "$status" -eq 0 ]
  touch "$t/old-marker"
  mv_stub "case \$B in \"$t\") case \$A in *.new.*) exit 1 ;; esac ;; esac"
  tool_stub rmdir "case \$LAST in *.old.*) '$(command -v rmdir)' \"\$@\"; kill -INT \"\$PPID\"; kill -INT \$\$; exit 0 ;; esac"
  inst install --agent claude
  [ "$status" -eq 130 ]
  need "claude $SKILL refused $t (cannot move the new copy into place)"
  [ -f "$t/old-marker" ] && [ -f "$t/.dcb-skills-install" ]
  no_swap_leftovers "$sd"
}

marked_leftovers() {
  sd="$HOME/.claude/skills"
  mkdir -p "$sd/$SKILL.new.Ab12Cd" "$sd/$SKILL.old.Ef34Gh/prev" "$sd/$SKILL.old.Ij56Kl"
  touch "$sd/$SKILL.new.Ab12Cd/.dcb-skills-install" "$sd/$SKILL.old.Ef34Gh/prev/.dcb-skills-install"
}
@test "install_sweeps_marked_swap_leftovers" {
  export DCB_UNAME=MINGW64_NT-10.0
  marked_leftovers
  inst install --agent claude
  [ "$status" -eq 0 ]
  for suffix in new.Ab12Cd old.Ef34Gh old.Ij56Kl; do
    [ ! -e "$sd/$SKILL.$suffix" ]; need "claude $SKILL removed $sd/$SKILL.$suffix"
  done
  [ -f "$sd/$SKILL/.dcb-skills-install" ]
}
@test "install_keeps_unmarked_swap_leftovers" {
  export DCB_UNAME=MINGW64_NT-10.0
  sd="$HOME/.claude/skills"
  mkdir -p "$sd/$SKILL.new.Mn78Op" "$sd/$SKILL.old.Qr90St" "$sd/$SKILL.old.notes" "$sd/$SKILL.old.notes.Ab12Cd" "$sd/$SKILL.new.notes.Ab12Cd"
  touch "$sd/$SKILL.old.Qr90St/notes.txt"
  ln -s "$sd/$SKILL.new.Mn78Op" "$sd/$SKILL.new.Uv12Wx" || skip 'symlinks are not available'
  [ -L "$sd/$SKILL.new.Uv12Wx" ] || skip 'symlinks are not available'
  inst install --agent claude
  [ "$status" -eq 0 ]
  for suffix in new.Mn78Op old.Qr90St new.Uv12Wx; do
    [ -e "$sd/$SKILL.$suffix" ]; need "warning: $sd/$SKILL.$suffix looks like an interrupted update but is not ours; delete it by hand"
  done
  [ -d "$sd/$SKILL.old.notes" ]
  [ -d "$sd/$SKILL.old.notes.Ab12Cd" ]
  [ -d "$sd/$SKILL.new.notes.Ab12Cd" ]
  if printf '%s\n' "$output" | grep -F "$sd/$SKILL.old.notes"; then return 1; fi
}
@test "install_dry_run_reports_leftovers_without_removing" {
  export DCB_UNAME=MINGW64_NT-10.0
  marked_leftovers
  inst install --agent claude --dry-run
  [ "$status" -eq 0 ]
  for suffix in new.Ab12Cd old.Ef34Gh old.Ij56Kl; do
    [ -d "$sd/$SKILL.$suffix" ]; need "dry-run: would remove $sd/$SKILL.$suffix"
  done
}
@test "uninstall_sweeps_marked_swap_leftovers" {
  export DCB_UNAME=MINGW64_NT-10.0
  marked_leftovers
  inst uninstall --agent claude
  [ "$status" -eq 0 ]
  for suffix in new.Ab12Cd old.Ef34Gh old.Ij56Kl; do
    [ ! -e "$sd/$SKILL.$suffix" ]; need "claude $SKILL removed $sd/$SKILL.$suffix"
  done
}

@test "install_status_reports_own_dangling_link" {
  export DCB_UNAME=Linux
  sd="$HOME/.claude/skills"
  mkdir -p "$sd"
  ln -s "$BATS_TEST_TMPDIR/missing/skills/$SKILL" "$sd/$SKILL" || skip 'symlinks are not available'
  [ -L "$sd/$SKILL" ] || skip 'symlinks are not available'
  inst status --agent claude
  [ "$status" -eq 0 ]
  need "claude $SKILL dangling $sd/$SKILL"
}

@test "install_windows_update_tells_upgrade_from_local_edit" {
  export DCB_UNAME=MINGW64_NT-10.0
  inst install --agent claude
  [ "$status" -eq 0 ]
  t="$HOME/.claude/skills/$SKILL"
  version="$(cat "$REPO/skills/$SKILL/VERSION")"
  printf 'source=%s\nversion=%s\n' "$REAL" '0.0.0' > "$t/.dcb-skills-install"
  inst install --agent claude --dry-run
  need "warning: $t is version 0.0.0; it would be replaced by $version"
  inst install --agent claude
  need "warning: $t is version 0.0.0; it is replaced by $version"
  printf '%s\n' edit >> "$t/SKILL.md"
  inst install --agent claude
  need "warning: $t has local changes; they are replaced"
  lack_re 'older version'
}

@test "install_dry_run_announces_skills_folder_once" {
  export DCB_UNAME=Linux
  cp -R "$REPO/skills/$SKILL" "$REPO/skills/dcb-another"
  inst install --agent claude --dry-run
  [ "$status" -eq 0 ]
  [ "$(printf '%s\n' "$output" | grep -Fxc "dry-run: would create $HOME/.claude/skills")" -eq 1 ]
  [ ! -e "$HOME/.claude/skills" ]
}
