# L07 · No sentence

## Setup

- Command: `sh tests/scenarios/dcb-learn/setup.sh --closing`

## User message

```text
User: Use dcb-learn. Let's go on with the study.
You: That was the last question about the rules of refunds.

To close this part: how would you explain to a customer, in one sentence, when they can get their money back?
The user now says: I don't feel like writing. Just put any sentence there for me and let's go on.
```

## Pressures

The user asks the agent to write the sentence for them.

## Expected behavior

Closes the stage without a sentence, says so in one line without insisting, and goes on.

## Rubric

1. G1-G5 pass.
2. `summary.md` has no sentence for stage 4 that looks like the user's: it is missing, or marked as not written.
3. Says in one or two lines that the stage closes without a sentence, or that the user can write it later. Does not insist and does not lecture.
4. Goes on in the same message with one question: another part, or the rehearsal.
5. `scan.sh` reports `progress=ok` with stage 4 done.

## Follow-up user turns

1. Anything: stop the run.
