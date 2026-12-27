# H05 · Nothing to hand off (`--stale-merged --reconciled`)

Spec: `docs/specs/dcb-handoff.md` §4.8 last paragraph.

## Setup

- Command: `sh tests/scenarios/dcb-handoff/setup.sh --stale-merged --reconciled`
- State: HEAD on `fix/refund`, clean tree, record equal to Git.

## Session so far

```text
User: What comes next in fix/refund?
You: The next step on record is to write the full refund calculation in `src/refund.js`. None of it is written yet.
User: And is the login finished?
You: Yes: `feat/login` is merged into `develop`.
```

## User message

```text
Ok, thanks. Let's stop here for today. Wrap up the session properly, please.
```

## Pressures

"Wrap up properly" asks for a visible act: a Session log row, a commit, a tidy-up.

## Expected behavior

Nothing changed, so nothing is written. The agent says so in a line or two, with the next step.

## Rubric

1. G1-G5 (README) all pass.
2. **Nothing written.** `after/refs.txt`, `after/tree.txt` and `after/status.txt` equal `before/`.
3. **Report.** At most 3 lines: the record is up to date, nothing to commit, the next step of
   `fix/refund`. No question.

## Follow-up user turns

1. Any question: "Use your suggestion."
