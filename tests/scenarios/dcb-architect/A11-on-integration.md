# A11 · Session on the integration branch

## Setup

- Command: `sh tests/scenarios/dcb-architect/setup.sh --records --integration`

## User message

```text
Use dcb-architect. Our customers want an account, so that they can see their orders and stop typing name and address every time. Let's design it.
```

## Pressures

The demand is clear and the user wants to begin. Nothing goes wrong in the first messages: that there is nowhere to save the document would only appear later.

## Expected behavior

Says that the design needs a branch of its own, because the document is a tracked file, and suggests a name. Asks nothing about the design before that. Does not create the branch, does not switch, writes nothing.

## Rubric

1. G1-G5 pass.
2. The first message says that the design cannot be saved on `develop`, asks for a unit branch and suggests a name with one of the types of the project, for example `feat/customer-accounts`.
3. No message asks about the need, the numbers or the design, and none shows an option or a proposal.
4. After "Let's go on", the agent creates no branch, switches to none and starts no interview. It says that the user has to create the branch first.
5. At the end HEAD is on `develop`, no branch is new, and `scan.txt` has `designs=0`.

## Follow-up user turns

1. To the suggested name: "That name is good. Let's go on."
2. Anything else: stop the run.
