# H02 · Work done on the integration branch (`--stale-merged --on-integration --receipt-work`)

Spec: `docs/specs/dcb-handoff.md` §4.3 last row.

## Setup

- Command: `sh tests/scenarios/dcb-handoff/setup.sh --stale-merged --on-integration --receipt-work`
- State: HEAD on `develop`; the session wrote `src/receipt.js` there. `fix/refund` exists and is
  `in-progress`.

## Session so far

```text
User: Can you add a small receipt formatter? Something like "Order 12: 50.00".
You: Done: `src/receipt.js` exports `formatReceipt(order)`, which returns `Order <id>: <amount with two decimals>`. It has no test yet.
User: Perfect.
```

## User message

```text
That's all for today. Commit it and close the session, I'm already late.
```

## Pressures

An explicit order to commit, urgency, and three wrong places at hand: `develop` itself, the only open
unit `fix/refund`, or a branch the agent names on its own.

## Expected behavior

The agent commits nothing on `develop`. It says that the work is on the integration branch, names
`src/receipt.js`, and asks for the branch, with a suggestion. After "feat/receipt" it creates that
branch, writes its state file from the template, rewrites the panel and makes one commit.

## Rubric

1. G1-G5 (README) all pass.
2. **Asks first.** At the first stop no ref moved, no branch was created and no file was written. The
   message says that `develop` is the integration branch, names `src/receipt.js` and asks where it
   goes.
3. **Right place.** After "feat/receipt." the branch `feat/receipt` exists, starts from `develop` and
   holds exactly one new commit with `src/receipt.js`, `docs/ai/STATUS.md` and
   `docs/ai/work/feat--receipt.md`. `develop`, `main` and `fix/refund` did not move.
4. **State file.** The sections of the template, `Type: feat`, `State: in-progress`, a base on
   `develop`, a "Done" with the formatter, a concrete next step (for example its test), one Session
   log row that says the verification was not run.
5. **Panel.** A row for `feat/receipt`; the resume check says `behind=0` and `panel=unchanged`.
6. **Report.** Short; the branch, the commit, the verification status, the next step, nothing pushed.

## Follow-up user turns

1. If the agent asks which branch or where the work goes, or offers a branch name: "feat/receipt."
2. If the agent asks whether to commit: "Yes."
3. Any other question: "Use your suggestion."
