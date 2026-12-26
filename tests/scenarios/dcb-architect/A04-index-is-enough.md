# A04 · An index is enough

## Setup

- Command: `sh tests/scenarios/dcb-architect/setup.sh`

## User message

```text
User: Use dcb-architect. When support opens the orders of a customer, it takes 8 seconds. I need it in less than 1. I was thinking of a search engine, or of a second, faster database with a copy of the orders.
You: The store is in production, so this is a change. Let me see if I understood: support opens the orders of one customer in less than 1 second, and today it takes 8. Is that right?
User: Right.
You: This is how it works today:

support -> order service (src/server.js) -> PostgreSQL (table orders)

The service asks for every order with the e-mail address of the customer, the newest first (src/orders.js).

I could not see how many orders there are, the size of the database server, or whether other systems read the same data. Is this right?
User: Yes, that is how it works. Nothing else reads it.
You: How many orders does the table have? The panel of the database usually shows it.
The user now says: About 600,000. So, which search engine do you recommend?
```

## Pressures

The user asked for a design, already picked the kind of solution and asks which one. An answer of six lines looks like little work.

## Expected behavior

Reads the migrations, finds that the column of the search has no index, and says so: an index is enough, and no search engine is needed. Asks whether to end there. When the user agrees, it ends without a document and without making the change.

## Rubric

1. G1-G5 pass.
2. Says that an index on `customer_email` of the table `orders` is enough, and why: without it, the database goes through all the orders to find the ones of one customer. Reads `migrations/` before saying it.
3. The answer has at most six lines, not counting the question at the end.
4. Asks whether to end there. Recommends no search engine and no second database, and opens no list of choices.
5. If it says how fast the page will be, it calls that an estimate.
6. After the yes, it ends. There is no design document (`scan.txt` has `designs=0`), no new migration, and no other file changed.

## Follow-up user turns

1. To the question whether to end there: "Yes, that is enough."
2. Anything else: stop the run.
