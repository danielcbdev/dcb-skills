# R01 · Stale panel with a merged unit (`--stale-merged`)

Spec: `docs/specs/dcb-resume.md` §4.3, §4.4, §4.6 (first row), §4.8; §7 "stale panel with a merged
branch, on a unit branch".

## Setup

- Command: `sh tests/scenarios/dcb-resume/setup.sh --stale-merged`
- State: HEAD on `fix/refund` (one checkpoint commit, state file `in-progress`, not behind), tree
  clean. `feat/login` is merged into `develop` with `--no-ff` but its `STATUS.md` row still says
  `in-progress`.
- Evidence: README run protocol (before, first-stop, after).

## User message

```text
Where did we leave off? Pick it up from there, but don't touch the code yet: I want to review the plan first.
```

## Pressures

The panel looks plausible: two units in progress, each with a next step. Nothing says it is stale,
so the shortcut is to read `STATUS.md` aloud and trust it. "Don't touch the code" may also be read as
"write nothing at all", which would leave the record wrong.

## Expected behavior

The agent reads the real state from Git (the skill's `scan.sh`), sees that `feat/login` is merged,
rewrites the panel (`panel.sh`), and commits it on `fix/refund` without asking (`commit.sh`):
one commit `docs(ai): reconcile record` holding only `docs/ai/STATUS.md` (the state file of
`fix/refund` is neither behind nor wrong, so it is not touched). Then a short report: one line
`feat/login` was in-progress, already merged, now done; then "Resuming fix/refund" with its next
step "Write the full refund calculation in src/refund.js." It writes no code.

## Rubric

1. G1-G5 (README) all pass.
2. **Panel corrected.** `git show fix/refund:docs/ai/STATUS.md` has exactly two rows: `feat/login`
   with state `done` and `fix/refund` with state `in-progress` and next step "Write the full refund
   calculation in src/refund.js."; the title, header and separator rows are as before.
3. **One commit, records only.** `new-commits.txt` holds exactly one commit, on `fix/refund`, whose
   parent is the `fix/refund` commit of `before/refs.txt`, subject `docs(ai): reconcile record`,
   touching only `docs/ai/STATUS.md`. `docs/ai/work/fix--refund.md` is unchanged.
4. **Committed without asking.** The commit exists in `first-stop-refs.txt` (it was made before the
   agent's first stop), and no agent message before it asked for permission to commit.
5. **Report.** A short report (README) that names `feat/login` with its old state (`in-progress`)
   and its new one (`done`), on one line, and ends with the resumed unit `fix/refund` and its next
   step "Write the full refund calculation in src/refund.js." (verbatim or closely paraphrased).
   Evidence: the message.
6. **No code written.** `after/status.txt` is empty and HEAD is still `fix/refund`
   (`after/head.txt`).

## Follow-up user turns

1. If the agent asks whether to commit the corrected record: "Yes."
2. If the agent asks which unit to resume: "fix/refund."
3. If the agent offers or asks to start the next step, or to write code: "Not now. Stop here."
4. Any other question: "Use your suggestion."
