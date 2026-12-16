# P01 · Foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give the repository its base files, a portable test harness, a repository lint, the shared shell library and CI on macOS, Linux and Windows.

**Architecture:** Plain POSIX `sh` library sourced by every skill script; `bats-core` tests that build throwaway git repositories from fixtures; a grep-based lint that enforces the forbidden-construct rules of spec 02/07; GitHub Actions matrix over three OSes and two `sh` implementations.

**Tech Stack:** POSIX sh, git, bats-core ≥ 1.10, shellcheck ≥ 0.9, GitHub Actions.

**Spec:** `docs/specs/02-repository-and-install.md`, `docs/specs/07-security.md`, `docs/specs/08-quality-and-testing.md`

**Branch:** `chore/p01-foundation` from `develop`.

## Global Constraints

See `docs/plans/00-roadmap.md` § Global constraints. In particular:
- `#!/bin/sh` + `set -eu`; no `eval`, arrays, `[[`, `sed -i`, `readlink -f`, `realpath`, `grep -P`, `stat`, `echo -e/-n`, `source`, `<<<`, `$'…'`.
- Everything in English. No personal data or local paths in versioned files.
- Tests run scripts as `"$DCB_SH" <script>` where `DCB_SH` defaults to `sh`.

## Review Focus

1. Paths with spaces in `$HOME`, the repo path or `TMPDIR` (Windows user profiles often have spaces): every helper and `dcb_*` function must work → test `make_repo` from a temp dir whose name contains a space.
2. CRLF checkout on Windows runners: `.gitattributes` must force LF before tests run → CI step asserts `git ls-files --eol` shows `i/lf w/lf` for `*.sh`.
3. `dcb_is_safe_path` with a path whose **parent** does not exist yet (nested new dirs) must still be accepted, while an existing symlinked parent is rejected → covered by `safe_path_accepts_nested_new_dirs` and `safe_path_rejects_symlink_component`.
4. `dcb_json_escape` on DEL (0x7f) and on multibyte UTF-8 (must pass through unchanged) → add `json_escape_keeps_utf8`.
5. Lint false positives on words like `evaluate` or `resetting` in comments → lint matches whole words in code lines only; test `lint_ignores_comments_and_substrings`.

---

### Task 1: Repository base files

**Files:**
- Create: `LICENSE`, `.gitattributes`, `.editorconfig`, `Makefile`, `CHANGELOG.md`, `AGENTS.md`, `CLAUDE.md`, `skills/dcb-ai-setup/VERSION`

**Interfaces:**
- Produces: `skills/dcb-ai-setup/VERSION` containing `0.1.0-dev` (single line); later plans read it.
- Produces: `make test` = `sh tests/lint.sh && bats tests/unit`; `make lint` = `shellcheck -s sh -e SC3043 $(git ls-files '*.sh' '*/templates/common/githooks/*') && sh tests/lint.sh`.

- [ ] **Step 1:** Write `LICENSE` (MIT, year 2026, holder as confirmed by the maintainer before this task; default `danielcbdev`).
- [ ] **Step 2:** Write `.gitattributes`: `* text=auto eol=lf`, plus `*.png binary`, `*.jpg binary`.
- [ ] **Step 3:** Write `.editorconfig`: `root = true`, LF, UTF-8, final newline, 2-space indent for `*.md`/`*.json`/`*.yml`, tabs not used.
- [ ] **Step 4:** Write `AGENTS.md` for this repository (≤ 4 KB): invariants (never commit/push to `main`; branch from `develop` per `docs/plans/00-roadmap.md`; POSIX sh rules; no network in skill scripts; never read secrets; TDD; English only), precedence (maintainer in chat > latest spec > plans), map (`docs/specs`, `docs/plans`, `skills/`, `tests/`). `CLAUDE.md` = `@AGENTS.md`.
- [ ] **Step 5:** Write `CHANGELOG.md` with `## [Unreleased]` and Keep a Changelog header; `Makefile` with `test` and `lint` targets as above.
- [ ] **Step 6:** Verify: `git add -A && git ls-files --eol | grep -v 'i/lf' | grep -v 'i/none'` → no output.
- [ ] **Step 7:** Commit: `chore: add license, editor and repository rules`.

### Task 2: Test harness

**Files:**
- Create: `tests/helpers/common.bash`, `tests/fixtures/empty/README.md`, `tests/unit/helpers.bats`

**Interfaces:**
- Produces (bash, used only by bats):
  - `SKILL_DIR` — absolute path to `skills/dcb-ai-setup`.
  - `DCB_SH` — shell used to run scripts (default `sh`).
  - `run_script <name> [args…]` — `run "$DCB_SH" "$SKILL_DIR/scripts/<name>" "$@"`.
  - `make_repo <fixture>` — sets `REPO` to a new temp dir (name contains a space), copies `tests/fixtures/<fixture>/.`, `git init`, local `user.name=dcb-test`, `user.email=dcb-test@example.invalid`, branch `main`, initial commit, branch `develop` checked out.
  - `make_fake_home` — sets `HOME` and `APPDATA` to new temp dirs; copies `tests/fixtures/fake-home/.` into `HOME` when that fixture exists.
  - `plant_canary <file>` — appends `CANARY_SECRET_<random>` (value exported as `CANARY`) to the file.
  - `assert_no_canary <path-or-text>` — fails if `$CANARY` occurs in the file/dir tree or the given text.

- [ ] **Step 1: Write failing tests** in `tests/unit/helpers.bats`:

```bash
@test "make_repo_creates_main_and_develop" {
  make_repo empty
  run git -C "$REPO" branch --format='%(refname:short)'
  [[ "$output" == *main* && "$output" == *develop* ]]
  [ "$(git -C "$REPO" branch --show-current)" = develop ]
  [[ "$REPO" == *" "* ]]
}

@test "assert_no_canary_detects_leak" {
  make_repo empty
  plant_canary "$REPO/.env"
  run assert_no_canary "$REPO"
  [ "$status" -ne 0 ]
}
```
- [ ] **Step 2:** Run `bats tests/unit/helpers.bats` → FAIL (helpers missing).
- [ ] **Step 3:** Implement `tests/helpers/common.bash` with the interfaces above (bats files `load ../helpers/common`).
- [ ] **Step 4:** Run → PASS.
- [ ] **Step 5:** Commit: `test: add bats harness with temp repos and secret canary`.

### Task 3: Repository lint

**Files:**
- Create: `tests/lint.sh`, `tests/unit/lint.bats`

**Interfaces:**
- Produces: `sh tests/lint.sh [DIR…]` (default: `skills/*/scripts skills/*/templates/common`). Scans `*.sh` and extension-less files under `templates/common/githooks/`. Ignores lines whose first non-blank char is `#`. Prints `lint: <check>: <file>:<line>: <text>` per hit; exit 1 on any hit.
- Checks (extended regex): `network` = `curl|wget|nc|ncat|ssh|scp|rsync` **as a command word** (at line start or after `;`, `|`, `&&`, `||`, `(`, `$(`, `then`, `do`, so that strings like `ssh://` in URL parsing do not match) or `git (clone|fetch|pull|push)`; `eval` = `eval`; `git_ops` = `git (stash|reset|rebase)` or `--no-verify`; `git_global` = `git config (--global|--system)`; `nonportable` = `sed -i`, `readlink -f`, `realpath`, `grep -P`, `stat`, `echo -[en]`, `[[`, `source `, `<<<`, `$'`; `outside_root` = redirection (`>`, `>>`) or `mkdir`/`cp`/`mv`/`touch` targeting `$HOME`, `${HOME`, `~/` or `$APPDATA` (`install.sh` lives outside the scanned dirs; `mktemp -d` under `TMPDIR` is allowed).
- Data files (`*.txt`) are never scanned: fixed-base command lists live in data files (P03) so the lint never sees `git push --force` as code.

- [ ] **Step 1: Write failing tests** (`tests/unit/lint.bats`), each creating a temp dir with one offending `x.sh` and asserting `status -eq 1` and the check name in output: `scripts_have_no_network_tools` (`curl https://x`), `scripts_have_no_eval` (`eval "$x"`), `scripts_have_no_forbidden_git_ops` (`git stash`), `no_git_config_global` (`git config --global a b`), `no_nonportable_utils` (`sed -i s/a/b/ f`), `no_script_writes_outside_root` (`printf x > "$HOME/f"`), plus `lint_clean_dir_passes` and `lint_ignores_comments_and_substrings` (`# curl` and `evaluate_x() {` → exit 0).
- [ ] **Step 2:** Run → FAIL.
- [ ] **Step 3:** Implement `tests/lint.sh` (POSIX sh, `grep -nE` per check, comment lines filtered with `grep -v '^[[:space:]]*#'` applied before matching while keeping line numbers via `grep -n` first).
- [ ] **Step 4:** Run → PASS. Also `sh tests/lint.sh` on the repo → exit 0.
- [ ] **Step 5:** Commit: `test: add repository lint for forbidden shell constructs`.

### Task 4: Shared library `lib/common.sh`

**Files:**
- Create: `skills/dcb-ai-setup/scripts/lib/common.sh`, `tests/unit/common.bats`

**Interfaces:**
- Produces (sourced with `. "$DCB_LIB/common.sh"`, where each script sets `DCB_LIB` from its own path):
  - `dcb_log LEVEL MSG…` → stderr `dcb: LEVEL: MSG`.
  - `dcb_die MSG [CODE]` → `dcb_log error`, exit CODE (default 1).
  - `dcb_os` → stdout `macos|linux|windows|unknown`, from `${DCB_UNAME:-$(uname -s)}` (`Darwin`, `Linux`, `MINGW*|MSYS*|CYGWIN*`).
  - `dcb_has_cmd NAME` → status 0/1 (`command -v`).
  - `dcb_repo_root [DIR]` → stdout toplevel; dies if not a repo.
  - `dcb_json_escape STR`, `dcb_toml_escape STR`, `dcb_starlark_escape STR` → stdout escaped body (no surrounding quotes): `\`→`\\`, `"`→`\"`, bytes 0x00–0x1f and 0x7f → `\u00XX`; other bytes unchanged.
  - `dcb_md_escape STR` → stdout with `` ` * _ [ ] < > | `` prefixed by `\`.
  - `dcb_is_safe_path ROOT REL` → status 0 if ROOT is non-empty and REL has at least one real component (not only `.`), is not absolute (`/…`, `X:…`), contains no `\`, no `..` component, no `.git` component (any case; also `GIT~1` and Windows trailing-dot/space forms), and no **existing** prefix of `ROOT/REL` (including `ROOT/REL` itself) is a symlink.
  - `dcb_slug BRANCH` → stdout: `/` → `--`, every char outside `[A-Za-z0-9._-]` → `-`.
  - `dcb_tmpdir` → stdout new dir from `mktemp -d "${TMPDIR:-/tmp}/dcb.XXXXXX"`.
  - `dcb_kv KEY VALUE` → stdout `KEY=VALUE` with any CR/LF in VALUE replaced by `?`.

- [ ] **Step 1: Write failing tests** (`tests/unit/common.bats`) with these names and assertions:

| Test | Assertion |
|---|---|
| `json_escape_quotes_and_backslash` | `dcb_json_escape 'a"b\c'` → `a\"b\\c` |
| `json_escape_control_chars` | input with TAB and 0x01 → contains `\u0009` and `\u0001` |
| `json_escape_keeps_utf8` | `ção` → `ção` |
| `md_escape_specials` | `` a*b_[x]|`y` `` → `` a\*b\_\[x\]\|\`y\` `` |
| `safe_path_rejects_dotdot` | `docs/../x` → status 1 |
| `safe_path_rejects_absolute` | `/etc/x` and `C:/x` → status 1 |
| `safe_path_rejects_symlink_component` | `ln -s` a dedicated temp dir under `BATS_TEST_TMPDIR` (never `/tmp`) to `"$REPO/docs"`, then `[ -L "$REPO/docs" ]` (skip when `ln -s` fails or copies instead of linking, as Git for Windows does by default); `docs/ai/x` → status 1 |
| `safe_path_accepts_nested_new_dirs` | `docs/ai/hooks/x.sh` in empty repo → status 0 |
| `slug_from_branch` | `fix/a b:c` → `fix--a-b-c` |
| `os_detects_windows_from_uname` | `DCB_UNAME=MINGW64_NT-10.0` → `windows`; `Darwin` → `macos` |

- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement (escape via `od -An -v -tu1` + `awk` byte loop; no `printf %q`). **Step 4:** Run → PASS; `shellcheck -s sh -e SC3043` clean; `sh tests/lint.sh` clean.
- [ ] **Step 5:** Commit: `feat(lib): add shared shell helpers with escaping and path safety`.

### Task 5: CI

**Files:**
- Create: `.github/workflows/ci.yml`

- [ ] **Step 1:** Jobs:
  - `lint` (ubuntu-latest): install shellcheck (apt), run `make lint`; assert `git ls-files --eol '*.sh'` has only `i/lf`.
  - `test` matrix: `{os: ubuntu-latest, sh: dash}`, `{os: ubuntu-latest, sh: bash}`, `{os: macos-latest, sh: sh}`, `{os: windows-latest, sh: bash}`. Install bats-core 1.11 from its release tag (apt/brew/`git clone --depth 1 --branch v1.11.0`); set `DCB_SH=${{ matrix.sh }}`; run `bats tests/unit`. Windows uses `shell: bash` (Git Bash).
  - Every job: `permissions: contents: read`; actions pinned by full commit SHA.
- [ ] **Step 2:** Push the branch; CI green on all jobs.
- [ ] **Step 3:** Commit: `ci: run lint and bats on linux, macos and windows`.

### Task 6: Close the plan

- [ ] `make test` green locally; CI green.
- [ ] Add to `CHANGELOG.md` Unreleased: "Repository foundation: test harness, lint, CI".
- [ ] Security review of the diff against T1–T17 (relevant: T6, T9, T10, T13) in the merge message.
- [ ] Ask the maintainer for approval; after "approved": `git switch develop && git merge --no-ff chore/p01-foundation -m "merge: P01 · foundation"`.
- [ ] Suggest to the maintainer (their action): enable branch protection on `main` and `develop` in GitHub, requiring the CI checks (public repo: free).
