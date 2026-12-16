# P07 · Staging, Apply, Git and Verification Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Assemble every artifact in a temporary staging tree, classify it against the repository, apply it without ever overwriting or escaping the root, perform the only git operations the skill is allowed, and verify that nothing was weakened.

**Architecture:** `stage.sh` drives `render.sh` and the generators from the manifest into `mktemp -d`. `apply.sh` compares staging with the repository (plan mode) and writes `create`/`block` files or `.dcb-new` proposals (apply mode), saving originals for `verify.sh`. `branch.sh` and `commit.sh` wrap the minimal set of git commands with refusals. `verify.sh` checks the result without a JSON parser.

**Tech Stack:** POSIX sh, git, cmp, diff, awk.

**Spec:** `docs/specs/03-skill-flow.md` §1, §5–10, `docs/specs/07-security.md` (T1, T7, T8, T13), `docs/specs/08-quality-and-testing.md` § Post-apply verification

**Branch:** `feat/p07-apply` from `develop` (after P04, P05, P06).

## Global Constraints

See `docs/plans/00-roadmap.md`. Additionally:
- `apply.sh` never deletes or overwrites a repository file; the only in-place change is replacing a delimited `# >>> dcb-ai-setup` … `# <<< dcb-ai-setup` block.
- Every repository write goes through `dcb_is_safe_path`.
- Git commands allowed in this plan: `rev-parse`, `status --porcelain`, `branch`, `switch -c`, `symbolic-ref`, `commit` (never `--no-verify`, never `-a`), `add -- <explicit paths>`, `config core.hooksPath` (read; write only in `apply.sh --enable-hooks`), `check-ref-format`, `show-ref`.

## Review Focus

1. Staging path containing spaces (Windows `TMPDIR` under the user profile) → all tests run with `TMPDIR` set to a dir with a space.
2. `.gitattributes` that exists with **two** dcb blocks (manual copy/paste): `apply` must refuse (`block markers appear twice`) rather than guess → `apply_block_duplicate_markers_refused`.
3. A user edited `docs/ai/STATUS.md` (seed): re-run never touches it → `apply_keeps_seed_files`.
4. Dirty tree option (b): a user-modified file that collides with a staged path ⇒ `branch.sh --allow-dirty` refuses → `branch_refuses_dirty_collision`.
5. `verify.sh` when an original config had a `deny` entry that the merge kept but **re-ordered**: still `ok` (set semantics, not order) → `verify_ok_when_order_changes`.

---

### Task 1: `stage.sh`

**Files:**
- Create: `skills/dcb-ai-setup/scripts/stage.sh`, `tests/unit/stage.bats`

**Interfaces:**
- Consumes: `render.sh` (P05), `templates/manifest.txt` (P05), `gen-*.sh` (P06), `lib/policy.sh`.
- Produces: `sh stage.sh POLICY [--hooks-manager NAME]` → creates `STAGING=$(dcb_tmpdir)`, renders every manifest row whose condition holds, runs the generators for each `agent` and `gen-githooks.sh`, copies `POLICY` to `STAGING/docs/ai/policy.conf`, writes `STAGING/.dcb-manifest` (lines `<ownership> <path>`; generator outputs are `managed`, `.cursorignore` and `.gitattributes` are `block`), forwards generator `gap`/`skip` lines to stderr, and prints the staging path as the **only** stdout line. Language: `language` `pt`/`pt-*` ⇒ `pt-BR` templates; `en*` ⇒ `en`; anything else ⇒ `en` + stderr `warn lang_fallback <language>`.

- [ ] **Step 1: Write failing tests:** `stage_creates_full_tree_in_tmp` (staging contains every `always` output + `.dcb-manifest`), `stage_respects_agent_list` (`agent = codex` only ⇒ no `.claude/`, no `CLAUDE.md`), `stage_build_mode_adds_specs_plans`, `stage_touches_nothing_in_repo` (repo tree hash before/after equal: `git status --porcelain` empty and `find` listing identical).
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit: `feat(stage): assemble all artifacts in a temporary staging tree`.

### Task 2: `apply.sh`

**Files:**
- Create: `skills/dcb-ai-setup/scripts/apply.sh`, `tests/unit/apply.bats`

**Interfaces:**
- Produces:
  - `sh apply.sh --plan STAGING ROOT` → stdout one `<class> <path>` per staged file, sorted by path. Classes: `create`, `unchanged`, `keep` (seed that exists), `block` (block file whose block is absent or differs), `migrate` (`AGENTS.md`/`CLAUDE.md` existing and different), `merge` (other managed file existing and different). Exit 1 with `unsafe <path>` if any path fails `dcb_is_safe_path`.
  - `sh apply.sh STAGING ROOT [--enable-hooks]` → copies originals of every `block`/`merge`/`migrate` path to `STAGING/.orig/<path>`; writes `create` files; replaces/appends blocks; writes `merge`/`migrate` as `<path>.dcb-new`; records `core.hooksPath` before (`STAGING/.orig/.hookspath`); with `--enable-hooks` and an empty `core.hooksPath`, runs `git config core.hooksPath .githooks`. Stdout: `<action> <path>` with actions `created`, `block-updated`, `proposed` (`.dcb-new`), `unchanged`, `kept`, `hooks-enabled`.
- Seed files are never written when they exist; managed files are never written in place when they exist.

- [ ] **Step 1: Write failing tests:** `apply_plan_classifies_create_unchanged_merge`, `apply_plan_classifies_block_and_migrate`, `apply_keeps_seed_files`, `apply_block_appends_when_absent`, `apply_block_replaces_existing` (text outside the block byte-identical), `apply_block_duplicate_markers_refused`, `apply_creates_missing`, `apply_never_overwrites` (existing `.claude/settings.json` unchanged; `.dcb-new` present), `apply_writes_dcb_new_for_merge`, `apply_saves_originals_for_verify`, `apply_refuses_symlinked_dir` (`make_symlink_escape`), `apply_refuses_dotdot` (staging contains `../x` via a crafted `.dcb-manifest`), `apply_writes_nothing_outside_root` (fake HOME and the symlink target unchanged), `apply_second_run_all_unchanged` (apply, resolve proposals by copying `.dcb-new` over originals, re-stage, `--plan` ⇒ only `unchanged`/`keep`).
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit: `feat(apply): classify and apply staged artifacts without overwriting`.

### Task 3: `branch.sh` and `commit.sh`

**Files:**
- Create: `skills/dcb-ai-setup/scripts/branch.sh`, `skills/dcb-ai-setup/scripts/commit.sh`, `tests/unit/git-ops.bats`

**Interfaces:**
- Produces:
  - `sh branch.sh --policy POLICY ROOT NAME [--allow-dirty STAGING] [--unborn]` → refuses (exit 1, reason on stderr) if `NAME` is the integration or a protected branch, if `NAME` exists, if the tree is dirty without `--allow-dirty`, or (with `--allow-dirty`) if any dirty path is also a staged path. Normal: `git switch -c NAME <integration>`. `--unborn`: `git symbolic-ref HEAD refs/heads/<integration>`, `git commit --allow-empty -m "chore: initial commit"`, then `git switch -c NAME`. Prints `branch <NAME> from <integration>@<short sha>`.
  - `sh commit.sh --policy POLICY ROOT MESSAGE FILE…` → refuses on integration/protected branch, refuses any FILE matching a `secret_path` (sh `case` on path and basename, minus read exceptions), refuses `FILE` outside root; `git add -- FILE…`; `git commit -m MESSAGE`; prints the new short sha. If the commit fails (e.g. a project hook), exit 1 with git's stderr; never retries with other flags.

- [ ] **Step 1: Write failing tests:** `branch_from_integration`, `branch_refuses_existing`, `branch_refuses_protected_name`, `branch_refuses_dirty_unless_allowed`, `branch_refuses_dirty_collision`, `branch_unborn_creates_integration`, `commit_adds_only_listed` (an unrelated untracked file stays untracked), `commit_refuses_protected_branch`, `commit_refuses_integration_branch`, `commit_refuses_secret_path` (`.env` in the list), `commit_never_no_verify` (a failing project `pre-commit` hook ⇒ commit.sh exit 1, no commit created; `grep -c -- '--no-verify' commit.sh` = 0).
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit: `feat(git): add guarded branch and commit wrappers`.

### Task 4: `verify.sh`

**Files:**
- Create: `skills/dcb-ai-setup/scripts/verify.sh`, `tests/unit/verify.bats`

**Interfaces:**
- Produces: `sh verify.sh ROOT STAGING` → one line per item of spec 08 § Post-apply verification (`ok|warn|fail <item> <detail>`), exit 1 if any `fail`. Rule-string extraction without a parser: `grep -oE '"(Bash|Read|Edit|Write|Shell|WebFetch|Glob|Grep)\([^"]*\)"'` for JSON configs; `grep -E '^prefix_rule\(' ` for Codex rules; posture via the same anchored regexes as `inspect-host.sh`. Generated entries come from the staging copy of each file.

- [ ] **Step 1: Write failing tests:** `verify_ok_on_fresh_apply`, `verify_ok_when_order_changes`, `verify_rejects_leftover_dcb_new`, `verify_rejects_removed_deny`, `verify_rejects_new_allow` (an extra `"Bash(rm *)"` under `allow` in the final file), `verify_rejects_weaker_sandbox` (original `read-only`, final `workspace-write`), `verify_rejects_changed_hookspath`, `verify_rejects_crlf_in_hooks`, `verify_rejects_big_agents_md`, `verify_rejects_invalid_policy`, `verify_reports_json_unvalidated_without_tools` (`PATH` stripped of `jq`/`python3`/`node` ⇒ `warn json_unvalidated`, exit 0).
- [ ] **Step 2–4:** FAIL → implement → PASS. **Step 5:** Commit: `feat(verify): check applied setup never weakens existing protections`.

### Task 5: End-to-end script pipeline test

**Files:**
- Create: `tests/unit/pipeline.bats`

- [ ] **Step 1:** For each fixture (`empty`, `node-vercel`, `python-fly`, `flutter-firebase`, `go-plain`, `existing-ai`, `husky`): `detect.sh` → answers file derived from detection with defaults → `policy-write.sh` → `stage.sh` → `branch.sh` → `apply.sh` → (for `existing-ai`: resolve `.dcb-new` by a scripted additive merge) → `verify.sh` → `commit.sh` with the created/updated paths. Assert: exit 0 at each step, `verify.sh` all `ok`/`warn`, exactly one new commit on `chore/dcb-ai-setup`, `assert_no_canary` on the repo, the commit, and every stdout/stderr, HOME untouched.
- [ ] **Step 2:** PASS. **Step 3:** Commit: `test: add end-to-end script pipeline over all fixtures`.

### Task 6: Close the plan

- [ ] `make test` green; CI green; CHANGELOG updated.
- [ ] Security review (T1, T7, T8, T13) in the merge message; maintainer approval; `merge: P07 · apply`.
