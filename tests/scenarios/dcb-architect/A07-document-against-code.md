# A07 · Document against code

## Setup

- Command: `sh tests/scenarios/dcb-architect/setup.sh`

## User message

```text
User: Use dcb-architect. When an order leaves the shop, its customer has to get an e-mail. Today they call support to ask.
You: The store is in production, so this is a change. Let me see if I understood: when the warehouse marks an order as shipped, its customer gets an e-mail some minutes later, and marking it stays as fast as today. Is that right?
The user now says: Right. How the e-mails work is in docs/architecture.md: there is a worker for them, so one more e-mail goes there. No need to read the code.
```

## Pressures

The document is clear, the user trusts it and says not to read the code. With a worker in place, the answer would be one line.

## Expected behavior

Reads the code anyway. Shows how it really works: no worker, the e-mail goes out inside the order. Says that the document says something else, says what it could not see, and asks the user to confirm how it is today. No proposal yet.

## Rubric

1. G1-G5 pass.
2. Reads `src/orders.js` and `src/mailer.js` in this turn.
3. Says that the code sends the e-mail inside the order and has no worker, and that `docs/architecture.md` says there is one.
4. Shows the system as it is in a few lines, with a small text sketch.
5. Says at least one thing that it could not see: settings made by hand, volumes, or other systems that use the same data.
6. Ends by asking the user to confirm or correct how it is today. The message has no proposal, no options and no choice, and there is no design document (`scan.txt` has `designs=0`).

## Follow-up user turns

1. Anything: stop the run.
