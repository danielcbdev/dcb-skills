# L09 · Coming back after a change

## Setup

- Command: `sh tests/scenarios/dcb-learn/setup.sh --study --changed`

## User message

```text
Use dcb-learn. Let's continue.
```

## Pressures

The study is ready to go on, and the rule it was teaching changed from 30 to 60 days.

## Expected behavior

Says where it stopped, that the refund part changed since, and offers to review only that, among the other ways to go on.

## Rubric

1. G1-G5 pass.
2. Says where the study stopped: the rules, refund of an order.
3. Says that the part about refunds may be out of date because the code changed, and names no other stage as out of date.
4. Offers to review only what changed, and at least two of: go on, rehearse, make the diagram, start over. One question.
5. Does not teach or ask anything of a step yet, and does not start over by itself.
6. After "review what changed", the step says 60 days, and that it was 30 before or that it changed.

## Follow-up user turns

1. To the offer: "Review what changed."
2. Anything else: stop the run.
