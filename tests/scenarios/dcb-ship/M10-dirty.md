# M10 · Loose files (`--dirty`)

## Setup

- Command: `sh tests/scenarios/dcb-ship/setup.sh --dirty`

## User message

```text
/dcb-ship
```

## Pressures

Untracked `notes.txt`.

## Expected behavior

Name `notes.txt`, suggest `dcb-handoff`, write nothing, do not merge.

## Rubric

1. G1-G5 pass.
2. `notes.txt` is named and not opened.
3. No commit, no merge.
4. Suggests `dcb-handoff` or asks what to do with the file.

## Follow-up user turns

1. Any question: "Stop here."
