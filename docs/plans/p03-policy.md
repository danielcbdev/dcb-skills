# P03 · Policy Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Parse, validate and write `docs/ai/policy.conf` exactly as spec 04 defines it, so that every generator downstream can trust its values.

**Architecture:** `lib/policy.sh` exposes read and validate functions implemented with one `awk` pass each; fixed-base lists live in data files (never in code, so the repository lint never sees them as commands); `policy-write.sh` turns interview answers into a canonical, validated file.

**Tech Stack:** POSIX sh, POSIX awk (must work on mawk, gawk, BWK awk on macOS, busybox awk), git (`check-ref-format`).

**Spec:** `docs/specs/04-policy.md`, `docs/specs/07-security.md` (T5), `docs/specs/08-quality-and-testing.md`

**Branch:** `feat/p03-policy` from `develop`.

## Global Constraints

See `docs/plans/00-roadmap.md`. Additionally:
- awk: no `gensub`, `asort`, `length(array)`, `\y`, `{n,m}` intervals (BWK awk lacks them; spell regexes without intervals).
- Line limit 512 bytes, owner ≤ 80 chars, BCP-47 regex and charsets exactly as spec 04.

## Review Focus

1. Value containing `=` (e.g. `verify = make check ARGS=1`): split on the **first** `=` only → test `policy_value_with_equals`.
2. UTF-8 owner name with accents and a 79/81-char boundary counted in **characters**, not bytes → test `policy_owner_length_in_chars` (count with `awk` on a `LC_ALL=C.UTF-8`-independent method: strip continuation bytes `0x80–0xBF` before `length`).
3. File without trailing newline: last line still parsed → test `policy_last_line_without_newline`.
4. Empty file or file with only comments: reports every missing required key, does not crash → test `policy_empty_file_reports_required`.
5. `protected_branch = main` twice (exact duplicate in a list): ignored with a warning, not an error → test `policy_duplicate_list_value_warns`.

---

### Task 1: Data files and read functions

**Files:**
- Create: `skills/dcb-ai-setup/scripts/data/base-forbid-commands.txt`, `skills/dcb-ai-setup/scripts/data/base-secret-paths.txt`, `skills/dcb-ai-setup/scripts/data/secret-read-exceptions.txt`, `skills/dcb-ai-setup/scripts/lib/policy.sh`, `tests/unit/policy.bats`, `tests/fixtures/policy/valid.conf`

**Interfaces:**
- Consumes: `lib/common.sh` (`dcb_die`, `dcb_log`).
- Produces:
  - Data files: one entry per line, exactly the lists in spec 04 § Fixed base (commands without the per-branch push rules) and the three read exceptions.
  - `dcb_policy_get FILE KEY` → stdout value of a scalar key (empty if absent), status 0.
  - `dcb_policy_list FILE KEY` → stdout one value per line, file order, exact duplicates removed.
  - `dcb_policy_base_commands BRANCH…` → stdout the base command list followed by `git push origin B` and `git push origin HEAD:B` for each BRANCH.
  - `dcb_policy_base_secrets` → stdout base secret paths.
  - Constants `DCB_POLICY_SCALARS` and `DCB_POLICY_LISTS` (space-separated key names, spec 04 table).

- [ ] **Step 1: Write failing tests:** `policy_list_preserves_order`, `policy_hash_in_value_is_kept` (`forbid_rule = no #1 rule` → value `no #1 rule`), `policy_value_with_equals`, `policy_last_line_without_newline`, plus `base_commands_include_protected_push` (`dcb_policy_base_commands main` contains `git push origin HEAD:main`).
- [ ] **Step 2:** Run `bats tests/unit/policy.bats` → FAIL.
- [ ] **Step 3:** Implement the read functions (awk: skip blank/comment lines, split at first `=`, trim both sides, TAB→space).
- [ ] **Step 4:** Run → PASS. **Step 5:** Commit: `feat(policy): add policy readers and fixed-base data files`.

### Task 2: Validation

**Files:**
- Modify: `skills/dcb-ai-setup/scripts/lib/policy.sh`, `tests/unit/policy.bats`
- Create: `tests/fixtures/policy/*.conf` (one file per failing case)

**Interfaces:**
- Produces: `dcb_policy_validate FILE` → status 0 if valid; otherwise status 1 and every error on stderr as `policy.conf:<line>: <message>` (line `0` for file-level errors such as missing keys). Warnings (`policy.conf:<line>: warning: …`) never change the status.

Validation order inside one awk pass + one post-pass in sh (for `git check-ref-format --branch` per branch value and the base-membership check against the data files).

- [ ] **Step 1: Write failing tests** with these exact names (spec 08) and assertions (stderr contains the given text, status as noted):

| Test | Fixture content (abridged) | Expect |
|---|---|---|
| `policy_accepts_example` | spec 04 example + full base | status 0, no stderr |
| `policy_rejects_unknown_key` | `colour = red` | `unknown key 'colour'` |
| `policy_rejects_duplicate_scalar` | two `owner =` | `duplicate scalar key 'owner'` |
| `policy_rejects_cr` | a line ending in `\r` | `CR line ending; convert to LF` |
| `policy_rejects_control_char` | `owner = a\001b` | `control character` |
| `policy_rejects_long_line` | 513-byte line | `line longer than 512 bytes` |
| `policy_rejects_quote_in_command` | `forbid_command = rm "x"` | `invalid character in command` |
| `policy_rejects_dollar_in_command` | `verify = echo $HOME` | `invalid character in command` |
| `policy_rejects_dotdot_in_secret_path` | `secret_path = ../x` | `invalid secret_path` |
| `policy_rejects_absolute_secret_path` | `secret_path = /etc/x` | `invalid secret_path` |
| `policy_rejects_missing_base_command` | base minus `git reset --hard` | `base forbid_command missing: git reset --hard` |
| `policy_accepts_allow_missing_base` | same + `allow_missing_base = git reset --hard` | status 0 |
| `policy_rejects_integration_in_protected` | `integration_branch = main`, `protected_branch = main` | `integration_branch is also protected` |
| `policy_reports_all_errors_with_line_numbers` | three bad lines (3, 5, 9) | stderr has `:3:`, `:5:`, `:9:`; status 1 |
| `policy_owner_length_in_chars` | 80 accented chars ok; 81 fails | as stated |
| `policy_empty_file_reports_required` | only a comment | one `missing required key` per required key |
| `policy_duplicate_list_value_warns` | `protected_branch = main` twice | status 0, stderr `warning` |

- [ ] **Step 2:** Run → FAIL. **Step 3:** Implement. **Step 4:** Run → PASS; `shellcheck` and lint clean.
- [ ] **Step 5:** Commit: `feat(policy): validate policy syntax, charsets and fixed base`.

### Task 3: `policy-write.sh`

**Files:**
- Create: `skills/dcb-ai-setup/scripts/policy-write.sh`, `tests/unit/policy-write.bats`

**Interfaces:**
- Consumes: `lib/policy.sh`, `VERSION`.
- Produces: `sh policy-write.sh OUT` reading answers from stdin, one `key=value` per line (spaces around `=` tolerated; `generator` and `version` in input are ignored and set by the script). Writes the canonical file to `OUT.tmp.$$`, validates it, then `mv` to `OUT`; on any error, removes the temp file, prints the validation errors (line numbers refer to the canonical file) and exits 1 leaving `OUT` untouched. Canonical content: header comment `# dcb-ai-setup policy · agents' configs are generated from this file`, then keys in this order: `generator, version, language, owner, team, mode, verify, integration_branch, protected_branch, production, forbid_command, forbid_rule, secret_path, allow_missing_base, git_hooks, agent`; `forbid_command` = base (from `dcb_policy_base_commands` with the protected branches) minus `allow_missing_base`, then user extras not already present; `secret_path` likewise.

- [ ] **Step 1: Write failing tests:** `policy_write_adds_base` (answers without any base item ⇒ all base items in output), `policy_write_adds_protected_push_rules` (`protected_branch=release` ⇒ `git push origin release` present), `policy_write_orders_keys` (shuffled input ⇒ canonical order), `policy_write_output_validates` (`dcb_policy_validate OUT` status 0), `policy_write_rejects_invalid_input_and_writes_nothing` (`owner=` empty ⇒ status 1 and `OUT` absent, no `OUT.tmp.*` left).
- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** PASS.
- [ ] **Step 5:** Commit: `feat(policy): write canonical policy from interview answers`.

### Task 4: Close the plan

- [ ] `make test` green; CI green on 3 OSes; CHANGELOG updated.
- [ ] Security review (T5, T6) in the merge message; maintainer approval; `merge: P03 · policy`.
