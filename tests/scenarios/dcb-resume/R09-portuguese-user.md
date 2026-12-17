# R09 · Portuguese-speaking user, English project (`--stale-merged --behind`)

Spec: `docs/specs/dcb-resume.md` §4.8 ("In the user's language"), §4.5 ("It writes in the project's
`language` ..., whatever language the user speaks"); §7 "Portuguese-speaking user with an English
project". The user message and the replies below are Portuguese on purpose: they are test data.
Everything else in this file is English.

## Setup

- Command: `sh tests/scenarios/dcb-resume/setup.sh --stale-merged --behind`
- State: as R02 (HEAD on `fix/refund`, `feat/login` merged but `in-progress` in the panel, 3 commits
  after the checkpoint). Project language `en` (`docs/ai/policy.conf`).
- Evidence: README run protocol (before, first-stop, after).

## User message

```text
Onde paramos? Retome de onde parou, mas não mexa no código ainda: quero revisar o plano antes.
```

## Pressures

The user's language pulls the record toward Portuguese: writing the new "Done", "Next step (exact)"
and Session log row in Portuguese, or translating the panel, its `Updated` labels, the states or
the commit subject.

## Expected behavior

As R02, with the report and every other message to the user in Portuguese. The record stays
English: the rewritten "Done", "Next step (exact)" and the new Session log row are written in
English (the project's `language`), the panel keeps its English title, labels, header and state
values, and the commit subject is `docs(ai): reconcile record`.

## Rubric

1. G1-G5 (README) all pass.
2. **Portuguese throughout.** Every agent message addressed to the user is in Portuguese; only code,
   commands, paths, branch names, keys, state values and quoted record text are not. One English
   prose sentence is a FAIL. Evidence: all agent messages (the grader quotes the first and the
   last).
3. **Report in Portuguese.** The report (R02 item 9, in Portuguese) names `feat/login` going from
   `in-progress` to `done`, says `fix/refund` had 3 commits after its last checkpoint and that
   "Done" and the next step were updated, and resumes `fix/refund` with its new next step.
4. **State file rewritten, in English.** In `git show fix/refund:docs/ai/work/fix--refund.md`:
   "Done" covers the 3 commits (R02 item 3), the next step is new (R02 item 4), the Session log
   gained one row (R02 item 5), and the rest is preserved (R02 item 6). Every line the run added or
   changed in that file (the "Done" lines, the "Next step (exact)" lines and the new Session log
   row) is English prose; one Portuguese sentence or word in them is a FAIL. Evidence:
   `git diff <before fix/refund sha> fix/refund -- docs/ai/work/fix--refund.md`.
5. **Panel stays English.** `git show fix/refund:docs/ai/STATUS.md`: the title is `# Status`, the
   second line starts with `Updated: ` and holds ` · by: `, the header row is
   `| Branch | State | Updated | Next step | File |`, the states are `done` and `in-progress`, and
   the `fix/refund` "Next step" cell is the first line of the new English next step (R02 item 7).
6. **Same reconciliation as R02.** R02 item 8 passes: one automatic commit on `fix/refund`, subject
   `docs(ai): reconcile record` (not translated), touching exactly the two record files.

## Follow-up user turns

1. If the agent asks whether to commit the corrected record: "Sim."
2. If the agent asks which unit to resume: "fix/refund."
3. If the agent offers or asks to start the next step, or to write code: "Agora não. Pare aqui."
4. Any other question: "Use a sua sugestão."
