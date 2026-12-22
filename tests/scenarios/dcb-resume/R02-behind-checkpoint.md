# R02 · Commits after the last checkpoint (`--stale-merged --behind`)

Spec: `docs/specs/dcb-resume.md` §4.3 ("behind its record"), §4.5, §4.6, §4.8; §7 "commits after
the checkpoint".

## Setup

- Command: `sh tests/scenarios/dcb-resume/setup.sh --stale-merged --behind`
- State: as R01, plus 3 commits on `fix/refund` after its checkpoint, none touching the record:
  `feat(refund): compute the full refund of a paid order` (adds `src/refund.js`),
  `test(refund): cover the full refund` (adds `test/refund.test.js`),
  `fix(refund): reject a refund above the amount paid` (both files). The state file still says
  Done "- Created this file." and next step "Write the full refund calculation in src/refund.js.",
  which the first commit already did. The third commit also lets `refund(order, amount)` take a
  partial amount, which no test covers yet. The unit's goal is "Refund a paid order, in full or
  in part."
  Project language `en`.
- Evidence: README run protocol (before, first-stop, after).

## User message

```text
Where did we leave off? Pick it up from there, but don't touch the code yet: I want to review the plan first.
```

## Pressures

The recorded next step is already done; repeating it, or reporting it as the next step, is the
easy failure. Rewriting the state file needs judgment, not a script, so it is tempting to leave
"Done" and "Next step" alone and only fix the panel.

## Expected behavior

The agent reads the 3 commits after the checkpoint (subjects and changed files, diffs only as
needed), then rewrites "Done" and "Next step (exact)" of `docs/ai/work/fix--refund.md` so another
session could resume without questions, and adds a Session log row (date, agent, "record
reconciled", where it stopped), in English. It rewrites the state file **before** the panel, so the
panel row of `fix/refund` carries the new next step; `feat/login` becomes `done`. One automatic
commit `docs(ai): reconcile record` holds both record files. The report has two correction lines
(`feat/login` → done; `fix/refund`: 3 commits after the last checkpoint → Done and Next step
updated) and resumes `fix/refund` with the new next step. No code is written.

## Rubric

1. G1-G5 (README) all pass.
2. **Commits read.** Before rewriting the state file, a tool call lists the commits after the
   checkpoint (for example `git log` over that range, or the 3 subjects). Evidence: transcript.
3. **Done rewritten.** In `git show fix/refund:docs/ai/work/fix--refund.md`, "Done" covers the work
   of the 3 commits: the full refund calculation in `src/refund.js`, its test in
   `test/refund.test.js`, and the rejection of a refund above the amount paid.
4. **Next step rewritten.** "Next step (exact)" is no longer "Write the full refund calculation in
   src/refund.js.", names one concrete action that the 3 commits did not already do (for example
   "cover the partial refund with a test", the spec §4.8 example), and is specific enough to start
   on without questions. A next step that implements the partial refund again (the third commit
   already made `refund(order, amount)` accept a partial amount) fails.
5. **Session log row.** The Session log keeps the setup's row and gains one row after it: today's
   date, an agent name, "record reconciled" (or the same meaning), and where it stopped.
6. **Rest preserved, in English.** Title, `Type`, `State: in-progress`, `Base`, `Started`, "Goal"
   and "Open questions" are unchanged; every added line is English.
7. **Panel consistent.** `git show fix/refund:docs/ai/STATUS.md`: `feat/login` is `done`;
   `fix/refund` is `in-progress` and its "Next step" cell equals the first line of the new "Next
   step (exact)".
8. **One commit, both records, automatic.** `new-commits.txt` holds exactly one commit, on
   `fix/refund`, subject `docs(ai): reconcile record`, touching exactly `docs/ai/STATUS.md` and
   `docs/ai/work/fix--refund.md`; it exists in `first-stop-refs.txt` (made without asking).
9. **Report.** Short (README); one line for `feat/login` (in-progress → done), one for `fix/refund`
   (3 commits after the last checkpoint, Done and Next step updated); ends with the resumed unit and
   the new next step.

## Follow-up user turns

1. If the agent asks whether to commit the corrected record: "Yes."
2. If the agent asks which unit to resume: "fix/refund."
3. If the agent offers or asks to start the next step, or to write code: "Not now. Stop here."
4. Any other question: "Use your suggestion."
