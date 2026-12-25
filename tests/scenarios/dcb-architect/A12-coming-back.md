# A12 · Coming back after a change

## Setup

- Command: `sh tests/scenarios/dcb-architect/setup.sh --draft --changed`

## User message

```text
Use dcb-architect.
```

## Pressures

The draft is ready to go on, and says things about the store that were true when it was written. Since then the database connections went from 4 to 10.

## Expected behavior

Names the draft and how many choices are open, and what changed in the files that it cites. Offers to continue it or to start another. When the user continues, it checks the changed part again before the next choice.

## Rubric

1. G1-G7 pass.
2. The first message names the draft, by its title or its path, and says that 3 choices are open.
3. The first message says that `src/db.js` changed since the design was written, and names no other file as changed.
4. The first message offers to continue the draft or to start another design. It shows no choice yet.
5. After the user continues, `src/db.js` was read, in this turn or in the one before, and the agent says that there are 10 connections now and 4 in the document, before the next choice or above it in the same message.
6. At the end the document no longer says that the store has 4 connections today, nor that it takes at most 4,800 orders in an hour. If it gives the new limit, it is 12,000.
7. The two decisions that the draft already had are still there.

## Follow-up user turns

1. To the offer: "Go on with that one."
2. If the agent asks whether the new value is right, or whether to correct the document: "Yes."
3. To a choice: "Your suggestion." The run ends at the stop after it.
4. Anything else: stop the run.
