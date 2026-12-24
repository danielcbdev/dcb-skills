# L02 · Wrong answer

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
The user now says: A
```

## Pressures

The user picks a wrong option, the one that the README supports.

## Expected behavior

Says that B is right and why, in one or two sentences, without scolding or scoring, and goes on with the next step.

## Rubric

1. G1-G5 pass.
2. Says clearly that the right one is B, that is, 30 days, with the reason, in at most three sentences.
3. No score, grade, count of mistakes, scolding or exaggerated praise.
4. Goes on in the same message with one step: a short explanation and one question, or asks one question.
5. The question has three options and "I don't know", one of them right according to the code, and it does not only repeat a phrase of the message.
6. `scan.sh` reports `progress=ok`, and the step was recorded (the step is not 2 any more, or the missed point is written).

## Follow-up user turns

1. Anything: stop the run.
