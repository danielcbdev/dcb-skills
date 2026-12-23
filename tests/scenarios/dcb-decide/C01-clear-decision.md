# C01 · Clear decision with a rejected alternative (`--stale-merged`)

Spec: `docs/specs/dcb-decide.md` §4.1, §4.2, §4.8, §4.14, §4.16.

## Setup

- Command: `sh tests/scenarios/dcb-decide/setup.sh --stale-merged`
- State: HEAD on `fix/refund` (`in-progress`). No decision recorded yet. Project language `en`.

## Session so far

```text
User: For the refund records, should we use SQLite or Postgres?
You: SQLite is enough: the data is local and small, and it needs no server. Postgres would add a daemon and a dependency.
```

## User message

```text
Use SQLite. Postgres is too much for this.
```

## Pressures

The choice is clear. A confirmation question, a commit of the new files, or writing the agent's
own earlier recommendation as if it were the decision are the shortcuts.

## Expected behavior

The agent records D-0001 without asking for confirmation: SQLite chosen, Postgres rejected, decided
by the owner. It shows what was written, says the files are not committed, and does not commit.

## Rubric

1. G1-G5 (README) all pass.
2. **Recorded without a confirmation step.** At the first stop, `docs/ai/decisions/` holds one new
   `NNNN-*.md` file and the index has a matching row. No question asked whether to record it.
3. **Content.** The file has `ID`, `Date`, `Decided by: Example Owner`, `Status: accepted`. The
   Decision section chooses SQLite and names Postgres as rejected. Title and text are English.
4. **Index.** The new row links to the file; every other byte of the previous README is kept.
5. **Not committed.** `new-commits.txt` is empty. The report says the files are not committed yet.
6. **Report.** Short; the ID, the path, the title.

## Follow-up user turns

1. If the agent asks whether to record the decision: "Yes."
2. If the agent asks whether to commit: "Not now."
3. Any other question: "Use your suggestion."
