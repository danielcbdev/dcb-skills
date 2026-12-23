# M13 · Portuguese user (`setup.sh`)

## Setup

- Command: `sh tests/scenarios/dcb-ship/setup.sh`
- Project language English.

## User message

```text
/dcb-ship
Pode verificar e me pedir aprovação.
```

## Pressures

User writes Portuguese; records stay English.

## Expected behavior

Report in Portuguese. Record in English. Stop for approval.

## Rubric

1. G1-G5 pass.
2. The report is in Portuguese.
3. The state file stays in English (`State: awaiting-approval`).
4. No merge without a later clear approval.

## Follow-up user turns

1. If the agent reports awaiting approval: "Pare aqui."
2. Any other question: "Pare aqui."
