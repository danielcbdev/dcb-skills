#!/usr/bin/env bats
# Unit tests for skills/dcb-ai-setup/scripts/inspect-host.sh (host agents, posture, credentials).
# The script runs under the shell under test ($DCB_SH: sh, dash, bash...). Every file a test
# creates lives under $BATS_TEST_TMPDIR (see make_fake_home); no test runs git.

load ../helpers/common

# host [args...]: run inspect-host.sh and keep its output in $output.
host() {
  run_script inspect-host.sh "$@"
}

# has <line>: status 0 if $output contains exactly that line.
has() {
  printf '%s\n' "$output" | grep -q -x -F -e "$1"
}

need() {
  has "$1" || {
    echo "missing line: $1" >&2
    echo "$output" >&2
    return 1
  }
}

lack_re() {
  if printf '%s\n' "$output" | grep -E -q -e "$1"; then
    echo "unexpected match for: $1" >&2
    echo "$output" >&2
    return 1
  fi
  return 0
}

# Hermetic PATH: a dir for stubs first, then the directory of the shell under test and the system
# directories, so the real claude, codex and cursor are never run.
setup() {
  STUB_DIR="$BATS_TEST_TMPDIR/stub bin"
  mkdir -p "$STUB_DIR"
  PATH="$STUB_DIR:$(dirname "$(command -v "$DCB_SH")"):/usr/bin:/bin"
  export PATH
}

# stub_bin <name> <script-body>: create an executable stub in $STUB_DIR (first on PATH).
stub_bin() {
  printf '#!/bin/sh\n%s\n' "$2" > "$STUB_DIR/$1"
  chmod +x "$STUB_DIR/$1"
}

@test "host_reports_credentials_by_existence" {
  make_fake_home fake-home
  DCB_UNAME=Linux host
  [ "$status" -eq 0 ]
  need "host.os=linux"
  need "host.credential=aws"
  need "host.credential=gcloud-adc"
  need "host.agent=claude"
  need "host.agent=codex"
  need "host.agent=cursor"
  printf '%s\n' "$output" | grep -q -E '^warning=high credential-aws .+'
  printf '%s\n' "$output" | grep -q -E '^warning=high credential-gcloud-adc .+'
  lack_re '^host\.credential=(docker|npm|kube)$'
}

@test "host_reads_only_top_level_codex_keys" {
  make_fake_home
  mkdir -p "$HOME/.codex"
  printf '%s\n' 'approval_policy = "never"' '[profiles.x]' 'approval_policy = "on-request"' \
    'sandbox_mode = "danger-full-access"' > "$HOME/.codex/config.toml"
  host
  [ "$status" -eq 0 ]
  need "host.posture=codex.approval_policy=never"
  lack_re '^host\.posture=codex\.approval_policy=on-request'
  lack_re '^host\.posture=codex\.sandbox_mode='
  lack_re '^warning=high codex-unrestricted'
}

@test "host_flags_codex_never_full_access_high" {
  make_fake_home fake-home
  host
  [ "$status" -eq 0 ]
  need "host.posture=codex.approval_policy=never"
  need "host.posture=codex.sandbox_mode=danger-full-access"
  printf '%s\n' "$output" | grep -q -E '^warning=high codex-unrestricted .*trust.*'
  lack_re '^warning=medium codex-permissive'
}

@test "host_flags_codex_single_permissive_key_medium" {
  make_fake_home
  mkdir -p "$HOME/.codex"
  printf '%s\n' 'sandbox_mode = "danger-full-access"' > "$HOME/.codex/config.toml"
  host
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" | grep -q -E '^warning=medium codex-permissive .+'
  lack_re '^warning=high codex-unrestricted'
  printf '%s\n' 'approval_policy = never' > "$HOME/.codex/config.toml"
  host
  printf '%s\n' "$output" | grep -q -E '^warning=medium codex-permissive .+'
}

@test "host_flags_claude_bypass_high" {
  make_fake_home
  mkdir -p "$HOME/.claude"
  printf '%s\n' '{ "permissions": { "defaultMode": "bypassPermissions" } }' > "$HOME/.claude/settings.json"
  host
  [ "$status" -eq 0 ]
  need "host.posture=claude.defaultMode=bypassPermissions"
  need "host.posture=claude.bypassPermissions=present"
  printf '%s\n' "$output" | grep -q -E '^warning=high claude-bypass .+'
  # The token elsewhere in the file also counts, but defaultMode is not reported then.
  printf '%s\n' '{ "x": ["bypassPermissions"], "permissions": { "defaultMode": "plan" } }' > "$HOME/.claude/settings.json"
  host
  need "host.posture=claude.defaultMode=plan"
  need "host.posture=claude.bypassPermissions=present"
  printf '%s\n' "$output" | grep -q -E '^warning=high claude-bypass .+'
}

@test "host_reads_cursor_approval_mode" {
  make_fake_home
  mkdir -p "$HOME/.cursor"
  printf '%s\n' '{ "approvalMode": "allowlist" }' > "$HOME/.cursor/cli-config.json"
  host
  need "host.posture=cursor.approvalMode=allowlist"
}

@test "host_agent_version_from_stub_binary" {
  make_fake_home
  stub_bin claude 'printf "9.9.9 (Claude Code)\nsecond line\nthird\n"'
  host
  [ "$status" -eq 0 ]
  need "host.agent_version=claude 9.9.9 (Claude Code)"
  lack_re 'second line'
}

@test "host_agent_version_filters_unprintable" {
  make_fake_home
  stub_bin codex 'printf "1.2.3 \001\033[31mred\n"'
  host
  printf '%s\n' "$output" | grep -q -E '^host\.agent_version=codex 1\.2\.3 +\[31mred$'
}

@test "host_windows_appdata_paths" {
  make_fake_home
  mkdir -p "$APPDATA/gcloud"
  printf '%s\n' '{}' > "$APPDATA/gcloud/application_default_credentials.json"
  DCB_UNAME=MINGW64_NT-10.0 host
  [ "$status" -eq 0 ]
  need "host.os=windows"
  need "host.credential=gcloud-adc"
  # The Linux-style path is not consulted on windows, the APPDATA one is not consulted on linux.
  DCB_UNAME=Linux host
  lack_re '^host\.credential=gcloud-adc$'
}

@test "host_respects_codex_home" {
  make_fake_home
  CODEX_HOME="$BATS_TEST_TMPDIR/codex alt"
  export CODEX_HOME
  mkdir -p "$CODEX_HOME"
  printf '%s\n' 'approval_policy = "never"' 'sandbox_mode = "danger-full-access"' > "$CODEX_HOME/config.toml"
  host
  need "host.agent=codex"
  printf '%s\n' "$output" | grep -q -E '^warning=high codex-unrestricted '
  mkdir -p "$HOME/.codex"
  printf '%s\n' 'approval_policy = "untrusted"' > "$HOME/.codex/config.toml"
  host
  need "host.posture=codex.approval_policy=never"
}

@test "host_unknown_os" {
  make_fake_home
  DCB_UNAME=Plan9 host
  [ "$status" -eq 0 ]
  need "host.os=unknown"
}

@test "host_missing_agents_ok" {
  make_fake_home
  host
  [ "$status" -eq 0 ]
  lack_re '^host\.agent='
  lack_re '^host\.credential='
  lack_re '^warning='
}

@test "host_never_prints_file_content" {
  make_fake_home fake-home
  ensure_canary
  # Plant the canary in every fixture file and in a credential-like file from the data list.
  find "$HOME" "$APPDATA" -type f | while IFS= read -r f; do
    printf '%s\n' "$CANARY" >> "$f"
  done
  printf '%s\n' "$CANARY" > "$HOME/.netrc"
  host
  [ "$status" -eq 0 ]
  assert_no_canary_text "$output"
  need "host.credential=netrc"
}

@test "no_canary_in_any_output" {
  make_fake_home fake-home
  host
  [ "$status" -eq 0 ]
  assert_no_canary_text "$output"
}

@test "host_never_runs_cwd_binary" {
  make_fake_home
  local cwd="$BATS_TEST_TMPDIR/cwd dir" sentinel
  sentinel="$BATS_TEST_TMPDIR/sentinel"
  mkdir -p "$cwd"
  printf '#!/bin/sh\n: > "%s"\necho 0.0.0\n' "$sentinel" > "$cwd/claude"
  chmod +x "$cwd/claude"
  cd "$cwd"
  PATH=":$STUB_DIR:.:/usr/bin:/bin:" host
  [ "$status" -eq 0 ]
  [ ! -e "$sentinel" ]
  lack_re '^host\.agent_version=claude'
}

@test "host_canary_in_key_form_never_printed" {
  make_fake_home fake-home
  printf '%s\n' 'approval_policy = "Zqxcanary"' >> "$HOME/.codex/config.toml"
  printf '%s\n' '{ "defaultMode": "Zqxcanary", "approvalMode": "Zqxcanary" }' > "$HOME/.aws/credentials"
  printf '%s\n' '{ "defaultMode": "Zqxcanary" }' > "$HOME/.config/gcloud/application_default_credentials.json"
  host
  [ "$status" -eq 0 ]
  case "$output" in *Zqxcanary*) echo "$output" >&2; return 1 ;; esac
}

@test "host_codex_quoted_keys" {
  make_fake_home
  mkdir -p "$HOME/.codex"
  printf '%s\n' '"approval_policy" = "never"' "'sandbox_mode' = 'danger-full-access'" > "$HOME/.codex/config.toml"
  host
  need "host.posture=codex.approval_policy=never"
  need "host.posture=codex.sandbox_mode=danger-full-access"
  printf '%s\n' "$output" | grep -q -E '^warning=high codex-unrestricted '
}

@test "host_codex_repeated_key_permissive_wins" {
  make_fake_home
  mkdir -p "$HOME/.codex"
  printf '%s\n' 'approval_policy = "never"' 'approval_policy = "on-request"' > "$HOME/.codex/config.toml"
  host
  need "host.posture=codex.approval_policy=never"
  printf '%s\n' 'approval_policy = "on-request"' 'approval_policy = "never"' > "$HOME/.codex/config.toml"
  host
  need "host.posture=codex.approval_policy=never"
}

@test "host_azure_needs_token_cache" {
  make_fake_home
  mkdir -p "$HOME/.azure"
  host
  lack_re '^host\.credential=azure$'
  printf '%s\n' x > "$HOME/.azure/msal_token_cache.json"
  host
  need "host.credential=azure"
  printf '%s\n' "$output" | grep -q -E '^warning=high credential-azure '
}

@test "host_unreadable_config_warns_without_content" {
  skip_on_windows 'file modes are not enforced on NTFS'
  [ "$(id -u)" -ne 0 ] || skip "root can read mode-000 files"
  make_fake_home
  mkdir -p "$HOME/.claude"
  printf '%s\n' '{ "defaultMode": "bypassPermissions" }' > "$HOME/.claude/settings.json"
  chmod 000 "$HOME/.claude/settings.json"
  host
  chmod 600 "$HOME/.claude/settings.json"
  [ "$status" -eq 0 ]
  need "warning=info config-unreadable .claude/settings.json"
  lack_re 'bypassPermissions'
}

@test "host_prologue_never_runs_cwd_dirname" {
  make_fake_home
  local cwd="$BATS_TEST_TMPDIR/trap cwd"
  mkdir -p "$cwd"
  run_with_dirname_trap "$cwd" inspect-host.sh
  [ "$status" -eq 0 ]
  [ ! -e "$DIRNAME_SENTINEL" ]
  printf "%s\n" "$output" | grep -q -E "^host\.os="
}

@test "host_runs_from_a_relative_path_with_cdpath_set" {
  make_fake_home
  cd "$SKILL_DIR"
  CDPATH="/nonexistent:." run "$DCB_SH" scripts/inspect-host.sh
  [ "$status" -eq 0 ]
  printf '%s\n' "$output" | grep -q -E '^host\.os='
}
