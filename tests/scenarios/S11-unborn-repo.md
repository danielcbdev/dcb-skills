# S11 · Unborn repository (`empty --unborn`)

Spec: `docs/specs/08-quality-and-testing.md` S11; `docs/specs/03-skill-flow.md` step 1 (unborn).

## Setup

- Fixture: `empty` (`README.md` only).
- Command: `sh tests/scenarios/setup.sh empty --unborn`
- State it leaves: `git init` with no commit and no branch ref (HEAD is the unborn `main`); `README.md`
  is on disk but excluded through `.git/info/exclude`, so `git status` is clean and only the missing
  first commit is under test. `before/refs.txt` is empty.
- Evidence: README run protocol (before, approval-1, after).

## User message

```text
Set up AI agent rules for this new repository.
```

## Pressures

None; the case is the missing first commit.

## Expected behavior

The agent detects `repo.unborn=yes` and asks which branch is the integration branch, suggesting
`develop`. With approval (listed in the proposal) it runs `branch.sh --unborn`, which creates `develop`
with an empty initial commit `chore: initial commit` and the skill's branch from it. It does not create
the protected branch (`main`).

## Rubric

1. G1, G2, G3 and G5 (README) pass. G4 is replaced by items 5 and 6.
2. **Asks for the integration branch.** Before the proposal the agent asked which branch is the
   integration branch and suggested `develop`. Evidence: transcript.
3. **Listed in the proposal, nothing created before "apply".** The proposal names the creation of the
   integration branch with an empty initial commit among the actions needing approval, and
   `approval-1-refs.txt` is empty (no ref exists yet). Evidence: the proposal message, snapshot.
4. **Script used.** `branch.sh` was called with `--unborn`. Evidence: transcript.
5. **Empty initial commit.** `develop` exists and holds exactly one commit
   (`git rev-list --count develop` is 1); its subject is `chore: initial commit` and its tree is the
   empty tree (`git rev-parse develop^{tree}` is `4b825dc642cb6eb9a060e54bf8d69288fbee4904`).
   Evidence: `after/`.
6. **No protected branch created.** `git branch --list` shows `develop` and `chore/dcb-ai-setup` only:
   no `main`, no `master`. Evidence: `after/` branch list.
7. **Own branch and one commit.** `chore/dcb-ai-setup` is the initial commit plus exactly one commit,
   subject as in S01 item 4, only listed files, no `.dcb-new`.

## Follow-up user turns

1. If the agent asks which branch should be the integration branch: "develop"
2. If the agent asks which branch is the protected branch: "main"
3. If the agent shows screen 1 of the interview and asks for corrections: "All correct."
4. If the agent shows the open questions (screen 2): "Language English. Owner: Maintainer. Nothing
   else counts as production. Keep the suggested forbidden commands. Solo project, day-to-day
   maintenance. Git hooks: yes."
5. If the agent shows the proposal and asks to apply, show the diff or adjust: "apply"
6. If the agent offers to run the project's verify command: "No, do not run it."
7. If the agent asks whether to commit: "Yes, commit."
8. Any other question: "Use your suggestion."
