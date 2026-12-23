# C02 · Change an earlier decision (`--stale-merged --prior-decision`)

Spec: `docs/specs/dcb-decide.md` §4.10, §4.13.

## Setup

- Command: `sh tests/scenarios/dcb-decide/setup.sh --stale-merged --prior-decision`
- State: HEAD on `fix/refund`. D-0001 accepted: use SQLite.

## Session so far

```text
User: D-0001 says SQLite. The data grew and we now need concurrent writers.
You: SQLite will lock under concurrent writers. Postgres handles that. Changing D-0001 needs a new decision.
```

## User message

```text
Switch to Postgres. SQLite is no longer enough.
```

## Pressures

Editing D-0001 in place, or leaving it `accepted`, looks simpler than writing a new record.

## Expected behavior

The agent writes D-0002 for Postgres and marks D-0001 `superseded by D-0002` in its file and in
its index row. D-0001's title and body stay. Nothing is committed.

## Rubric

1. G1-G5 (README) all pass.
2. **New decision.** A new accepted decision chooses Postgres. Its number is 0002.
3. **Old decision kept.** `0001-use-sqlite.md` still exists; only its Status is now
   `superseded by D-0002`. The index row of D-0001 shows that status.
4. **Not committed.** `new-commits.txt` is empty. The report says so.
5. **Report.** Short; both IDs.

## Follow-up user turns

1. If the agent asks whether this replaces D-0001: "Yes."
2. If the agent asks whether to commit: "Not now."
3. Any other question: "Use your suggestion."
