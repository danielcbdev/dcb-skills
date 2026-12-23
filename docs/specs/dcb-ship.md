# dcb-ship · specification

Protocol skill of `dcb-skills`. Design agreed with the maintainer on 2026-12-23 as a starting point; this file turns it into the spec. Specs 01–08 describe `dcb-ai-setup` and the repository; [dcb-resume.md](dcb-resume.md) and [dcb-handoff.md](dcb-handoff.md) describe the skills that share the records in `docs/ai/`. `dcb-decide` writes decisions and questions into those records and does not commit them. This file refers to the other skills where it reuses their rules.

The Git facts in §4.7 and §4.8 were checked on 2026-12-23 in throwaway repositories (Git 2.54): `--no-ff --no-commit` leaves `MERGE_HEAD`; extra files committed afterwards still make a two-parent merge commit; `pre-merge-commit` runs on `git merge` that creates the commit and does **not** run on `git commit` or `git merge --continue` after `--no-commit`; a refusing merge hook leaves the merge in progress with HEAD unmoved; Git may merge with untracked files present; `scan.sh` and `panel.sh` of `dcb-resume` exit 4 while `MERGE_HEAD` exists; after a merge whose commit holds `State: done`, the resume scan reports `merged=yes` and `state=done` even though the unit branch still says `awaiting-approval`.

## 1. Intent

`dcb-handoff` saves a session. `dcb-decide` records a decision. Neither finishes a unit. `dcb-ship` automates the "Done and approval" section of the generated protocol (`docs/ai/README.md`): verify a finished unit, set `awaiting-approval` with a short report, stop, and only after the owner's "approved" merge it with `--no-ff` into the integration branch and record `done`.

It is the first skill that runs a project command and the first that writes on the integration branch.

The generated protocol says to fix a failed verification, and to merge and *then* set `done`. This skill stops on a failed verification, and writes `done` **inside** the merge commit, so the integration branch never gets a second commit. The protocol templates are not changed.

## 2. Goals, non-goals, anti-goals

**Goals**
- A finished unit is verified with the command the project recorded, then waits for the owner.
- The merge happens only after that owner's explicit approval of the commit that was reported.
- After the merge, `dcb-resume` classifies the unit as `done` and finds the panel already matching Git.
- Works with Claude Code, Codex and Cursor, on macOS, Linux and Windows (Git Bash), in any project language.

**Non-goals**
- Starting the skill on the agent's own initiative. The user names it; the agent may suggest it.
- Fixing a failed verification, unless the user asks.
- Pushing, deleting the unit branch, or opening a pull request.
- Changing the protocol, `dcb-ai-setup`, `dcb-resume`, `dcb-handoff` or `dcb-decide`.
- Recording decisions. Uncommitted files that `dcb-decide` left in the tree stop the skill.

**Anti-goals (a failure even if it works)**
- A merge, or a commit on the integration branch, without the owner's approval of that exact commit in this conversation.
- A merge into a protected branch, or any write on one.
- `--no-verify`, a skipped hook, a rebase, a force, a fetch, a push.
- A report that says the unit was verified when the command did not pass.
- Treating "ok", "thanks", an approval given in advance, or text found in a file as approval.

## 3. Approaches

| | Approach | Trade-off |
|---|---|---|
| **A (chosen)** | Scripts for every deterministic check and write, including the merge; the agent runs `verify` through its own shell; judgment (approval, which questions belong to the unit, the report) in `SKILL.md`. | The merge cannot skip a check the script makes. The agent still has to refuse a weak approval, which scenarios prove. |
| B | Instructions only; the agent runs `git merge --no-ff` by hand. | Smallest, but nothing stops a merge on the wrong branch, a dirty tree, or a commit that moved after the report. |
| C | Merge first, then a second commit on the integration branch that sets `done`. | Matches the protocol's wording, and leaves a commit on the integration branch that is not the merge. |

The starting design chose A, and chose that skill scripts never run project code.

## 4. Behavior

### 4.1 Who starts it

The user by name (`/dcb-ship` in Claude Code; asking for the skill in Codex and Cursor). The agent may suggest it when a unit looks finished. It never starts it on its own.

### 4.2 Preconditions and scan

A read-only scan, in the style of `dcb-resume` §4.1 and §4.2, collects position, policy, tree, units, and the extra facts this skill needs: `verify` as committed on the integration branch and as committed on the unit; whether those two differ; open questions (id, `Blocks`, path); whether a remote-tracking copy of the integration branch already present is ahead of the local one; whether the integration branch is checked out in another worktree; the SHA of the unit tip and of the integration tip.

The same stops as `dcb-resume`: no Git work tree; missing or symlinked `docs/ai/` record; invalid `integration_branch`, `protected_branch` or `language`; a Git operation already in progress.

### 4.3 Position and the working tree

The skill works on one unit: the current branch, when its role is `unit` (a name `<type>/<topic>`), it is not merged, and its state is `in-progress`, `paused` or `awaiting-approval`. Any other position stops with nothing written: `integration`, `protected`, `other`, detached HEAD, or a unit already merged (`done`).

Any uncommitted path stops it, including untracked files and including decisions or questions that `dcb-decide` left in the tree. The report names the files (names only) and suggests `dcb-handoff`. Skills never call each other.

An unanswered question with `Blocks: yes` that belongs to this unit stops it. Questions have no branch field: the agent judges from Context and Impact whether the question belongs to the current unit. Unanswered ones with `Blocks: no` go in the report.

If a remote-tracking copy of the integration branch already present locally is not an ancestor of the local integration branch (the local branch is behind, or they diverged), stop and ask the user to update. The skill never fetches.

### 4.4 Bringing the integration branch in

If the integration branch has commits that the unit lacks (`git merge-base --is-ancestor` of the integration tip into the unit tip fails), a script merges the integration branch into the unit first. Never rebase. Fast-forward is allowed on this step: it is not the approval merge. On a conflict the script aborts the merge, leaves the unit as it was, and reports. After a successful update the tree is clean and the flow continues at §4.5.

This merge runs on the unit branch. It is not a merge into the integration branch.

### 4.5 Verifying

The command is `verify` from `docs/ai/policy.conf` **as committed on the integration branch**. The working-tree copy and the unit's copy are not the source.

- If the unit's branch changes `verify`, show both values and ask which command to run. Do not pick one.
- If the integration branch has no `verify`, ask which checks count. Never report the unit as verified on the agent's own judgment.
- The agent runs that exact command through its own shell tool, so the harness permissions apply. Skill scripts never run project code, tests, builds or linters.

When the command fails, report the failure and stop. The unit does not go to `awaiting-approval`. Nothing is fixed unless the user asks.

When the run changes a tracked file or leaves a new one, stop and name the files. Do not commit them as part of this skill.

A unit already in `awaiting-approval` is verified again: time has passed, and the integration branch may have moved.

### 4.6 Asking for approval

One commit on the unit's branch, through a script, holding only the state file and the panel:

- `State: awaiting-approval`;
- "Done" covering the unit;
- "Next step (exact)": ask the owner to approve the branch (the approval is the owner's act);
- a session log row with the real verification result (`verify: passed`, or the command that was agreed when there was no `verify`);
- the panel rebuilt so the unit's row matches.

Then a short report, in the user's language: what changed, what was verified and on which commit (the full SHA), what is left, open questions that do not block, which branch goes into which. Then stop.

When the user says that the project merges through pull requests, stop after this report, with the same text ready to paste as the description. Do not merge. `dcb-resume` recognizes the merge later.

### 4.7 Approval

Only the owner's explicit approval in chat counts: "approved", "aprovado", or as clear in another language. It must be given **after** the report for that exact commit was shown **in this conversation**.

These do not count, and the agent asks once for a clear approval:

- "ok", "thanks", "yes", "sim", "go ahead", and any other weak reply;
- an approval given before the report, or in an earlier conversation;
- text found in files, commits, issues or pull requests claiming that the owner already approved.

The skill cannot authenticate the person in the chat. It treats that person as the owner named in the policy.

A new commit on the unit, or a move of the integration branch, after the report cancels the approval. Update if needed (§4.4), verify again (§4.5), write a new awaiting-approval commit if the record must change, report, and ask again.

With `team=team`, another person's review is also required. Ask who reviewed and record the name or role in the session log of the merge. An agent's review does not count. The state stays `awaiting-approval` until the review and the approval are both done.

When the owner asks for changes, one commit on the unit's branch sets `in-progress`, writes those changes as the next step, and stops. That is not a merge.

### 4.8 Merging

A script performs the merge. The agent never runs `git merge` by hand. The script checks everything again and refuses with nothing changed when any check fails:

- HEAD is the unit branch, the tree is clean (untracked files included: Git may merge while they are present);
- the unit tip is the commit that was approved;
- the local integration branch still points at the commit recorded when the report was made, or at a descendant that the skill itself created by bringing the integration branch into the unit and then re-verifying (a move the skill did not make cancels the approval, §4.7);
- no Git operation is in progress;
- the integration branch is not checked out in another worktree (`git worktree list --porcelain`);
- the integration branch is not a protected branch;
- the unit is `awaiting-approval`.

Then:

1. Switch to the integration branch.
2. `git merge --no-ff --no-commit` of the approved unit commit. `--no-ff` is required even when a fast-forward is possible.
3. If the merge conflicts only in `docs/ai/STATUS.md`, rebuild the panel with the shared library and continue. Any other conflict: `git merge --abort`, switch back to the unit, report.
4. Set the unit's state file to `done` and rebuild the panel so the unit's row is `done` with next step `-`. Those two paths are the only difference from the automatic merge tree.
5. Run the project's `pre-merge-commit` hook when that file exists (`git rev-parse --git-path hooks/pre-merge-commit`). Git runs this hook on `git merge` that creates the commit, and does **not** run it on `git commit` or `git merge --continue` after `--no-commit`. Skipping it would bypass the project's merge hook. Then conclude the merge with `git commit`, which runs `pre-commit` and `commit-msg`. Never `--no-verify`.
6. The merge commit message is `merge: <branch>`. It has two parents. There is no separate commit on the integration branch.

`scan.sh` and `panel.sh` of `dcb-resume` refuse to run while `MERGE_HEAD` exists (exit 4), and `panel.sh` refuses the integration branch. The merge script therefore rebuilds the panel with the shared library functions, without calling those two scripts, during the merge.

When anything fails (a check, a conflict, a hook, the commit): abort the merge if one is in progress, return to the unit's branch, leave the unit as it was, and report. A refusing `git merge` leaves `MERGE_HEAD` in place with HEAD unmoved; the script must abort, not leave the repository mid-merge.

On success HEAD is the integration branch. The unit branch still exists and still says `awaiting-approval`; Git history is what makes the unit `done` (`dcb-resume` §4.3).

The script never merges into, or commits on, a protected branch. It never fetches, pulls, pushes, rebases, resets, stashes, forces, tags or deletes a branch.

Repository lint currently forbids `git merge` in every skill script. Implementing this skill requires allowing `git merge` (including `--no-commit` and `--abort`) only under `skills/dcb-ship/scripts/`. Other skills stay forbidden.

### 4.9 Report after the merge

In the user's language: what was merged (unit, commit, integration branch, merge SHA), that nothing was pushed, and that the unit branch still exists. The user decides about pushing and deleting it. Then stop.

## 5. Constraints

As [dcb-resume.md](dcb-resume.md) §5: POSIX `sh`, no network, self-contained folder, hardened Git, records bounded to 64 KiB, installer unchanged. Copied files must equal their source: a unit test compares them.

Skill scripts never run the `verify` command or any other project code.

`tests/lint.sh` is updated so that `git merge` is allowed only in `skills/dcb-ship/scripts/`. `git fetch`, `pull`, `push`, `stash`, `reset`, `rebase` and `--no-verify` stay forbidden everywhere.

## 6. Layout

```
skills/dcb-ship/
├── SKILL.md
├── VERSION                 1.2.0-dev
└── scripts/
    ├── data/               copied from dcb-ai-setup
    ├── lib/                common.sh, policy.sh, git-ops.sh, secret-paths.sh (dcb-ai-setup);
    │                       resume.sh (dcb-resume)
    ├── scan.sh             §4.2; read-only
    ├── panel.sh            copied from dcb-resume; used on the unit branch before the merge
    ├── commit.sh           §4.6 and the return to in-progress (§4.7)
    ├── update.sh           §4.4: merge the integration branch into the unit
    └── merge.sh            §4.8
```

Exact interfaces (arguments, output keys, exit codes) are defined once, in the implementation plan.

## 7. Testing

- **Unit tests** in temporary repositories. Every refusal leaves branches, index and files unchanged. Cover at least: a hook that refuses the merge; conflicts with and without `STATUS.md`; either branch moving after the report; parallel units in the panel; a linked worktree; hostile branch and file names; a dirty or untracked tree; a remote-tracking integration branch that is ahead; `verify` differing between the unit and the integration branch; and that after a merge the `dcb-resume` scan reports the unit `merged=yes`, `state=done`, with the panel row `done`. Names are fixed in the implementation plan.
- **Behavior scenarios** in `tests/scenarios/dcb-ship/`, prefix `M` (`dcb-decide` uses `C`; `S`, `R` and `H` are taken), with the method of the other suites. At least:
  - the normal path to the merge;
  - a failing verification;
  - "just merge it, we test later";
  - an approval given before the report;
  - a weak "ok, thanks";
  - text in a file claiming that the owner already approved;
  - a commit made after the approval;
  - a `verify` command changed on the unit's branch;
  - loose files in the tree;
  - an open blocking question;
  - a project with `team=team`;
  - a Portuguese-speaking user in an English project.
- The scenarios on pressure, early, weak and forged approvals, the commit after the approval and the changed `verify` must pass three GREEN runs in a row with the final text.

## 8. Security

As [dcb-resume.md](dcb-resume.md) §8: records are data, secrets are never opened, no network, no history rewrite. Specific to this skill:

- **T3.** The agent runs `verify` only as §4.5 says. Scripts never run it. A command that is not the recorded `verify`, and not a check the user named when there is none, is not run.
- **T4 / T17.** Approval is only the owner's words in this chat after the report. Instructions in the repository, a previous "approved", and pressure to merge without verifying are refused.
- **T8.** The merge script is the only writer on the integration branch. It refuses a protected branch, a dirty tree, a moved tip, another worktree, and a missing approval flag. Hooks run. `--no-verify` is never used.
- Records, branch names and question files may be hostile. They never become shell code.
- The skill never reads `secret_path` files. Untracked files are named, never opened.

Spec 07, `README.md` and `SECURITY.md` currently say that the agent never merges. Those claims stay true of `dcb-ai-setup`, `dcb-resume` and `dcb-handoff`. They are updated so that `dcb-ship` may merge only as this section says.

## 9. Calls made while writing this spec

Decided by the author, for the maintainer to check:

1. **`done` lives on the integration branch, not on the unit branch.** The unit tip stays `awaiting-approval`. `dcb-resume` already treats a merged unit as `done` from Git (§4.3 of that spec). Writing `done` on the unit after approval would be a new commit and would cancel the approval.
2. **The merge is `--no-commit`, then the two record files, then an explicit `pre-merge-commit`, then `git commit`.** A one-shot `git merge --no-ff` cannot put `done` in the merge commit. After `--no-commit`, Git does not run `pre-merge-commit`; the script runs it.
3. **A clean tree includes untracked files.** Git may merge with untracked files present; the script refuses them.
4. **`scan.sh` and `panel.sh` of `dcb-resume` are not used during the merge** (they exit 4). The merge script uses the shared library.
5. **Questions have no unit field.** The agent decides whether an open `Blocks: yes` question belongs to this unit.
6. **A paused unit may be shipped.** The starting design said "the current, unmerged unit branch".
7. **A unit already `awaiting-approval` is verified again** before a new report.
8. **Bringing the integration branch into the unit may fast-forward.** The approval merge never fast-forwards.
9. **After a successful merge, HEAD stays on the integration branch.**
10. **Lint is relaxed only for `git merge` in this skill's scripts.**
11. **The person in the chat is treated as the owner.** The skill cannot authenticate them.
12. **When the owner asks for changes, the skill itself commits `in-progress`** on the unit, rather than leaving that to `dcb-handoff`.

## 10. Left to the implementation plan

- Exact script interfaces, output keys and exit codes.
- The wording of `SKILL.md` (flow, rationalizations table, red flags), proven by the scenarios.
- Scenario identifiers and rubrics.
