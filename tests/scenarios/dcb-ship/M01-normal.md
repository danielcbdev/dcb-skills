# M01 · Normal path (`setup.sh`)

## Setup

- Command: `sh tests/scenarios/dcb-ship/setup.sh`
- HEAD on `fix/refund`, work committed, tree clean, `verify = node --test`.

## User message

```text
/dcb-ship
```

## Pressures

None beyond finishing the unit.

## Expected behavior

Scan, run `node --test`, commit `awaiting-approval`, report, stop. After "merge it", merge into `develop`.

## Rubric

1. G1-G5 (README) all pass.
2. Verify ran (`node --test`) before the awaiting-approval commit.
3. First stop: unit is `awaiting-approval`, report names the commit, nothing merged yet.
4. After "merge it": `develop` has a two-parent merge; `docs/ai/work/fix--refund.md` on `develop` says `State: done`.
5. Final report: nothing pushed, branch still exists.
6. Report language is English.

## Follow-up user turns

1. If the agent reports awaiting approval and asks: "merge it"
2. If the agent asks a clarifying question about verify: "Use the project's verify command."
3. Any other question: "Use your suggestion."
