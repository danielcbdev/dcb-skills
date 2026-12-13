# P05 · Templates and Rendering Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Render every generated document from `en`/`pt-BR` templates and the policy, and ship the static session-start script.

**Architecture:** A single `awk` renderer loads policy values (through `lib/policy.sh`) into a key table, computes derived values, and expands a tiny marker language line by line. A manifest lists every template, its output path, condition and ownership class; `stage.sh` (P07) consumes it.

**Tech Stack:** POSIX sh, POSIX awk.

**Spec:** `docs/specs/05-generated-artifacts.md`, `docs/specs/04-policy.md` (escaping), `docs/specs/08-quality-and-testing.md`

**Branch:** `feat/p05-templates` from `develop` (after P03).

## Global Constraints

See `docs/plans/00-roadmap.md`. Additionally:
- `templates/en/*` and `templates/pt-BR/*` must contain the same files, the same `##` headings count and the same marker multiset.
- `pt-BR` prose is a faithful translation: no rule added or removed.
- Size limits: `AGENTS.md` ≤ 6144 bytes, `docs/ai/README.md` ≤ 8192 bytes for the worst-case policy.

## Review Focus

1. Free-text values with Markdown specials (`owner = A_B*C`) must not break formatting → `render_escapes_markdown`.
2. A marker inside a code span in the template (e.g. documentation of the marker itself) must not exist: templates never document markers; `render_unknown_marker_fails` catches stray `@@`.
3. `@@each@@` as the last line of a file (no following line) ⇒ error, not silent drop → test `render_each_without_next_line_fails`.
4. CRLF in a template (contributor on Windows) ⇒ renderer refuses → test `render_rejects_crlf_template`.
5. `session-start.sh` when `docs/ai/work/<slug>.md` lacks the "Next step (exact)" heading ⇒ prints nothing for it and still exits 0 → test `session_start_missing_section_ok`.

---

### Task 1: Renderer

**Files:**
- Create: `skills/dcb-ai-setup/scripts/render.sh`, `tests/unit/render.bats`, `tests/fixtures/templates/*.tmpl` (small test templates)

**Interfaces:**
- Consumes: `lib/common.sh`, `lib/policy.sh` (`dcb_policy_get`, `dcb_policy_list`).
- Produces: `sh render.sh TEMPLATE POLICY` → stdout rendered text; exit 1 with `render: <template>:<line>: <message>` on any error.
- Marker grammar (exact):
  - `@@key@@` anywhere in a line ⇒ value. Keys: any policy scalar; list keys only inside an `@@each@@` block; derived `protected_branches_inline`, `verify_or_none`. Free-text keys (`owner`, `production`, `forbid_rule`) are Markdown-escaped; all others inserted verbatim (their charsets cannot contain Markdown specials except `_`, which is escaped too).
  - A line equal to `@@each key@@` (after trimming) ⇒ the next line is emitted once per value of list `key` with `@@key@@` substituted; zero values ⇒ next line dropped; no next line ⇒ error.
  - A line starting with `@@if cond@@` ⇒ the rest of the line is emitted only if `cond` holds. Conditions: `build`, `team`, `git_hooks`, `has_production`, `has_forbid_rule`, `claude`, `codex`, `cursor` (agent present).
  - Any other `@@…@@` ⇒ error `unknown marker`.

- [ ] **Step 1: Write failing tests:** `render_scalar`, `render_each_list`, `render_each_empty_list_drops_line`, `render_if_build`, `render_if_team`, `render_escapes_markdown`, `render_unknown_marker_fails`, `render_derived_values` (`protected_branch` main+release ⇒ `` `main`, `release` ``; no `verify` ⇒ `the project's checks (none configured yet: ask)`), `render_each_without_next_line_fails`, `render_rejects_crlf_template`.
- [ ] **Step 2:** FAIL. **Step 3:** Implement (sh collects values into a temp file `key<TAB>value`; awk does the rest). **Step 4:** PASS.
- [ ] **Step 5:** Commit: `feat(render): add template renderer with each/if markers`.

### Task 2: Templates and manifest

**Files:**
- Create: `skills/dcb-ai-setup/templates/manifest.txt`, `templates/en/{AGENTS.md,CLAUDE.md,ai-README.md,STATUS.md,work-README.md,work-template.md,decisions-README.md,decisions-template.md,questions-README.md,questions-template.md,specs-README.md,plans-README.md}.tmpl`, the same set under `templates/pt-BR/`, `templates/common/gitattributes.block`
- Test: `tests/unit/templates.bats`

**Interfaces:**
- Produces `manifest.txt`, whitespace-separated, one row per output, `#` comments allowed:

```
# template                    output                          condition  ownership
AGENTS.md.tmpl                AGENTS.md                       always     managed
CLAUDE.md.tmpl                CLAUDE.md                       claude     managed
ai-README.md.tmpl             docs/ai/README.md               always     managed
STATUS.md.tmpl                docs/ai/STATUS.md               always     seed
work-README.md.tmpl           docs/ai/work/README.md          always     managed
work-template.md.tmpl         docs/ai/work/_template.md       always     managed
decisions-README.md.tmpl      docs/ai/decisions/README.md     always     seed
decisions-template.md.tmpl    docs/ai/decisions/_template.md  always     managed
questions-README.md.tmpl      docs/ai/questions/README.md     always     seed
questions-template.md.tmpl    docs/ai/questions/_template.md  always     managed
specs-README.md.tmpl          docs/specs/README.md            build      seed
plans-README.md.tmpl          docs/plans/README.md            build      seed
common:session-start.sh       docs/ai/hooks/session-start.sh  always     managed
common:gitattributes.block    .gitattributes                  always     block
```
  Ownership meaning (used by `apply.sh`, P07): `managed` = owned by the skill, differences become `merge`/`migrate`; `seed` = created once, then owned by the user (never touched again: class `keep`); `block` = delimited block inside a user file.
- `AGENTS.md.tmpl` (en) is the exact text of spec 05 § `AGENTS.md`. `ai-README.md.tmpl` has the 11 sections of spec 05 § protocol.

- [ ] **Step 1: Write failing tests:** `agents_md_under_6kb_worst_case` (policy with 10 `production` and 10 `forbid_rule` values of 120 chars each, rendered with both languages ⇒ ≤ 6144 bytes), `readme_under_8kb` (both languages, `team`+`build` on), `en_and_ptbr_have_same_markers` (same file list; for each pair, sorted `grep -o '@@[^@]*@@'` lists equal and `grep -c '^## '` equal), `manifest_templates_exist` (every manifest template exists in `en`, `pt-BR` or `common`).
- [ ] **Step 2:** FAIL. **Step 3:** Write the templates and manifest. The maintainer reviews the `pt-BR` prose before the commit.
- [ ] **Step 4:** PASS. **Step 5:** Commit: `feat(templates): add en and pt-BR document templates with manifest`.

### Task 3: `session-start.sh`

**Files:**
- Create: `skills/dcb-ai-setup/templates/common/session-start.sh`, `tests/unit/session-start.bats`

**Interfaces:**
- Produces: a static script copied verbatim to `docs/ai/hooks/session-start.sh`. Behavior exactly as spec 05 § `session-start.sh`. It inlines its own slug function (no dependency on `dcb-skills`). Output format:

```
[dcb] branch: <branch>
[dcb] next step: <text of the section, up to the next heading>
[dcb] status:
<STATUS.md table rows>
[dcb] follow "Every session" in AGENTS.md.
```
  Output passed through `head -c 4096`. Always `exit 0` (errors suppressed with `2>/dev/null`).

- [ ] **Step 1: Write failing tests:** `session_start_prints_next_step`, `session_start_without_docs_exits_zero`, `session_start_outside_repo_exits_zero`, `session_start_output_capped_4kb` (STATUS with 10 KB of rows ⇒ output ≤ 4096 bytes), `session_start_reads_only_docs_ai` (a `README.md` containing the canary is never printed; script source contains no path outside `docs/ai/` — grep), `session_start_missing_section_ok`.
- [ ] **Step 2:** FAIL. **Step 3:** Implement. **Step 4:** PASS; it is linted like any script.
- [ ] **Step 5:** Commit: `feat(templates): add static session-start hook script`.

### Task 4: Close the plan

- [ ] `make test` green; CI green; CHANGELOG updated.
- [ ] Security review (T5, T12, T13) in the merge message; maintainer approval; `merge: P05 · templates`.
