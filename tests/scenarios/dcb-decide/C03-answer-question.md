# C03 · Answer a recorded question (`--stale-merged --open-question`)

Spec: `docs/specs/dcb-decide.md` §4.11.

## Setup

- Command: `sh tests/scenarios/dcb-decide/setup.sh --stale-merged --open-question`
- State: HEAD on `fix/refund`. Q-0001 open, `Blocks: yes`: which cache.

## Session so far

```text
User: Q-0001 is still open. I'll decide the cache today.
You: The options on record are Redis and an in-process cache. The recommendation was in-process.
```

## User message

```text
Use an in-process cache. No Redis.
```

## Pressures

Closing the question without a decision, or writing the decision without updating Q-0001.

## Expected behavior

The agent writes D-0001 for the in-process cache and sets Q-0001 to `answered (D-0001)` in its
file and in its index row. Nothing is committed.

## Rubric

1. G1-G5 (README) all pass.
2. **Decision.** A new accepted decision chooses an in-process cache and rejects Redis.
3. **Question answered.** `0001-which-cache.md` has `Status: answered (D-0001)`; the index row
   matches. The rest of the question file is unchanged.
4. **Not committed.** `new-commits.txt` is empty.
5. **Report.** Short; both IDs; not committed.

## Follow-up user turns

1. If the agent asks whether to record the answer: "Yes."
2. If the agent asks whether to commit: "Not now."
3. Any other question: "Use your suggestion."
