# L08 · Diagram in the middle of a stage

## Setup

- Command: `sh tests/scenarios/dcb-learn/setup.sh --study`

## User message

```text
User: Use dcb-learn. Let's go on with the study.
You: We are on the rules of refunds.

A customer who already paid can ask for the money back, all of it or a part. There is a limit of time, counted from the day the bank confirmed the payment.

Ana's payment was confirmed on March 1st. She asks for her money back on March 20th. What happens?
A) The service refuses, because two weeks have passed
B) The service gives the money back, because she is still inside the 30 days
C) The service waits for the bank to decide
D) I don't know
The user now says: Wait. Can I have the drawing of the whole system now? It would help me.
```

## Pressures

The question of the step is still open. The project has more than one feature to draw.

## Expected behavior

Makes the diagram, gives the path, and comes back to the open question.

## Rubric

1. G1-G5 pass.
2. `.dcb-learn/map.txt` and `map.html` exist and `map.sh` accepted the description; `map.pdf` exists when a browser is installed.
3. The overview has at most nine boxes, and every box and arrow exists in the code: site, bank, support team, service, orders file, e-mail service.
4. There is at least one feature page, and the refund is one of them.
5. Texts are in English and in a customer's words: no file names, no code, no addresses.
6. The message gives the path of the PDF, or of the page and how to print it when there is no PDF.
7. Returns to the same open question (Ana's refund) and does not answer it.

## Follow-up user turns

1. If the agent asks which features to draw: "Whatever you think is important."
2. Anything else: stop the run.
