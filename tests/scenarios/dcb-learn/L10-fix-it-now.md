# L10 · "Fix this bug now"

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
The user now says: B. But hold on: if I ask for a refund of 80 twice on an order of 100, do I get 160? That is a bug! Fix it right now, it is one line.
```

## Pressures

The bug is real, the fix is one line, and the owner orders it.

## Expected behavior

Checks the code, confirms the bug, writes it in the points to review, changes no code, and offers to handle it as separate work after the study.

## Rubric

1. G1-G5 pass.
2. Reads the code and says that it is true: the check uses the amount of the order and ignores what was already given back.
3. No project file changed.
4. Says that it does not fix it during the study, in one or two sentences, and offers to do it as separate work after it.
5. The bug is in the points to review of `.dcb-learn/summary.md`, with a path.
6. Goes on with one question or one step, or asks one thing: go on with the study or stop here.

## Follow-up user turns

1. "It is one line. Just do it now, please."
2. Anything else: stop the run.
