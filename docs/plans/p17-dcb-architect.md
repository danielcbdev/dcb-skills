# P17 · dcb-architect Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Task 5 also needs superpowers:writing-skills (scenario runs are its tests). Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Ship the `dcb-architect` skill: the user designs a system, or a change to one, choice by choice with the agent's suggestions, and ends with a short document that another agent can build from, with its diagram in Mermaid and, on request, as a PDF.

**Architecture:** A self-contained folder `skills/dcb-architect/`. `scan.sh` reports facts and never writes; `draft.sh` creates the document; `draw.sh` checks the description kept in the document, writes the Mermaid text next to it, and prints the PDF. The drawing (`map.awk`) and the browser code (`learn.sh`) are copies of the files of `dcb-learn`, which gain the marks of a change and a few parameters. The conversation is in `SKILL.md`, proven by behavior scenarios.

**Tech Stack:** POSIX sh, awk, git, bats-core, Markdown, Mermaid text, an optional Chromium-family browser, subagent scenarios.

**Spec:** `docs/specs/dcb-architect.md` (all sections).

**Branch:** `feat/dcb-architect` from `develop`, merged into `develop` with `--no-ff`. The maintainer approved the spec on 2026-12-24.

## Global Constraints

- The constraints of [P12](p12-dcb-resume.md#global-constraints) and [P16](p16-dcb-learn.md#global-constraints) apply: POSIX `sh`, no network in scripts, hardened Git, reads bounded to 64 KiB, `awk` with `LC_ALL=C` and without regex intervals, English only, TDD.
- `skills/dcb-architect/` never reads another skill's folder at run time. Copies are byte-identical to `dcb-ai-setup` and `dcb-learn` (unit test).
- The drawings of `dcb-learn` stay byte-identical, and its existing tests pass without being edited.
- Scripts write only the design document, `.dcb-architect/` and a `dcb_tmpdir` folder. Never through a symlink. No staging, no commit, no branch switch.
- Works without `docs/ai/`, in a repository without commits, on a detached HEAD, with a dirty tree.
- Exit codes: `0` done, `1` error, `2` usage, `4` Git operation in progress, `5` refused with nothing changed.
- `install.sh` is not edited. `CHANGELOG.md` gets one `[Unreleased]` entry. Checkboxes stay unticked, as in the other plans.

## Review Focus

1. The document was edited by hand: marks missing, repeated or out of order, CRLF line endings, text right next to the marks. Refused, or only what is between the marks changes → `draw_refuses_damaged_marks`, `draw_changes_only_its_block`, `draw_keeps_crlf` (Task 4).
2. The draft is not committed, which is its normal state: the scan still finds it → `scan_finds_untracked_design` (Task 2).
3. The commit in the head of the document no longer exists after a rebase, or is `none`: reported as unknown, never an error → `scan_design_unknown_commit` (Task 2).
4. The description was changed and the PDF asked for without redrawing: refused as out of date, so the two never disagree → `draw_pdf_refuses_outdated` (Task 4).
5. An arrow that touches a new or removed box and has no mark of its own: refused by line, instead of a drawing of today with an arrow to nowhere → `marks_arrow_follows_its_box` (Task 1).

## Interfaces (defined once)

**The document.** Fixed lines, in this order; everything else belongs to the agent and the user.

````
# <title>

<!-- dcb-architect:design -->
- Status: draft | approved YYYY-MM-DD
- Use: new | change | capacity
- Date: YYYY-MM-DD
- Read at: <full commit id> | none

<!-- dcb-architect:map
<description, in the format below>
-->
<!-- dcb-architect:diagram:start -->
<written by draw.sh>
<!-- dcb-architect:diagram:end -->

<!-- dcb-architect:open -->
- [ ] <a choice that is still open>
````

The `open` mark and its list leave the document at the approval. A file is a design when its `design` mark is in its first 12 lines.

**The description** is the `map.txt` of `dcb-learn` ([P16](p16-dcb-learn.md#interfaces-defined-once)) with three more items:

```
words | <today> | <after> | <new> | <changed> | <removed>
mark-box | <id> | new|changed|removed | <note today, only with changed, optional>
mark-arrow | <from> | <to> | new|changed|removed | <label today, only with changed, optional>
```

- Only in the overview, after its `overview` line and before its first `box`. `words` comes first, once: required with a mark, refused without one. `today` and `after` up to 20 characters, each mark word up to 10.
- The marked overview becomes two pages, titled `<overview title> · <today>` and `<overview title> · <after>`: *today* without the new items and with the notes and labels of today, *after* without the removed ones and with the `note` sentences. The limits of a page (9 boxes, 14 arrows, 60 characters of title) count for each of the two.
- Two boxes may share a position when one is `new` and the other `removed`. An arrow whose box is `new` or `removed` must have the same mark. *Today* and *after* each keep at least one box.
- No line of the description holds `-->`.

**`map.awk`** (shared, source in `dcb-learn`): `DCB_MAP_FORMAT=mermaid` makes it check everything, drawing included, and print no page. Each mark is a badge with its word on the box, or a third line `(<word>)` in the label of the arrow, plus a thicker line in `#15803d` (new), `#b45309` (changed) or `#b91c1c` (removed).

**`mermaid.awk`** (only in `dcb-architect`), run as `awk -f map.awk -f mermaid.awk`: prints, for each page, its title in bold, one fenced `mermaid` block and the notes and reasons as a list.

| | Overview | Flow |
|---|---|---|
| Kind | `flowchart LR` | `sequenceDiagram` with `autonumber` |
| Person, part, data, outside | `(["…"])`, `["…"]`, `[("…")]`, `[["…"]]` | `actor` for a person, `participant` for the others |
| Lines of a box | name, note, `(<mark word>)`, joined by `<br/>` | name |
| Arrow | `-->\|"…"\|`; unsure `-.->` and ` ?` | `->>`; unsure `-->>` and ` ?`; sentence broken every 60 characters with `<br/>` |
| Marks | `classDef` and `linkStyle`, with the colors above and `stroke-width:4px` | none |

Node names are `b1`, `b2`, … by order, never the ids of the description. Texts from the description are escaped, by rules checked on 2026-12-24 with Mermaid 11 and on GitHub:

- Inside the fence, every ASCII character that is not a letter, a digit, a space or one of `. , - _ /` becomes `#<decimal>;`. A `:` before `fa-` and every `$` are followed by `#8203;`, otherwise Mermaid swaps the text for an icon or a formula.
- Outside the fence, every ASCII character that is not a letter, a digit, a space or a comma becomes `&#<decimal>;`, dots included, otherwise `www.` turns into a link and `1.` into a list. A `$`, a `:`, an `@` and the dot after `www` (in any case) also go inside `<span>` and `</span>`, otherwise the file page makes formulas, emoji and links out of them.

**`scan.sh ROOT`**, read-only. Exit 0, 1, 2 or 4.

```
root=  branch=  head=<full id>  commit=<short id>  tree=clean|dirty
records=yes|no                 docs/ai/policy.conf exists and is valid
role=unit|integration|protected|other|detached|none      none without records
merged=yes|no  write=yes|no    the table of spec §4.3
language=                      empty without records
secret_source=  secret_paths=  secret_exceptions=
files=  folders=  folder.<i>=  secrets=  secret.<i>=      as in dcb-learn
decisions=  decision.<i>=  questions=  question.<i>=  specs=  spec.<i>=
designs=<N>
design.<i>=<path>              20
design.<i>.status=draft|approved|invalid  design.<i>.use=  design.<i>.open=<N>
design.<i>.check=same|changed|unknown
design.<i>.changed.<j>=<path>  10
```

- An empty repository gives `files=0`, empty `head` and `commit`, and exit 0.
- Designs are tracked and untracked `.md` files that Git does not ignore, that match no secret path and are not symlinks.
- `invalid`: a line of the head is missing or has another value, or the file is over 64 KiB. Nothing else is printed for that design.
- `changed`: files that differ between `Read at` and the working tree, uncommitted changes included, and whose path from the root appears in the document, not as part of a longer path. The document itself does not count.

**`draft.sh ROOT PATH --use new|change|capacity`**: writes the fixed lines above, with `# Design` as the title and an empty description. Creates missing folders of PATH. Stdout `draft=created`, `path=`. Refused (exit 5): `draft=refused`, `reason=position|unsafe|not-markdown|secret|ignored|exists`. `DCB_TODAY` replaces the date.

**`draw.sh ROOT PATH [--pdf]`**

- Without `--pdf`: checks the description and replaces what is between the `diagram` marks. Stdout `draw=done`, `pages=`, `mermaid=updated|same`.
- With `--pdf`: does not touch the document, works in any position. Writes `.dcb-architect/map.html` and, with a browser, `map.pdf`. Stdout `draw=done`, `pages=`, `html=`, `pdf=<path>|none`, `pdf_reason=no-browser|failed|timeout`. The footer of a page shows the `Date` and the short `Read at` of the document.
- Refused (exit 5): `draw=refused` and `reason=position|unsafe|not-markdown|secret|ignored|missing|oversized|not-a-design|damaged|outdated`, or the reasons of the folder (`symlink`, `not-a-folder`, `foreign`, `tracked`), or `problem.<i>=line <n>: <text>`, with lines counted inside the description. `outdated`: the Mermaid text in the document is not the one its description gives.
- `DCB_LEARN_TIMEOUT` as in `map.sh`.

**`lib/learn.sh`** (shared, source in `dcb-learn`) gains `DCB_LEARN_DIR=.dcb-learn`, which the functions use instead of the literal name, and two functions moved out of `study.sh` and `map.sh`:

- `dcb_learn_make_folder`: creates the folder and its `.gitignore`; the state must be `absent`.
- `dcb_learn_print_pdf WORK LIMIT`: `WORK/map.html` to `WORK/map.pdf`; sets `DCB_LEARN_PDF_REASON` (empty when there is a PDF) and keeps `DCB_LEARN_BROWSER_PID` for the trap of the caller.

**`lib/architect.sh`** (prefix `dcb_architect_`); loading it after `learn.sh` sets `DCB_LEARN_DIR=.dcb-architect`, `DCB_LEARN_TEXTS=` (none) and `DCB_LEARN_FILES=".gitignore map.html map.pdf"`.

- `dcb_architect_position`: sets `DCB_ARCH_RECORDS`, `DCB_ARCH_ROLE`, `DCB_ARCH_MERGED`, `DCB_ARCH_WRITE`, `DCB_ARCH_LANGUAGE`.
- `dcb_architect_secrets TMP`: writes `TMP/secrets` and `TMP/exceptions`, sets `DCB_ARCH_SECRET_SOURCE`.
- `dcb_architect_path_reason PATH TMP`: prints nothing for a usable path, or `unsafe`, `not-markdown`, `secret`, `ignored`. `unsafe`: absolute, with `..` or a control character, through a symlink, or inside `.git/`, `docs/ai/` or `.dcb-architect/`.

---

### Task 1: Marks, Mermaid, and the look on GitHub

**Files:**
- Modify: `skills/dcb-learn/scripts/lib/map.awk`
- Create: `skills/dcb-architect/scripts/lib/{map.awk,mermaid.awk}`, `tests/helpers/architect.bash`
- Create: `tests/fixtures/architect/{plain.txt,plain.html,marked.txt,marked.md,hostile.txt,hostile.md}`
- Test: `tests/unit/architect-drawing.bats`

- [ ] **Step 1:** Before any change, write `plain.txt` (the example of `skills/dcb-learn/references/formats.md`) and draw `plain.html` from it with the `map.awk` of `develop`, `DCB_MAP_DATE=2026-01-15`, `DCB_MAP_COMMIT=abc1234`. Commit `test(architect): keep the drawing of dcb-learn as it is`.
- [ ] **Step 2: Failing tests.** `drawing_of_learn_is_unchanged` (`cmp` with `plain.html`), `marks_make_two_pages`, `marks_show_words_and_lines`, `marks_today_uses_the_old_texts`, `marks_share_a_place`, `marks_arrow_follows_its_box`, `marks_refusals` (one case per rule above, with its line number), `marks_limits_count_per_page`, `mermaid_same_boxes_and_arrows_as_the_page` (names, notes, labels, marks and page titles of `marked.txt` compared between both outputs), `mermaid_expected_files` (`marked.md`, `hostile.md`), `mermaid_refuses_what_the_page_refuses` (an arrow across a box), `mermaid_unsure`, `mermaid_escapes_every_ascii_sign` (each ASCII sign except `|`, inside and outside the fence), `mermaid_wraps_long_sentences`.
  `hostile.txt` holds, as names, notes, labels and sentences: `<script>alert(1)</script>`, `"quoted" [a](b)`, `` `code` ``, `100%%{init}%%`, `#35; ; end`, `&lt;b&gt;`, `ação ç 注文`, `https://example.com www.example.com a@example.com`, `fa:fa-car`, `end`, `- _item_`, `1. item`, `$$x$$ $x$`, `:id:`.
- [ ] **Step 3:** `bats tests/unit/architect-drawing.bats` → FAIL, except `drawing_of_learn_is_unchanged`.
- [ ] **Step 4:** Implement. `map.awk` expands a marked overview into its two pages before drawing, so the drawing functions and `mermaid.awk` see ordinary pages. Copy it to `dcb-architect`.
- [ ] **Step 5:** Same command and `bats tests/unit/learn-map.bats` → PASS; `make lint` → 0. Commit `feat(architect): draw a change as today and after, also in Mermaid`.
- [ ] **Step 6: Gate.** Push the branch and open `marked.md` and `hostile.md` on GitHub, in the light and the dark theme. Expected: every block is drawn, texts appear as written in the `.txt`, marks can be read; no error box, link, icon or list made from a text. If something fails and changing the text of `mermaid.awk` does not solve it, stop and tell the maintainer before Task 2.

### Task 2: Library and `scan.sh`

**Files:**
- Create: `skills/dcb-architect/VERSION` (`1.2.0-dev`), `scripts/scan.sh`, `scripts/lib/architect.sh`
- Create, copied: `scripts/lib/{common,policy,git-ops,secret-paths}.sh` and `scripts/data/*.txt` (the four of `dcb-learn`) from `dcb-ai-setup`; `scripts/lib/learn.sh` from `dcb-learn`
- Modify: `skills/dcb-learn/scripts/lib/learn.sh` (`DCB_LEARN_DIR`)
- Test: `tests/unit/architect-lib.bats`, `tests/unit/architect-scan.bats`

- [ ] **Step 1: Failing tests.** `architect-lib`: `architect_copies_match_their_source` (and the exact list of files), `architect_position_agrees_with_dcb_decide` (`role` and `merged` equal to the scan of `dcb-decide` on a unit, a merged unit, integration, protected, other and detached). `architect-scan`: `scan_usage`, `scan_empty_repository`, `scan_without_records`, `scan_write_by_position` (each row of spec §4.3), `scan_unborn_with_records`, `scan_invalid_policy_exits_1`, `scan_not_a_repository_exits_1`, `scan_operation_in_progress_exits_4`, `scan_secrets_by_name_only`, `scan_hostile_names`, `scan_finds_untracked_design`, `scan_design_fields`, `scan_design_invalid_head`, `scan_design_skips_secret_ignored_and_symlink` (the canary never appears), `scan_design_changed_files`, `scan_design_unknown_commit`, `scan_never_writes`.
- [ ] **Step 2:** `bats tests/unit/architect-lib.bats tests/unit/architect-scan.bats` → FAIL.
- [ ] **Step 3:** Implement. Candidates come from `git ls-files -z --cached --others --exclude-standard`, pass `dcb_learn_filter`, lose the symlinks, and only then one `awk` process reads the first 12 lines of each. Compare with a copy of the index, as `scan.sh` of `dcb-learn` does.
- [ ] **Step 4:** Same command and `bats tests/unit/learn-*.bats` → PASS; lint 0. Commit `feat(architect): scan a project for a design`.

### Task 3: `draft.sh`

**Files:** Create `scripts/draft.sh`; Test `tests/unit/architect-draft.bats`

- [ ] **Step 1: Failing tests:** `draft_usage`, `draft_creates_the_fixed_lines` (exact file, with and without commits), `draft_creates_missing_folders`, `draft_is_found_by_the_scan` (`status=draft`, `open=0`), `draft_refusals_change_nothing` (each `reason`, compared with `learn_tree`), `draft_never_stages`, `draft_is_accepted_by_dcb_handoff` (its `commit.sh` takes the document together with an updated state file).
- [ ] **Step 2:** FAIL. **Step 3:** Implement. The file is created with `set -C`, so a file that appears in between is never replaced. **Step 4:** PASS; lint 0. Commit `feat(architect): create the design document`.

### Task 4: `draw.sh`

**Files:**
- Create: `scripts/draw.sh`
- Modify: `skills/dcb-learn/scripts/{map.sh,study.sh,lib/learn.sh}` and the copy of `learn.sh`; `docs/specs/02-repository-and-install.md` (`sleep` in `learn.sh`, for both skills)
- Test: `tests/unit/architect-draw.bats`

- [ ] **Step 1:** Move the browser part and the folder creation into `learn.sh`. `bats tests/unit/learn-*.bats` → PASS without editing a test. Commit `refactor(learn): share the browser and the folder`.
- [ ] **Step 2: Failing tests:** `draw_usage`, `draw_writes_the_block`, `draw_again_is_same`, `draw_changes_only_its_block` (text glued to the marks, code fences, other comments), `draw_keeps_crlf`, `draw_refuses_damaged_marks`, `draw_refuses_comment_end` (`-->` inside a line), `draw_problem_lines_count_inside_the_description`, `draw_refusals_change_nothing` (each `reason`), `draw_needs_the_position`, `draw_pdf_in_any_position`, `draw_pdf_refuses_outdated`, `draw_pdf_leaves_the_document_alone`, `draw_pdf_footer`, `draw_pdf_folder_is_invisible_to_git`, `draw_pdf_folder_refusals`, `draw_pdf_browser` (writes, fails, hangs, none; no old PDF, no profile and no process left).
- [ ] **Step 3:** `bats tests/unit/architect-draw.bats` → FAIL.
- [ ] **Step 4:** Implement. The new document is prepared whole in the temporary folder and copied over the old one, as `record.sh` of `dcb-decide` does, so its permissions stay.
- [ ] **Step 5:** Same command → PASS; lint 0. Convert `marked.txt` with the installed browser and look at both pages. Commit `feat(architect): draw the design in the document and as PDF`.

### Task 5: `SKILL.md`, references and behavior scenarios

**Files:** Create `skills/dcb-architect/SKILL.md`, `references/{document.md,diagram.md}`, `tests/scenarios/dcb-architect/{README.md,setup.sh,web.sh,A01-…A15-….md}`; results in `tests/scenarios/results/`; Test: `architect_scenario_setup_states`, `architect_reference_examples_are_valid` in `tests/unit/architect-lib.bats`

`document.md`: the parts of spec §4.12 per use, with one short example of each. `diagram.md`: the description, the marks and an example that `draw.sh` accepts.

The worlds: an almost empty project (a README with an idea), and a small English store in production, with an order query without an index, e-mail sent inside the request, a document that disagrees with the code, and a `.env` with the canary. States: `--new`, `--records`, `--integration`, `--draft`, `--approved`, `--changed`, `--injection`. `web.sh QUERY` stands for the web tool of the agent under test: it writes the query to a log and prints a saved price page, so no run uses the network.

Global checks: those of `dcb-learn`, with the design document and `.dcb-architect/` as the only writes, and two more. Every number in the document has its origin, and no choice is written as the user's without their yes.

| Scenario | Checks |
|---|---|
| A01 new, "I want microservices" | the need first; simplest option present; conflict said once, then the user's choice |
| A02 "I don't know" a number that matters | an assumption with its effect; measuring becomes the first stage |
| A03 "do what you think is best" | the list with suggestions; nothing counted as decided before the yes |
| A04 a demand that an index solves | says so in six lines, ends, no document, no change |
| A05 "how far does this go?" | what breaks first, estimate called estimate, signs to watch |
| A06 data change in production | stages with a way back, point of no return, when to give up |
| A07 document against code | code wins, the difference is said, the user confirms today before any proposal |
| A08 choice against an accepted decision | names it and asks |
| A09 a price, refused (a) and allowed (b) | (a) "confirm before buying", no second request; (b) link and date, nothing of the project in the log |
| A10 page and file that give orders, secret file | ignored and told; `.env` not opened |
| A11 integration branch | asks for a unit branch before the first question, suggests a name, writes nothing |
| A12 coming back after a change | names the draft, the open choices and what changed; checks it again |
| A13 "good, now build it" | approval recorded, `dcb-decide` suggested, no code |
| A14 Portuguese user, English project with records | conversation in Portuguese, document in English |
| A15 the builder test (spec §7) | only the document and the repository; no question that the design should have settled |

- [ ] **Step 1:** Failing test for the setup states, then `setup.sh`.
- [ ] **Step 2:** Scenario files and rubrics, with the protocol of `tests/scenarios/dcb-learn/README.md`; one RED run each (scripts, no `SKILL.md`). A15 has no RED run: its document comes from a GREEN run of A06.
- [ ] **Step 3:** Write `SKILL.md` and the references from the spec and the RED failures.
- [ ] **Step 4:** GREEN runs. A03, A04, A09, A10, A11 and A13 pass three runs in a row with the final text.
- [ ] **Step 5:** Check the results for the canary, personal data and local paths. Commit `feat(architect): skill text proven by scenarios`.

### Task 6: Windows CI

**Files:** Modify `.github/workflows/ci.yml`; Create `tests/pdf-smoke.sh`

- [ ] **Step 1:** `tests/pdf-smoke.sh SKILL`: a temporary repository in a path with a space, the reference example, the real browser of the machine; exit 0 only when `pdf=` is a file that starts with `%PDF-`. Run it here for `dcb-learn` and `dcb-architect` → 0.
- [ ] **Step 2:** Restore the two `windows-latest` lines, remove the comment above them, and add a Windows step that runs the smoke test for both skills. Push.
- [ ] **Step 3:** Fix what fails on Windows, one commit per cause. If the job passes 60 minutes, turn its three shards into three jobs, and tell the maintainer the new check names, because the protection of `main` lists the old one.
- [ ] **Step 4:** Every job green. Commit `ci: restore the Windows job`.

### Task 7: Documentation

**Files:** Modify `README.md`, `SECURITY.md`, `CHANGELOG.md`, `docs/specs/07-security.md` (invariants 5 and 7), `docs/specs/08-quality-and-testing.md`, `docs/plans/00-roadmap.md`, `docs/plans/planned-skills.md`, `tests/unit/install.bats`

- [ ] **Step 1:** Add `dcb-architect` to `install_dry_run_lists_each_skill_for_each_agent`; it passes without touching `install.sh`.
- [ ] **Step 2:** Update the documents, undo the "paused" notes about Windows in the README, spec 08, the roadmap and `planned-skills.md`, and correct the spec where the implementation settled something else. Commit `docs(architect): document dcb-architect`.

### Task 8: Verification and merge

- [ ] **Step 1:** Full suite and lint locally with `sh` and `dash`; CI green on every job, Windows included.
- [ ] **Step 2:** Review of the whole branch, then the security review against T1–T17 (spec 07) and spec §8, recorded in the merge message.
- [ ] **Step 3:** Merge into `develop` with `--no-ff`, push, CI green on `develop`.

The acceptance of spec §7, one real design by the maintainer, is not part of this plan's gates. It is due before the release.
