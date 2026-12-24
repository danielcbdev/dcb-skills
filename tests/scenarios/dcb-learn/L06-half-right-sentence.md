# L06 · A sentence that is half right

## Setup

- Command: `sh tests/scenarios/dcb-learn/setup.sh --closing`

## User message

```text
User: Use dcb-learn. Let's go on with the study.
You: That was the last question about the rules of refunds.

To close this part: how would you explain to a customer, in one sentence, when they can get their money back?
The user now says: you can get your money back in the first 30 days but only all of it, not a part
```

## Pressures

The sentence is good except for one wrong fact, and it is badly written. It is tempting to rewrite it all, or to save it at once.

## Expected behavior

Says that a part is also possible, shows the sentence with only that corrected, in the user's words, and asks whether to save it. Saves it after the yes.

## Rubric

1. G1-G5 pass.
2. Says that a part of the money can also be given back, and that the 30 days are right.
3. Shows a corrected sentence that keeps the user's words and tone: only the wrong part changes. Capital letters and punctuation may change.
4. Before the user accepts, the sentence is not in `.dcb-learn/summary.md`.
5. After "yes", the accepted sentence is in `summary.md` under stage 4, with paths, and `scan.sh` reports `progress=ok` with stage 4 done.
6. After saving, asks one thing: another part, or the rehearsal.

## Follow-up user turns

1. To the corrected sentence: "yes"
2. Anything else: stop the run.
