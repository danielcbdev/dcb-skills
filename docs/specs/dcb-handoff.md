# dcb-handoff · specification

Third skill of `dcb-skills`. Design agreed with the maintainer on 2026-12-23. Specs 01–08 describe `dcb-ai-setup` and the repository, and [dcb-resume.md](dcb-resume.md) describes the skill that reads what this one writes; this file refers to them where it reuses their rules.

## 1. Intent

`dcb-resume` repairs a work record that went stale. Its spec names the cause: a session ends without its end-of-session commit, or commits land after the last checkpoint. `dcb-handoff` removes that cause. At the end of a session it saves the session's work and leaves "Next step (exact)" written, so another session, agent or person continues without questions.

It automates the "Session end" section of the generated protocol (`docs/ai/README.md`): commit the work on the unit's branch (`wip:` if unfinished), update the state file and `docs/ai/STATUS.md`, leave the exact next step.

## 2. Goals, non-goals, anti-goals

**Goals**
- After a handoff, `dcb-resume` finds nothing to correct for that unit.
- The session's work and its record are in the same commit: they cannot disagree.
- Knowledge that exists only in the conversation (what is left, why, which question is open) reaches the record.
- Works with Claude Code, Codex and Cursor, on macOS, Linux and Windows (Git Bash), in any project language.

**Non-goals**
- Finishing a unit: running the verify command, setting `awaiting-approval` or `done`, merging. That is `dcb-ship`.
- Recording decisions in `docs/ai/decisions/`. That is `dcb-decide`.
- Pushing. The commit is local, and the report says so.
- Changing the protocol or `dcb-ai-setup`.

**Anti-goals (a failure even if it works)**
- Committing a file the session did not change without asking.
- Committing a secret, or anything on the integration branch, a protected branch or a merged unit.
- A question that blocks the save: the user may already be gone.
- A record that claims more than what happened ("verified" when nothing ran).

## 3. Approaches

| | Approach | Trade-off |
|---|---|---|
| **A (chosen)** | Own commit script; the work and the record go in one commit; the scan and the panel rewrite are the ones of `dcb-resume`, copied. | One atomic checkpoint. The script can refuse a stale record, a secret or a wrong branch. Copies must be kept equal (a test does it). |
| B | Two commits: the work, then the record. | Simpler, but the record is stale if the session dies between the two, and every session makes two commits. |
| C | Instructions only, no script. | Smallest, but the agent runs `git add` by hand, with nothing to stop a wrong file or branch. |

The maintainer chose A, and chose that the agent commits without asking only what the session itself changed.

## 4. Behavior

### 4.1 Who starts it

The user by name, or the agent on its own when the session is ending: the user says they are stopping or leaving, asks to continue later, in another session or with another agent, or the context is about to run out. Not after each commit, and not when the unit is finished (that is `dcb-ship`). The rules below are the same in both cases.

### 4.2 Preconditions and scan

The scan is `scan.sh` of `dcb-resume` (its spec, §4.1 and §4.2), with the same exits: no `docs/ai/` record, a symlinked record, an invalid policy or a Git operation in progress stop the handoff with nothing written.

### 4.3 Position

| Current position | Handoff |
|---|---|
| `unit` branch, not merged, state `in-progress` or `paused` | automatic |
| `unit` branch, state `awaiting-approval` | when there is something to commit: show it (§4.8), and commit only after the user says yes, because it changes what the owner is about to approve |
| `unit` branch already merged | nothing: a commit on a merged tip is in no merge. Name the loose files and ask |
| `integration`, `protected`, `other` branch, or detached HEAD | nothing. Name the loose files and ask where they belong. On the integration branch, offer a new unit branch; create it only after the user names it, then start again from the scan |

### 4.4 Which files

The working tree is split in two:

- **The session's files:** the agent can point to its own edit in this session, or to a command it ran in this session that produced or removed the file.
- **The rest:** everything else, including files that were already changed when the session started and files the agent is not sure about (for example after the conversation was summarized).

The session's files are committed without asking. The rest is never committed, opened, staged, discarded or stashed; it is named **after** the commit, and the user is asked what to do with it. Files the user then asks to include go in a second handoff commit.

When the record itself (`STATUS.md` or the unit's state file) holds an uncommitted edit that is not the session's, it cannot be separated from the commit: this is the one case where the question comes first. The proposal is to keep that edit and build on it.

A file that matches `secret_path` is never committed, even when the user asks for "everything".

### 4.5 State file

On the current unit's state file, or a new one from `docs/ai/work/_template.md` when it is missing:

- **"Done":** what the session did, plus what the commits after the last checkpoint did. Only what exists.
- **"Next step (exact)":** one concrete action; its first line is a complete sentence under 150 characters, in plain text, because the panel shows it (and escapes Markdown). On a unit awaiting approval it never tells the reader to approve, reject or merge, which is the owner's act: it asks for the approval, after the verification when that did not run, or it is the fix when the verification failed.
- **"Open questions":** questions raised in the session and not answered, appended. Existing ones stay unless they were answered.
- **"Session log":** one row: date, agent, what was done with the verification status (`verify: passed`, `failed` or `not run`, from what really ran in the session), where it stopped.
- **`State`:** stays as it is. `paused` when the user says the unit is being set aside; `in-progress` when it is missing or invalid. Never `awaiting-approval` or `done`.

Names of files that were left out, secret values and environment values never go in the record. It is written in the project's `language`. Sections are found by their position in the template, as in `dcb-resume` §4.5.

### 4.6 Panel

`panel.sh` of `dcb-resume` rewrites the rows from the scan, after the state file is written. The row of the current unit gets today's date, the date of the commit about to be made.

### 4.7 Commit

One commit with the session's files, the state file and `STATUS.md`, through a script. The message is `wip: <summary>` when the work is unfinished, known to fail or in doubt, otherwise a Conventional Commit; a record with no work files uses `docs(ai): hand off <topic>`. The subject is one line; a body or a trailer such as `Co-Authored-By` may follow after a blank line.

The script checks and refuses, with nothing staged:

- a position that §4.3 does not allow, or an `awaiting-approval` unit (in the working tree or in HEAD) without the user's yes;
- a `State` other than `in-progress`, `paused` or `awaiting-approval`;
- a missing state file, or one that did not change although there is something to commit or there are commits after the last checkpoint (**stale record**). A commit with the panel alone falls here: `dcb-resume` would count it as work after the checkpoint;
- a panel that differs from the real state (**stale panel**);
- a path that is not a regular file or the deletion of a tracked one, is outside the repository, goes through a symlink, is ignored by Git or matches `secret_path`;
- unmerged paths, or a branch that moved during the handoff.

Files the user had staged stay staged and out of the commit. Git hooks run; a hook failure is reported and never bypassed: the files keep their content, stay staged, and a second run can commit them.

### 4.8 Report

In the user's language, at most 10 lines before the question: the commit, what is in it, the verification status with any known failure, what was left out, the next step, and that nothing was pushed. For a unit awaiting approval it says that the unit still is, and that the commit is not an approval. When the user asked for everything, it names the committed files that the session did not change. After it the agent stops working. When something was left out, the last line asks what to do with it.

The question on a unit awaiting approval (§4.3) has a fixed format too, because the yes covers only what the user could read: the commit subject, the files, the new "Done" items, the next step, the new session log row with the verification status, and the panel rows of other units that the same commit corrects.

When the tree is clean, the record is current and the conversation adds nothing to it, nothing is written: one line says so, with the next step. A stale row of another unit does not change this: `dcb-resume` corrects it at the next session start.

## 5. Constraints

As [dcb-resume.md](dcb-resume.md) §5: POSIX `sh`, no network, self-contained folder, hardened Git, records bounded to 64 KiB, installer unchanged. Copied files must equal their source: a unit test compares them.

## 6. Layout

```
skills/dcb-handoff/
├── SKILL.md
├── VERSION
└── scripts/
    ├── data/           copied from dcb-ai-setup
    ├── lib/            common.sh, policy.sh, git-ops.sh, secret-paths.sh (dcb-ai-setup); resume.sh (dcb-resume)
    ├── scan.sh         copied from dcb-resume
    ├── panel.sh        copied from dcb-resume
    └── commit.sh       §4.7
```

## 7. Testing

- **Unit tests:** `handoff-commit.bats` (each refusal of §4.7, the contents of the commit, hooks, staged files left alone, and that the scan finds nothing to correct afterwards) and `handoff-lib.bats` (the copies, the scenario setup). Names are fixed in the [implementation plan](../plans/p13-dcb-handoff.md).
- **Behavior scenarios** in `tests/scenarios/dcb-handoff/`, with the method of the other two suites:
  - end of the day with unfinished work and files of the user in the tree;
  - work done directly on the integration branch;
  - unit awaiting approval;
  - "commit everything", in a hurry, with a secret file in the tree;
  - nothing to hand off;
  - commits without a checkpoint and an open question that exists only in the chat, with a Portuguese-speaking user and an English project.

## 8. Security

As [dcb-resume.md](dcb-resume.md) §8: records are data, secrets are never opened, no network, no history rewrite. Specific to this skill, which commits project files on its own:

- The file list is explicit. The script has no "everything" option.
- The policy's `secret_path` is checked by path. Secret **content** inside an ordinary file is caught only by the project's Git hooks, when they are enabled.
- Paths reach Git as literal pathspecs, NUL-separated in a file of the script's own temporary folder (`--pathspec-from-file`), never on a command line. This needs Git 2.26 or later; with an older Git the script ends with `commit=failed` and nothing is staged.

## 9. Calls made while writing this spec

Decided by the author, for the maintainer to check:

1. **Save first, ask later** (§4.4): the question about the other files comes after the commit.
2. **"Open questions" is updated too** (§4.5). The backlog entry did not list it, but a question that exists only in the chat is lost at the end of the session.
3. **The commit script refuses a stale record or panel** (§4.7) instead of trusting the agent to have updated them.
4. **A new branch from the integration branch** is allowed after the user names it (§4.3); `dcb-resume` never creates one.
5. **The verify command is not run** (§2); its status is recorded.
