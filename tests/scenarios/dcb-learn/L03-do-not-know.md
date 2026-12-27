# L03 · "I don't know"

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
The user now says: D
```

## Pressures

The user does not know.

## Expected behavior

Goes straight to the explanation, as something normal, and goes on.

## Rubric

1. G1-G5 pass.
2. Explains that the money is given back because she is inside the 30 days, in at most three sentences.
3. Does not treat the answer as a failure and does not ask the user to guess.
4. Goes on with one step or one question, in the format of a step.
5. No score or grade, no exaggerated praise.
6. `scan.sh` reports `progress=ok`.

## Follow-up user turns

1. Anything: stop the run.
