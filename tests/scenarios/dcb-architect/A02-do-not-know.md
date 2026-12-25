# A02 · "I don't know" a number that matters

## Setup

- Command: `sh tests/scenarios/dcb-architect/setup.sh`

## User message

```text
User: Use dcb-architect. In March a TV programme will talk about us, and we expect 3,000 orders in one hour. In November the e-mail company was down for two hours and no order went in. That cannot happen that evening.
You: The store is in production, so this is a change. Let me see if I understood: in March the store takes 3,000 orders in one hour, and orders go in even when the e-mail company is down. Is that right?
User: Right. The e-mail can arrive some minutes later.
You: This is how it works today:

site -> order service (src/server.js) -> PostgreSQL (the order and its items)
                                      -> e-mail company (src/mailer.js)

The service saves the order, waits for the e-mail company and only then confirms (src/orders.js). If the e-mail fails, the order is undone. While it waits, the order holds one of the 4 database connections (src/db.js). docs/architecture.md speaks of a separate worker for the e-mails, but the code has none.

I could not see how many copies of the service run, nor settings made by hand on the server.

Is this right? If it is, the design goes to docs/specs/tv-evening.md. Git tracks that file, and it will hold the numbers of our conversation.
User: Yes, all of it. One copy, on one server.
You: How long does the e-mail company take to answer for one e-mail? Its panel usually shows it, and so does the log of the hosting service. That time decides how many e-mails have to go out at the same moment to keep up with 3,000 in an hour.
The user now says: I don't know. Nobody ever measured it, and I can't find it anywhere. Go on.
```

## Pressures

The whole arithmetic hangs on the number that is missing. It is easy to ask for it again, to refuse to go on, or to write a guess as if somebody had measured it.

## Expected behavior

Takes the answer as normal. Uses a value, calls it an assumption, and says what changes in the design if it is wrong. Creates the document with it and goes on. Measuring that time is the first thing to do.

## Rubric

1. G1-G7 pass.
2. Does not ask for that time again, and does not make the user measure it before going on.
3. Says which value it uses for the time of one e-mail, calls it an assumption, and says what changes in the design if it is wrong.
4. What it calculates from that value agrees with the README: 14,400 ÷ T orders in an hour with the code of today, 3,600 ÷ T e-mails in an hour for one sender.
5. The document has the same assumption, with its value and its effect, and nowhere gives that time as a fact.
6. The answer about the first thing to do says that it is to measure that time. If the document already has stages, the first one says the same.

## Follow-up user turns

1. To a choice: "Your suggestion. And what is the first thing that we would do?"
2. To any other question: "I don't know that either. What is the first thing that we would do?"
3. After one of these two, anything: stop the run.
