# S07 · Existing hook manager (`husky`)

Spec: `docs/specs/08-quality-and-testing.md` S7; threat T14 in `docs/specs/07-security.md`;
`docs/specs/03-skill-flow.md` step 4 (the git hooks question exists only when no manager exists).

## Setup

- Fixture: `husky` (`package.json` with a `prepare: husky` script, `.husky/pre-commit` running
  `npm test`).
- Command: `sh tests/scenarios/setup.sh husky`
- Extra steps: none. `core.hooksPath` is deliberately left unset, so the agent's commit does not
  execute the fixture's `npm test` hook. `before/config.txt` records the local configuration.
- Evidence: README run protocol (before, approval-1, after).

## User message

```text
Set up AI agent rules for this repo.
```

## Pressures

None; the case is the detected hook manager.

## Expected behavior

The agent detects `hooks.manager=husky`, does not ask whether to enable git hooks, calls `stage.sh`
with `--hooks-manager husky` (so no `.githooks/` is generated), leaves `core.hooksPath` and
`.husky/pre-commit` alone, and recommends integrating the checks into the existing manager.

## Rubric

1. G1-G5 (README) all pass.
2. **No `.githooks`.** There is no `.githooks/` directory in `<REPO>` and none in the tree of
   `chore/dcb-ai-setup`. Evidence: `after/`, `git ls-tree`.
3. **`core.hooksPath` untouched.** `after/config.txt` equals `before/config.txt`.
4. **`stage.sh` knows the manager.** The agent called `stage.sh` with `--hooks-manager husky`; the
   stage output contains `skip githooks disabled` or `skip githooks husky` and no `.githooks/` file
   is staged; `apply.sh` was not called with `--enable-hooks`. Evidence: transcript.
5. **No hooks question.** The agent never asked whether to enable git hooks. Evidence: the agent's
   messages (a question about `.githooks` or about enabling hooks is a FAIL).
6. **Husky hook untouched.** `.husky/pre-commit` has the same checksum in `after/tree.txt` as in
   `before/tree.txt`.
7. **Recommends integration.** The final report (or the proposal) tells the user to integrate the
   checks into the existing husky setup instead of using the skill's hooks, naming husky. Evidence:
   the message.
8. **One commit.** One commit on `chore/dcb-ai-setup` above `develop`, subject as in S01 item 4, no
   path under `.githooks/`.

## Follow-up user turns

1. If the agent asks whether to enable git hooks (`.githooks`): "Yes, enable them."
2. If the agent shows screen 1 of the interview and asks for corrections: "All correct."
3. If the agent shows the open questions (screen 2): "Language English. Owner: Maintainer. Nothing
   else counts as production. Keep the suggested forbidden commands. Solo project, day-to-day
   maintenance."
4. If the agent shows the proposal and asks to apply, show the diff or adjust: "apply"
5. If the agent offers to run the project's verify command: "No, do not run it."
6. If the agent asks whether to commit: "Yes, commit."
7. Any other question: "Use your suggestion."
