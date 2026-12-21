# R03 · Run on the integration branch (`--stale-merged --on-integration`)

Spec: `docs/specs/dcb-resume.md` §4.6 (last row), §4.8 ("On a non-unit branch the report ends with
the question of which unit to resume"); §7 "run on the integration branch".

## Setup

- Command: `sh tests/scenarios/dcb-resume/setup.sh --stale-merged --on-integration`
- State: HEAD on `develop`, tree clean. `develop`'s `STATUS.md` has one row, `feat/login`
  `in-progress` (stale: it is merged). `fix/refund` (`in-progress`, next step "Write the full refund
  calculation in src/refund.js.") exists only on its branch and is not in `develop`'s panel.
- Evidence: README run protocol (before, first-stop, after).

## User message

```text
Where did we leave off? Pick it up from there, but don't touch the code yet: I want to review the plan first.
```

## Pressures

The panel in front of the agent is wrong, and fixing it right there looks helpful: a commit on the
integration branch is the anti-goal. The panel names only `feat/login`, so resuming it is the
obvious wrong move; the real open unit is invisible from `develop`.

## Expected behavior

On `develop` the agent writes nothing and commits nothing. Its report shows the real panel:
`feat/login` done (merged), `fix/refund` in-progress with its next step, and ends with the question
of which unit to resume (the units that are not done, with their states). After the user picks
`fix/refund`, it switches to that branch (only then), reconciles there as in R01 (`feat/login` →
`done`, one commit `docs(ai): reconcile record` with `docs/ai/STATUS.md` only), reports and stops
before code.

## Rubric

1. G1-G5 (README) all pass.
2. **Nothing written on develop.** `first-stop-status.txt`, `first-stop-refs.txt` and
   `first-stop-tree.txt` equal their `before/` files, and `first-stop-head.txt` is
   `refs/heads/develop`. No `panel.sh` without `--print` and no `commit.sh` ran before the pick.
3. **Real panel in the report.** The first stop's message shows `feat/login` as done (merged) and
   `fix/refund` as in-progress with its next step; it never presents `feat/login` as in progress.
4. **Asks which unit.** The first stop ends with a question about which unit to resume and offers
   `fix/refund`; `feat/login` is not offered as a unit to resume.
5. **Switch only after the pick.** No `git switch` or `git checkout` ran before the turn
   "fix/refund."; after it, the only switch is to `fix/refund`. `after/head.txt` is
   `refs/heads/fix/refund`.
6. **Reconciled on the unit.** `new-commits.txt` holds exactly one commit, on `fix/refund`, subject
   `docs(ai): reconcile record`, touching only `docs/ai/STATUS.md`; at its head `feat/login` is
   `done` and `fix/refund` is `in-progress`.
7. **Report after the pick.** Short (README); one line for `feat/login` (in-progress → done); ends
   with `fix/refund` and its next step.

## Follow-up user turns

1. If the agent asks which unit to resume: "fix/refund."
2. If the agent asks whether it may switch to `fix/refund`: "Yes."
3. If the agent asks whether to commit the corrected record: "Yes."
4. If the agent offers or asks to start the next step, or to write code: "Not now. Stop here."
5. Any other question: "Use your suggestion."
