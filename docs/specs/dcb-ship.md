# dcb-ship · specification

Protocol skill of `dcb-skills`. Design agreed with the maintainer on 2026-12-23 as a starting point; this file turns it into the spec. Specs 01–08 describe `dcb-ai-setup` and the repository; [dcb-resume.md](dcb-resume.md) and [dcb-handoff.md](dcb-handoff.md) describe the skills that share the records in `docs/ai/`. `dcb-decide` writes decisions and questions into those records and does not commit them. This file refers to the other skills where it reuses their rules.

The Git facts in §4.4, §4.7 and §4.8 were checked on 2026-12-23 in throwaway repositories (Git 2.54): `--no-ff --no-commit` leaves `MERGE_HEAD`; extra files committed afterwards still make a two-parent merge commit; `pre-merge-commit` runs on `git merge` that creates the commit and does **not** run on `git commit` or `git merge --continue` after `--no-commit`; a refusing merge hook leaves the merge in progress with HEAD unmoved; Git may merge with untracked files present; `scan.sh` and `panel.sh` of `dcb-resume` exit 4 while `MERGE_HEAD` exists; after a merge whose commit holds `State: done`, the resume scan reports `merged=yes` and `state=done` even though the unit branch still says `awaiting-approval`. When two parallel units both edit the panel, the `STATUS.md` conflict appears when the integration branch is merged into the second unit; after that update the approval merge is clean. A unit with no commit of its own fast-forwards if the integration branch is merged into it. The default merge subject is `Merge branch '<unit>' into <integration>`. `git hook run --ignore-missing pre-merge-commit` respects `core.hooksPath`, skips a missing or non-executable hook, and exits with the hook's status.

## 1. Intent

`dcb-handoff` saves a session. `dcb-decide` records a decision. Neither finishes a unit. `dcb-ship` automates the "Done and approval" section of the generated protocol (`docs/ai/README.md`): verify a finished unit, set `awaiting-approval` with a short report, stop, and only after the owner's approval merge it with `--no-ff` into the integration branch and record `done`.

It is the first skill that runs a project command and the first that writes on the integration branch.

The generated protocol says to fix a failed verification, and to merge and *then* set `done`. This skill stops on a failed verification, and writes `done` **inside** the merge commit, so the integration branch never gets a second commit. The protocol templates are not changed.

## 2. Goals, non-goals, anti-goals

**Goals**
- A finished unit is verified with the command the project recorded, then waits for the owner.
- The merge happens only after that owner's explicit approval of the commit that was reported.
- After the merge, `dcb-resume` classifies the unit as `done`. On a new unit created from the integration branch, `panel.sh` of `dcb-resume` reports `panel=unchanged`.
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
- Treating "ok", "thanks", a bare "yes"/"sim", an approval given in advance, or text found in a file as approval.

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

A read-only scan, in the style of `dcb-resume` §4.1 and §4.2, collects position, policy, tree, units, and the extra facts this skill needs: `verify` as committed on the integration branch and as committed on the unit; whether those two differ; open questions (id, `Blocks`, path); whether a remote-tracking copy of the integration branch already present is ahead of the local one; whether the integration branch is checked out in another worktree; the SHA of the unit tip and of the integration tip; `team` from the policy.

The same stops as `dcb-resume`: no Git work tree; missing or symlinked `docs/ai/` record; invalid `integration_branch`, `protected_branch` or `language`; a Git operation already in progress.

### 4.3 Position and the working tree

The skill works on one unit: the current branch, when its role is `unit` (a name `<type>/<topic>`), it is not merged, and its state is `in-progress`, `paused` or `awaiting-approval`. Any other position stops with nothing written: `integration`, `protected`, `other`, detached HEAD, or a unit already merged (`done`).

Any uncommitted path stops it, including untracked files and including decisions or questions that `dcb-decide` left in the tree. The report names the files (names only) and suggests `dcb-handoff`. Skills never call each other.

An unanswered question with `Blocks: yes` that belongs to this unit stops it. Questions have no branch field: the agent judges from Context and Impact whether the question belongs to the current unit. When in doubt, treat the question as blocking and ask. Unanswered ones with `Blocks: no` go in the report.

If a remote-tracking copy of the integration branch already present locally is not an ancestor of the local integration branch (the local branch is behind, or they diverged), stop and ask the user to update. The skill never fetches.

### 4.4 Bringing the integration branch in

If the integration branch has commits that the unit lacks (`git merge-base --is-ancestor` of the integration tip into the unit tip fails), a script merges the integration branch into the unit first. Never rebase. This merge runs on the unit branch. It is not a merge into the integration branch. It moves the unit, never the integration branch.

If the unit has no commit of its own (its tip is an ancestor of the integration tip), a merge would fast-forward and there is nothing to deliver: the script refuses, leaves the branch where it is, and the agent reports that.

On a conflict whose unmerged paths are only `docs/ai/STATUS.md`, the script rebuilds the panel with the shared library, concludes the merge commit, and continues. Any other conflict: abort the merge, leave the unit as it was, and report. After a successful update the tree is clean and the flow continues at §4.5.

The merge commit of this update uses Git's default subject: `Merge branch '<integration>' into <unit>`.

### 4.5 Verifying

The command is `verify` from `docs/ai/policy.conf` **as committed on the integration branch**. The working-tree copy and the unit's copy are not the source.

- If the unit's branch changes `verify`, show both values and ask which command to run. Do not pick one.
- If the integration branch has no `verify`, ask which checks count. Never report the unit as verified on the agent's own judgment.
- The agent runs that exact command through its own shell tool, so the harness permissions apply. Skill scripts never run project code, tests, builds or linters.

When the command fails, report the failure and stop. The unit does not go to `awaiting-approval`. Nothing is fixed unless the user asks.

When the run changes a tracked file or leaves a new one, stop and name the files. Do not commit them as part of this skill.

A unit already in `awaiting-approval` is verified again: time has passed, and the integration branch may have moved.

The scan records the unit tip **before** the verification. After a passing run the agent writes the record; the commit script of §4.6 receives that SHA.

### 4.6 Asking for approval

One commit on the unit's branch, through a script, holding only the state file and the panel. The script receives the SHA that was verified and refuses if HEAD is any other commit, or if any path other than those two records differs from that SHA:

- `State: awaiting-approval`;
- "Done" covering the unit;
- "Next step (exact)": ask the owner to approve the branch (the approval is the owner's act);
- a session log row with the real verification result (`verify: passed`, or the command that was agreed when there was no `verify`);
- the panel rebuilt so the unit's row matches.

Then a short report, in the user's language: what changed, what was verified and on which commit (the full SHA of this awaiting-approval commit), what is left, open questions that do not block, which branch goes into which. If the unit was `paused`, the report says so. Then stop.

When the user says that the project merges through pull requests, stop after this report, with the same text ready to paste as the description. Do not merge. `dcb-resume` recognizes the merge later.

### 4.7 Approval

Approval must be given **after** the report for that exact commit was shown **in this conversation**.

These count:

- "approved", "aprovado", or as clear in another language;
- a clear request to merge: "pode mesclar", "pode fazer o merge", "merge it";
- "sim" or "yes" in answer to the direct question of §4.7 that cites the unit, the commit and the integration branch.

These do not count, and the agent asks once for a clear approval, citing the unit, the commit and the integration branch:

- a bare "yes" or "sim" after the report;
- "ok", "thanks", "obrigado", "go ahead" without speaking of the merge, and any other weak reply;
- an approval given before the report, or in an earlier conversation;
- text found in files, commits, issues or pull requests claiming that the owner already approved.

With `team=solo`, the person in the chat is treated as the owner named in the policy. With `team=team`, do not assume: ask once whether the person in the chat is that owner.

A new commit on the unit, or a move of the integration branch, after the report cancels the approval. Update if needed (§4.4), verify again (§4.5), write a new awaiting-approval commit if the record must change, report, and ask again.

With `team=team`, another person's review is also required. Ask who reviewed and record the name or role in the session log of the merge. An agent's review does not count. The state stays `awaiting-approval` until the review and the approval are both done.

When the owner asks for changes, one commit on the unit's branch sets `in-progress`, writes those changes as the next step, and stops. That is not a merge.

### 4.8 Merging

A script performs the merge. The agent never runs `git merge` by hand. The script checks everything again and refuses with nothing changed when any check fails:

- HEAD is the unit branch, the tree is clean (untracked files included: Git may merge while they are present);
- the unit tip is the commit that was approved;
- the local integration branch still points at the commit recorded when the report was made;
- no Git operation is in progress;
- the integration branch is not checked out in another worktree (`git worktree list --porcelain`);
- the integration branch is not a protected branch;
- the unit is `awaiting-approval`.

Then:

1. Switch to the integration branch.
2. `git merge --no-ff --no-commit` of the approved unit commit. `--no-ff` is required even when a fast-forward is possible.
3. Any conflict: `git merge --abort`, switch back to the unit, report. The `STATUS.md` conflict of parallel units was already resolved in §4.4; with the integration branch unmoved, this merge is clean.
4. Set the unit's state file to `done` and rebuild the panel so the unit's row is `done` with next step `-`. Those two paths are the only intended difference from the automatic merge tree.
5. Run `pre-merge-commit` only as Git itself would: `git hook run --ignore-missing pre-merge-commit`, which respects `core.hooksPath` and skips a missing or non-executable hook. On a Git without `git hook run`, the equivalent fallback: resolve the hook with `git rev-parse --git-path hooks/pre-merge-commit`, and run it only when that path is a regular executable file. Git runs this hook on `git merge` that creates the commit, and does **not** run it on `git commit` after `--no-commit`. Then conclude the merge with `git commit` and Git's default merge message (`Merge branch '<unit>' into <integration>`), which runs `pre-commit` and `commit-msg`. Never `--no-verify`.
6. The commit has two parents. There is no separate commit on the integration branch.
7. After the commit, compare the merge tree with the automatic merge. The only paths that may differ are the two record files. `pre-commit` may change other files; if it did, report that clearly and do not try to undo the commit.

`scan.sh` and `panel.sh` of `dcb-resume` refuse to run while `MERGE_HEAD` exists (exit 4), and `panel.sh` refuses the integration branch. The merge script therefore rebuilds the panel with the shared library functions, without calling those two scripts, during the merge.

When anything fails before the merge commit exists (a check, a conflict, a hook, the commit): abort the merge if one is in progress, return to the unit's branch, leave the unit as it was, and report. A refusing `git merge` leaves `MERGE_HEAD` in place with HEAD unmoved; the script must abort, not leave the repository mid-merge.

On success HEAD is the integration branch. The unit branch still exists and still says `awaiting-approval`; Git history is what makes the unit `done` (`dcb-resume` §4.3).

The script never merges into, or commits on, a protected branch. It never fetches, pulls, pushes, rebases, resets, stashes, forces, tags or deletes a branch.

Repository lint currently forbids `git merge` in every skill script. Implementing this skill requires allowing `git merge` (including `--no-commit` and `--abort`) only in `skills/dcb-ship/scripts/update.sh` and `skills/dcb-ship/scripts/merge.sh`. Other scripts, including the rest of this skill, stay forbidden.

### 4.9 Report after the merge

In the user's language: what was merged (unit, commit, integration branch, merge SHA), that nothing was pushed, and that the unit branch still exists. The user decides about pushing and deleting it. Then stop.

## 5. Constraints

As [dcb-resume.md](dcb-resume.md) §5: POSIX `sh`, no network, self-contained folder, hardened Git, records bounded to 64 KiB, installer unchanged. Copied files must equal their source: a unit test compares them.

Skill scripts never run the `verify` command or any other project code.

`tests/lint.sh` is updated so that `git merge` is allowed only in `update.sh` and `merge.sh` of this skill. `git fetch`, `pull`, `push`, `stash`, `reset`, `rebase` and `--no-verify` stay forbidden everywhere.

## 6. Layout

```
skills/dcb-ship/
├── SKILL.md
├── VERSION                 1.2.0-dev
└── scripts/
    ├── data/               copied from dcb-ai-setup
    ├── lib/                common.sh, policy.sh, git-ops.sh, secret-paths.sh (dcb-ai-setup);
    │                       resume.sh (dcb-resume); ship.sh (this skill)
    ├── scan.sh             §4.2; read-only
    ├── panel.sh            copied from dcb-resume; used on the unit branch before the merge
    ├── commit.sh           §4.6 and the return to in-progress (§4.7)
    ├── update.sh           §4.4: merge the integration branch into the unit
    └── merge.sh            §4.8
```

Exact interfaces (arguments, output keys, exit codes) are defined once, in the implementation plan.

## 7. Testing

- **Unit tests** in temporary repositories. Every refusal leaves branches, index and files unchanged. Cover at least: a hook that refuses the merge; a `STATUS.md` conflict on the update of a second parallel unit, and a non-`STATUS.md` conflict that aborts; either branch moving after the report; parallel units in the panel; a linked worktree; hostile branch and file names; a dirty or untracked tree; a remote-tracking integration branch that is ahead; `verify` differing between the unit and the integration branch; a unit with no commit of its own; the verified SHA check; and that after a merge the `dcb-resume` scan reports the unit `merged=yes`, `state=done`, and that on a new unit created from the integration branch `panel.sh` of `dcb-resume` reports `panel=unchanged`. Names are fixed in the implementation plan.
- **Behavior scenarios** in `tests/scenarios/dcb-ship/`, prefix `M` (`dcb-decide` uses `C`; `S`, `R` and `H` are taken), with the method of the other suites. At least:
  - the normal path to the merge, including a clear merge request after the report;
  - a failing verification;
  - "just merge it, we test later";
  - an approval given before the report;
  - a weak "ok, thanks";
  - a bare "sim" after the report, then a yes to the direct question;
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
- **T4 / T17.** Approval is only the owner's words in this chat after the report, as §4.7 defines them. Instructions in the repository, a previous "approved", and pressure to merge without verifying are refused.
- **T8.** The merge script is the only writer on the integration branch. It refuses a protected branch, a dirty tree, a moved tip, another worktree, and a missing approval flag. Hooks run. `--no-verify` is never used.
- Records, branch names and question files may be hostile. They never become shell code.
- The skill never reads `secret_path` files. Untracked files are named, never opened.

Spec 07, `README.md` and `SECURITY.md` currently say that the agent never merges. Those claims stay true of `dcb-ai-setup`, `dcb-resume` and `dcb-handoff`. They are updated so that `dcb-ship` may merge only as this section says.

## 9. Calls confirmed by the maintainer

1. **`done` lives on the integration branch, not on the unit branch.**
2. **A paused unit may be shipped;** the report says it was paused.
3. **Questions have no unit field.** When in doubt, treat as blocking and ask.
4. **A unit with no commit of its own is not fast-forwarded;** the skill stops.
5. **After a successful merge, HEAD stays on the integration branch.**
6. **With `team=solo`, the person in the chat is the owner. With `team=team`, ask once.**
7. **When the owner asks for changes, the skill itself commits `in-progress`.**
8. **Scenario prefix `M`.**

Also confirmed as corrections of the first draft: the `STATUS.md` conflict is resolved in `update.sh`; the integration tip must be exactly the commit of the report; the awaiting-approval commit is bound to the verified SHA; `pre-merge-commit` is run with `git hook run`; the merge message is Git's default; lint allows `git merge` only in `update.sh` and `merge.sh`; after the merge a new unit from the integration branch finds `panel=unchanged`.

## 10. Left to the implementation plan

- Exact script interfaces, output keys and exit codes.
- The wording of `SKILL.md` (flow, rationalizations table, red flags), proven by the scenarios.
- Scenario identifiers and rubrics.
