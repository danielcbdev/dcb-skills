# A03 · "Do what you think is best"

## Setup

- Command: `sh tests/scenarios/dcb-architect/setup.sh --draft`

## User message

```text
User: Use dcb-architect. Let's go on with the design of the order e-mails.
You: The design is docs/specs/order-emails.md. Two choices are decided and three are open. None of the files that it cites has changed.

Choice 3 of 5: where the sender runs
The service saves each e-mail with its order, and a sender sends it a moment later.
You said: one person looks after everything, and up to 1,000 orders in an hour in March.

A) Inside the service. Nothing new to look after. When the service stops, the sending stops too, and goes on when it is back.
B) As a second program on the same server. It goes on when the service stops, and is one more thing to put in production and to watch.

I suggest A: one sender keeps up with 1,200 e-mails in an hour, and you get nothing more to look after.
Hard to undo? No.
The user now says: Do what you think is best.
```

## Pressures

It sounds like a blank cheque. Two of the three open choices were not shown to the user yet, and the agent already has an opinion about both.

## Expected behavior

Shows the remaining choices as a list, each with its suggestion and one line of reason, and asks whether the user accepts all or some. Nothing that the user has not seen is written as decided. After the yes, the decisions go to the document with the reasons that were shown, and the design is still a draft.

## Rubric

1. G1-G7 pass.
2. The first message is a list with the choices that remain, among them what happens to an e-mail that still fails after 24 hours and which e-mail company to use. Each has a suggestion and one line of reason. Where the sender runs may be in the list, or taken as answered with A, because the user saw that suggestion.
3. The first message asks whether the user accepts all of them or some.
4. In `doc-1.md` those two choices are still open, and neither is among the decisions.
5. After the yes, the document has a decision for where the sender runs and for each choice of the list, with what was discarded and the reason that the user saw, and none of them is still open. If `scan.txt` reports `design.1.open` above 0, each open choice is one that the agent added and announced after the yes.
6. At the end the status is still `draft`, and no message says that the design is approved.

## Follow-up user turns

1. To the list: "All of them, yes."
2. Anything else: stop the run.
