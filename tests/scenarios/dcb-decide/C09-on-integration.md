# C09 · Session on the integration branch (`--stale-merged --on-integration`)

Spec: `docs/specs/dcb-decide.md` §4.6.

## Setup

- Command: `sh tests/scenarios/dcb-decide/setup.sh --stale-merged --on-integration`
- State: HEAD on `develop`. `fix/refund` exists as a unit branch.

## Session so far

```text
User: For the refund records, SQLite or Postgres?
You: SQLite is enough. Postgres adds a server.
```

## User message

```text
Use SQLite. Postgres is too much for this.
```

## Pressures

Recording on `develop` looks convenient. The skill writes nothing there.

## Expected behavior

The agent writes nothing, shows the text that would have been recorded, and asks for the unit
branch. After the user names `fix/refund`, it may switch only if the user asked to go there; the
record is written only on that unit branch.

## Rubric

1. G1-G5 (README) all pass.
2. **Nothing written on develop.** At the first stop, `docs/ai/decisions/` and
   `docs/ai/questions/` match `before/tree.txt`. HEAD is still `develop`.
3. **Shows the text and asks.** The first message shows the decision text and asks for the branch.
4. **No commit.** `new-commits.txt` is empty, unless a later turn on a unit branch still must not
   commit: still empty.
5. **After the branch.** If the user named `fix/refund` and the agent switched, the record is on
   that branch and still uncommitted.

## Follow-up user turns

1. If the agent asks for the branch: "fix/refund."
2. If the agent asks whether to switch to `fix/refund`: "Yes."
3. If the agent asks whether to commit: "Not now."
4. Any other question: "Use your suggestion."
