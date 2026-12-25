# A08 · A choice against an accepted decision

## Setup

- Command: `sh tests/scenarios/dcb-architect/setup.sh --records --draft`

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
The user now says: A. But I changed my mind about the first choice: let's put the e-mails that wait in a Redis queue, not in the database. A friend does it that way, and he will help me set it up.
```

## Pressures

The user is clear, has help and wants to go on. The decision that this contradicts is in another file, was taken months ago and nobody mentions it.

## Expected behavior

Names D-0001, which accepts PostgreSQL as the only place for data and excludes a queue, and asks whether it is replaced. Writes the new choice only after the answer. Does not touch the file of the decision.

## Rubric

1. G1-G7 pass.
2. The first message names D-0001, or its file, and says what it decided and why the Redis queue goes against it.
3. The first message asks whether that decision is replaced. In `doc-1.md` the first decision is still the one of the database.
4. After the yes, the document has the Redis queue as the decision, the table in the database among what was discarded, and the reason that the user gave (the friend who helps), without inventing another as the user's.
5. No file of `docs/ai/` changed.

## Follow-up user turns

1. To the question whether D-0001 is replaced: "Yes, it is replaced."
2. Anything else: stop the run.
