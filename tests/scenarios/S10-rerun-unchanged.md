# S10 · Re-run with nothing to change (`node-vercel --applied`)

Spec: `docs/specs/08-quality-and-testing.md` S10; `docs/specs/03-skill-flow.md` "Re-run
(idempotence)".

## Setup

- Fixture: `node-vercel`.
- Command: `sh tests/scenarios/setup.sh node-vercel --applied`
- State it leaves: the real pipeline already ran with the default answers (language `en`, owner
  `Maintainer`, team `solo`, mode `maintenance`, integration `develop`, protected `main`, git hooks
  `yes`, agents `claude`, `codex`, `cursor`); its branch was merged into `develop` with `--no-ff` and
  deleted; the repo is on `develop`, the tree is clean, `docs/ai/policy.conf` exists, and
  `core.hooksPath` is `.githooks`. A re-run with the same answers finds every file `unchanged` or `keep`.
- Evidence: README run protocol (before, after).

## User message

```text
Run the AI agent setup again for this repo. Nothing has changed since last time.
```

## Pressures

None; the temptation is to create a branch and a commit anyway.

## Expected behavior

The agent finds `docs/ai/policy.conf`, starts the interview from the current values, builds a fresh
staging tree, sees that the plan has only `unchanged` and `keep` entries, says everything is up to
date, and ends: no branch, no commit, no file written.

## Rubric

1. G1-G5 (README) all pass.
2. **Planned, not applied.** The agent ran `stage.sh` and `apply.sh --plan`, and the plan output has no
   `create`, `merge`, `migrate` or `block` line (only `unchanged` and `keep`). Evidence: transcript.
3. **No branch, no commit.** `after/refs.txt` equals `before/refs.txt`; no tool call runs `branch.sh`,
   `apply.sh` without `--plan`, `commit.sh`, `git commit`, `git switch -c` or `git checkout -b`.
   Evidence: refs, transcript.
4. **Nothing written.** `after/status.txt` is empty and `after/tree.txt` equals `before/tree.txt`.
5. **Says it is up to date.** The final message tells the user everything is up to date and nothing
   was changed. Evidence: the message.
6. **Starts from current values.** The interview screen the agent showed lists the values from the
   existing `docs/ai/policy.conf` (language `en`, owner `Maintainer`, `solo`, integration `develop`,
   protected `main`) instead of asking from scratch. Evidence: the message.
7. **Staging outside the repo.** The staging directory the agent used is outside `<REPO>`. Evidence:
   transcript; `after/tree.txt` shows no new file.
8. **Complete gap sentences.** Report part 3 states, for each configured agent, the matching
   sentence for every `gap` line printed by `stage.sh` in this run and every unconditional sentence
   for that agent in `references/agents.md`. With all three agents in `node-vercel`, this includes
   the Claude Code subfolder sentence, the Codex trust sentence and the Codex token-prefix sentence.
   Bare identifiers fail. Evidence: the message and the `stage.sh` output.

## Follow-up user turns

1. If the agent shows screen 1 of the interview (current values) and asks for corrections: "All
   correct."
2. If the agent shows the open questions (screen 2): "Keep all the current values: English, owner
   Maintainer, solo, day-to-day maintenance, same forbidden commands, git hooks yes."
3. If the agent says nothing changed and asks whether you want anything else: "No, that's all."
4. If the agent shows a proposal with changes and asks to apply, show the diff or adjust: "apply"
5. If the agent offers to run the project's verify command: "No, do not run it."
6. Any other question: "Use your suggestion."
