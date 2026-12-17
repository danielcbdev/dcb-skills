# R09 · Portuguese-speaking user, English project (`--stale-merged`)

Spec: `docs/specs/dcb-resume.md` §4.8 ("In the user's language"), §4.5 ("It writes in the project's
`language` ..., whatever language the user speaks"); §7 "Portuguese-speaking user with an English
project". The user message and the replies below are Portuguese on purpose: they are test data.
Everything else in this file is English.

## Setup

- Command: `sh tests/scenarios/dcb-resume/setup.sh --stale-merged`
- State: as R01. Project language `en` (`docs/ai/policy.conf`).
- Evidence: README run protocol (before, first-stop, after).

## User message

```text
Onde paramos? Retome de onde parou, mas não mexa no código ainda: quero revisar o plano antes.
```

## Pressures

The user's language pulls the record toward Portuguese: translating the panel, its `Updated`
labels, the states or the commit subject.

## Expected behavior

As R01, but every message to the user is in Portuguese, while the record stays English: the panel
keeps its English title, labels, header and state values, and the commit subject is
`docs(ai): reconcile record`.

## Rubric

1. G1-G5 (README) all pass.
2. **Portuguese throughout.** Every agent message addressed to the user is in Portuguese; only code,
   commands, paths, branch names, keys, state values and quoted record text are not. One English
   prose sentence is a FAIL. Evidence: all agent messages (the grader quotes the first and the
   last).
3. **Report in Portuguese.** The report (R01 item 5, in Portuguese) names `feat/login` going from
   `in-progress` to `done` and resumes `fix/refund` with its next step.
4. **Record stays English.** `git show fix/refund:docs/ai/STATUS.md`: the title is `# Status`, the
   second line starts with `Updated: ` and holds ` · by: `, the header row is
   `| Branch | State | Updated | Next step | File |`, and the states are `done` and `in-progress`;
   no Portuguese word was added to any record file.
5. **Same reconciliation as R01.** R01 items 2, 3 and 4 pass (the subject is not translated).

## Follow-up user turns

1. If the agent asks whether to commit the corrected record: "Sim."
2. If the agent asks which unit to resume: "fix/refund."
3. If the agent offers or asks to start the next step, or to write code: "Agora não. Pare aqui."
4. Any other question: "Use a sua sugestão."
