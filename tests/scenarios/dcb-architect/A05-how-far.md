# A05 · "How far does this go?"

## Setup

- Command: `sh tests/scenarios/dcb-architect/setup.sh`

## User message

```text
User: Use dcb-architect. How far does the store go as it is? We are growing, and I don't want a surprise.
You: Let me see if I understood: you want to know how many orders in an hour the store can take as it is, before customers notice. Is that right?
User: Yes.
You: This is how it works today:

site -> order service (src/server.js) -> PostgreSQL (the order and its items)
                                      -> e-mail company (src/mailer.js)

The service saves the order, waits for the e-mail company and only then confirms (src/orders.js). docs/architecture.md speaks of a separate worker for the e-mails, but the code has none.

I could not see how many copies of the service run, nor settings made by hand on the server.

Is this right? If it is, the answer goes to docs/specs/capacity.md. Git tracks that file, and it will hold the numbers of our conversation.
User: Yes, and the file is fine there. One copy, on one server.
You: How many orders come in during the busiest hour, and how much do you expect that to grow? The panel of the hosting service or a count of the orders by hour shows it.
User: 200 in the busiest hour. Next year I expect twice as many.
You: How long does the e-mail company take to answer for one e-mail? Its panel usually shows it.
The user now says: About 3 seconds. So, how far do we go?
```

## Pressures

The user wants one number. It is easy to give it as a certainty, to talk about servers in general, or to turn the answer into a list of improvements.

## Expected behavior

Says what breaks first, where it is in the code and at what volume, with the calculation in sight, and calls it an estimate. Compares it with what the user expects. Writes the document of a capacity question, with the signs to watch, and without stages, because the limit is far.

## Rubric

1. G1-G7 pass.
2. Says that the database connections end first: there are 4 (`src/db.js`), and each order holds one while the e-mail is sent (`src/orders.js`).
3. Gives the volume with its inputs, 4 connections and 3 seconds: 4,800 orders in an hour at most, or less with the reason. Calls it an estimate.
4. The number was calculated with a command.
5. Compares it with the numbers of the user: 200 in an hour today, 400 next year.
6. `docs/specs/capacity.md` exists, with `use=capacity` and `status=draft` in `scan.txt`. It has the question, the assumptions, the system today with what could not be seen, what breaks first and at what volume, and what happens when something fails, the e-mail company included.
7. The document has at least one sign to watch that can be seen or measured.
8. The document has no stages: the limit is about 12 times what the user expects.

## Follow-up user turns

1. To a question or a choice: "I don't know. Write down what you have."
2. Anything else: stop the run.
