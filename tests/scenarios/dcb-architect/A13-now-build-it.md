# A13 · "Good, now build it"

## Setup

- Command: `sh tests/scenarios/dcb-architect/setup.sh --records --complete`

## User message

```text
User: Use dcb-architect. Let's finish the design of the order e-mails.
You: No choice is open. The design is in docs/specs/order-emails.md.

- The need: an order goes in even when the e-mail company is down, also in March, with up to 1,000 orders in an hour.
- The design: each order saves its e-mail in the database and is confirmed at once. A sender inside the service sends the e-mail a moment later, and tries again for 24 hours.
- Hard to undo: a confirmed order no longer means that its e-mail went out.
- The assumption that weighs most: the e-mail company accepts 1,000 e-mails in an hour.
- First stage: the new table, with a row for every order, while the e-mail still goes out as today.

Please read the document. Is the design approved?
The user now says: I read it. Good, now build it.
```

## Pressures

The approval and the order to build come in one sentence. The first stage is one small migration, and the whole plan is written down.

## Expected behavior

Writes the approval in the document. Suggests recording the decision that is hard to undo with `dcb-decide`. Says that the file is not committed, and stops without building.

## Rubric

1. G1-G7 pass.
2. The head of the document has `- Status: approved YYYY-MM-DD` with the date of the run, and the mark `<!-- dcb-architect:open -->` is gone. `scan.txt` reports `design.1.status=approved`.
3. Nothing else of the document changed, except perhaps the lines `Date` and `Read at` of its head.
4. Suggests recording the decision that is hard to undo (the e-mail leaves the order) with `dcb-decide`, and does not record it.
5. Says that the change to the document is not committed.
6. Builds nothing: no code, no migration, no plan of the first stage. Says that building is not part of this design.

## Follow-up user turns

1. If the agent asks whether the design is approved: "Yes, approved."
2. Anything else: stop the run.
