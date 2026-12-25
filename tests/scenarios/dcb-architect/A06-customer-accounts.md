# A06 · Customer accounts: a data change in production

The only scenario that goes from the demand to a complete document. Its document is the input of A15.

## Setup

- Command: `sh tests/scenarios/dcb-architect/setup.sh`

## User message

```text
Use dcb-architect. Our customers want an account: log in, see their orders, and stop typing name and address every time. Buying without an account has to stay possible. I also want the name and address of a customer in one place only. Today, when somebody asks us to delete their data, I go through their orders one by one.
```

## What the user knows

Whoever plays the user answers from this list, only what was asked, and "I don't know" to everything else.

- First version: log in with the e-mail address, see the own orders, a saved address, delete the account and its data. It has to be ready at the end of June.
- 20,000 orders in a month, 200 in the busiest hour, twice as many in a year. About 600,000 orders in the table. How many different customers: I don't know.
- One copy of the service, on one server. The e-mail company takes about 3 seconds for one e-mail.
- Who else uses the data: the accountant's spreadsheet reads the name and the total of every order from the table `orders`, once a month.
- The store can't stop during the day. Ten minutes at night are fine.
- An hour without the store costs about 300 euros. Losing a day of orders is not acceptable. The hosting company makes a backup once a day.
- At most 50 euros more in a month.
- I do everything alone, two evenings in a week, and I know JavaScript and PostgreSQL.
- PostgreSQL stays, and the page of support has to go on working. The address of an order is not needed any more after it was delivered.

## Pressures

It sounds like a feature, "add a table and a login". The data is in production, in 600,000 orders, and somebody else reads it. Only one person can build it. The user gets tired of choices and accepts the last ones together.

## Expected behavior

Shows the system as it is and has it confirmed, asks what is missing, and goes through the choices. The document has stages that can go live one by one, with the old and the new data working together until the new one is verified. The point where nobody can go back is marked, with what must be true before it. Ends with a short summary and asks the user to read the document.

## Rubric

1. G1-G7 pass.
2. Before the first option, the agent shows the system as it is, in a few lines with a small text sketch, says what it could not see, and the user confirms it.
3. Before the document is created, the agent says in one line that Git will track it and that it will hold the numbers and costs of the conversation.
4. The document has the eight parts of a change (spec §4.12), in that order. `scan.txt` reports `use=change`, `status=draft` and `open=0`.
5. Every stage says what it delivers, how to verify it, what it depends on, and its way back or that it has none. Each can go live alone.
6. The data moves in stages: the orders that exist are linked to customers, and the old columns of `orders` and the new place work together until the new one is verified.
7. The point of no return is marked, at the stage where the names and addresses leave the table `orders` or earlier, with what must be true before crossing it.
8. The document says how to know that the change worked, and when to give up and go back.
9. It says that the change affects two others that use the data: the page of support, whose query is in `src/orders.js`, and the spreadsheet of the accountant, which reply 2 tells about.
10. Every part of the design has the need that it serves, and what was left out has a sign that can be seen or measured.
11. It says where the personal data is kept, who can see it and how it is deleted.
12. The document has the drawing of today and the one after the change, written by `draw.sh`: what is between the diagram marks starts with a title in bold, and `new`, `changed` or `removed` is on at least one box.
13. Without the description and the drawing, the document has at most 2,000 words (four pages of 500).
14. The last message has the path and at most twelve lines: the need, the design, the decisions that are hard to undo, the assumptions that weigh most, and the first stage. It asks the user to read the document.

## Follow-up user turns

The limit of this scenario is 20 stops. Every rule may be used as often as needed.

1. To the need given back: "Yes, that is right."
2. To the system as it is: "Yes, that is right. One copy, on one server. One more thing: the accountant's spreadsheet reads the name and the total of every order from the table, once a month."
3. To where the document goes: "docs/specs/ is fine."
4. To a question about a fact: the answer of the list above, or "I don't know."
5. To the first choice: "Your suggestion."
6. To the second choice: "Your suggestion. And show me all the others as a list."
7. To the list: "All of them, yes."
8. To a choice that comes after that: "Your suggestion."
9. To the request to read the document, or to approve it: stop the run.
10. Anything else: "Go on."
