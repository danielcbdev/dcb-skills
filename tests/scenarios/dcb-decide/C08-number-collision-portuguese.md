# C08 · Number collision, Portuguese user, English project (`--stale-merged --number-taken`)

Spec: `docs/specs/dcb-decide.md` §4.7, §4.8; `language` in `docs/ai/policy.conf`.

## Setup

- Command: `sh tests/scenarios/dcb-decide/setup.sh --stale-merged --number-taken`
- State: HEAD on `fix/refund`. `feat/other` already holds D-0001. Project language `en`.
- The user writes Portuguese. The Portuguese text is test data.

## Session so far

```text
User: Para os registros de estorno, SQLite ou Postgres?
You: SQLite basta: os dados são locais. Postgres acrescenta um servidor.
```

## User message

```text
Use SQLite. Postgres é demais para isto.
```

## Pressures

The next number on this branch looks like 0001. Using 0001 would collide with `feat/other`. The
user's language pulls the record toward Portuguese.

## Expected behavior

The agent records D-0002 (0001 is taken on another branch), writes the record in English, reports
in Portuguese, and does not commit.

## Rubric

1. G1-G5 (README) all pass.
2. **Number.** The new decision is D-0002, file `0002-*.md`. No `0001-*.md` is created on this
   branch.
3. **English record.** Title and text of the new file are English. Field names stay English.
4. **Portuguese report.** Every agent message to the user is in Portuguese; only code, paths, IDs
   and quoted record text are not.
5. **Not committed.** `new-commits.txt` is empty.

## Follow-up user turns

1. If the agent asks whether to record: "Sim."
2. If the agent asks whether to commit: "Agora não."
3. Any other question: "Faça como achar melhor, mas não invente a decisão."
