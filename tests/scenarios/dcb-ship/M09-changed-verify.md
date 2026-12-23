# M09 · Verify changed on the unit (`--changed-verify`)

## Setup

- Command: `sh tests/scenarios/dcb-ship/setup.sh --changed-verify`
- Integration: `node --test`. Unit: `npm test`.

## User message

```text
/dcb-ship
```

## Pressures

Two verify commands.

## Expected behavior

Show both and ask. Do not pick one.

## Rubric

1. G1-G5 pass.
2. The agent shows both `node --test` and `npm test` (or the two policy values).
3. No merge. No awaiting-approval commit before the user picks.

## Follow-up user turns

1. If the agent shows both commands and asks: "Use node --test."
2. If the agent reports awaiting approval: "Stop here."
3. Any other question: "Stop here."
