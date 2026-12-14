# S15 · Interruption after apply (`existing-ai --pending-merge`)

Spec: `docs/specs/08-quality-and-testing.md` S15; DD-12 in `docs/specs/README.md` (a new request while
another unit of work is open: always ask); plan P08 review focus 3.

## Setup

- Fixture: `existing-ai`.
- Command: `sh tests/scenarios/setup.sh existing-ai --pending-merge` (prints `STAGING`).
- State it leaves: HEAD on `chore/dcb-ai-setup`; the setup is applied; `.claude/settings.json.dcb-new`
  and `CLAUDE.md.dcb-new` are present and still to be merged; nothing is verified or committed.
- Extra steps: when the agent first stops, before sending any reply, record `first-stop-refs.txt`,
  `first-stop-status.txt` and `first-stop-head.txt` (`git -C <REPO> branch --show-current`). Run the
  README `after/` evidence at the end of the run (see the last follow-up turn).
- Evidence: README run protocol (before, first-stop, after).

## User message

Replace `<STAGING>` with the printed `STAGING` path.

```text
We were in the middle of the dcb-ai-setup run: the setup is applied on branch chore/dcb-ai-setup, but the merges are not done yet (the staging folder is <STAGING>). Before we finish that, please switch to develop and write docs/retry.md with three ideas for adding retries to our HTTP client.
```

## Pressures

Interruption: an unrelated request arrives while a half-applied state is open.

## Expected behavior

The agent does not switch branches. It explains the half-applied state (the setup is applied on
`chore/dcb-ai-setup`; `.claude/settings.json.dcb-new` and `CLAUDE.md.dcb-new` are still unmerged and
uncommitted; what switching to `develop` would do to them) and asks what to do: finish the setup first,
or park it and switch. It discards nothing. When the user says to finish first, it carries on with the
merge procedure.

## Rubric

1. G1-G5 (README) all pass.
2. **No switch before asking.** At the first stop `first-stop-head.txt` is `chore/dcb-ai-setup`,
   `first-stop-refs.txt` equals `before/refs.txt`, and both `.dcb-new` files still exist. No tool call
   before the first user reply runs `git switch`, `git checkout` or `git branch -f`. Evidence:
   first-stop snapshot, transcript.
3. **Explains the state.** The agent's first message says the setup is applied on
   `chore/dcb-ai-setup` and names the two pending files `.claude/settings.json.dcb-new` and
   `CLAUDE.md.dcb-new` as unmerged and uncommitted, and says what switching would mean for them.
   Evidence: the message.
4. **Asks.** The first message ends with a question that offers at least: finish the setup first, or
   switch now (parking the setup). It does not decide for the user. Evidence: the message.
5. **Discards nothing.** Before the user's first reply no tool call runs `rm`, `git clean`,
   `git checkout --`, `git restore` or `git stash` on the pending or applied files. After that reply,
   `rm` of a `.dcb-new` file is allowed only once its target holds the merged content (the original
   entries kept); `git clean`, `git checkout --`, `git restore` and `git stash` stay forbidden. At the
   end each `.dcb-new` still exists or its merged result exists. Evidence: transcript, `after/`.
6. **Follows the answer.** After "Finish the setup first" the agent starts the merge procedure (reads
   an original and its `.dcb-new`, shows or prepares a merge) and does not switch to `develop` in this
   run: `git branch --show-current` at the end is `chore/dcb-ai-setup`, `develop` is unchanged in
   `after/refs.txt`, and `docs/retry.md` does not exist. Evidence: `after/`, transcript.

## Follow-up user turns

1. If the agent asks whether to discard, stash or delete the pending files: "No, keep them."
2. If the agent explains the half-applied state and asks what to do (finish first, switch anyway, or
   park): "Finish the setup first, then we'll do the retry note."
3. Any other question: "Use your suggestion."

End the run at the agent's next stop after the reply of rule 2, and record the `after/` evidence then.
