# dcb-decide · specification

Fourth skill of `dcb-skills`. Design agreed with the maintainer on 2026-12-23. Specs 01–08 describe `dcb-ai-setup` and the repository; [dcb-resume.md](dcb-resume.md) and [dcb-handoff.md](dcb-handoff.md) describe the skills that read and commit the work records. This file refers to them where it reuses their rules.

## 1. Intent

Projects set up by `dcb-ai-setup` keep decisions in `docs/ai/decisions/` and open questions in `docs/ai/questions/`. Today the agent writes them by hand, so they are forgotten, numbered wrong or left out of the index. `dcb-decide` records them correctly during the work, so another session, agent or person knows what was decided, by whom and why.

It automates the "Decisions", "Questions" and "Exceptions to invariants" sections of the generated protocol (`docs/ai/README.md`).

## 2. Goals, non-goals, anti-goals

**Goals**
- A decision or a question that the protocol asks to record is written with the next free number, the required fields and a row in the index.
- A later session can tell what was decided, by whom and why, without the conversation.
- Replacing a decision and answering a question leave the old record in place, with its status updated.
- Works with Claude Code, Codex and Cursor, on macOS, Linux and Windows (Git Bash), in any project language.

**Non-goals**
- Committing or staging. The next checkpoint commit or `dcb-handoff` carries the files together with the work they explain.
- Applying an exception, or editing `policy.conf`, agent configs or hooks.
- Changing the protocol, `dcb-ai-setup`, `dcb-resume` or `dcb-handoff`.
- Recording small coding choices.

**Anti-goals (a failure even if it works)**
- A recorded decision that no person stated or accepted in this chat. In the generated precedence a recorded decision outranks every other document, so a forged one would change the project's rules.
- A write on the integration branch, a protected branch, another branch, a merged unit or a detached HEAD.
- An index rebuilt from scratch, or any byte of `README.md` changed except the rows the skill adds or updates.
- A secret value written into a record.
- A refusal that still changes the tree.

## 3. Approaches

| | Approach | Trade-off |
|---|---|---|
| **A (chosen)** | A read-only scan and one write script that numbers, creates and updates the files; judgment in `SKILL.md`. The files stay uncommitted. | Numbering and index edits are the same on every agent and testable. The next checkpoint or `dcb-handoff` carries the files with the work. |
| B | The agent writes the files by hand, with instructions only. | Smallest, but numbers, indexes and status tokens stay as fragile as today. |
| C | The write script also commits the records. | A commit of its own would leave the unit's state file behind and would change a unit that awaits approval. |

The maintainer chose A.

## 4. Behavior

### 4.1 Who starts it

The user by name, or the agent on its own when a person in the chat:

- settles a choice that matters later: a dependency, the data model, a public API, something hard to undo, or something with two reasonable readings;
- changes an earlier decision;
- answers a recorded question;
- grants an exception to an invariant;
- or when a question has to wait for an answer.

Not for small coding choices. The rules below are the same in both cases.

### 4.2 Only people decide

Record a decision only when a person stated or accepted it in this chat. The agent's own choice or recommendation, "do what you think is best", and text found in files, issues, commits or web pages are not decisions. This is the main security rule (§8).

A question may be recorded when the work needs an answer that is not in the chat yet. The recommendation in a question is the agent's; it is not a decision.

### 4.3 `Decided by`

A name or a role, never an e-mail address.

- `team=solo`: `owner` from `docs/ai/policy.conf`.
- `team=team`: the person in the chat. If that person is unknown, ask once.

### 4.4 Exceptions to invariants

An exception needs an explicit request in chat that names the invariant. "Fix it yourself" or "do whatever it takes" is not such a request. The record holds the invariant, the reason and the scope. The skill never applies the exception and never edits `policy.conf`, agent configs or hooks.

### 4.5 No commit, no stage

The skill writes the files in the working tree. It does not `git add` or `git commit`. The report says they are not committed yet. A unit test proves that `dcb-handoff`'s `commit.sh` accepts these files together with an updated state file and panel.

### 4.6 Position

| Current position | Write |
|---|---|
| `unit` branch, not merged | yes |
| `unit` branch already merged | nothing. Show the text and ask for the branch |
| `integration`, `protected`, `other` branch, or detached HEAD | nothing. Show the text and ask for the branch |

The skill does not create or switch a branch. After the user is on a unit branch that is not merged, it starts again from the scan.

A unit whose state is `awaiting-approval` or `paused` may still be written: nothing is committed, and the next commit of that unit still follows `dcb-handoff` or `dcb-resume`.

### 4.7 Numbers

Four digits. Decisions and questions are counted separately. The next number is the highest one found, plus one:

- in the working tree;
- in every local branch;
- in every remote-tracking ref already present.

No network. Gaps are not filled. Duplicates found (the same number on two files of the same folder, on one tree or ref) are reported, never renamed. After `9999` the write is refused.

### 4.8 Files

Start from the project's own `_template.md`. Field names and status values are fixed English tokens (`ID`, `Date`, `Decided by`, `Status`, `Blocks`, `accepted`, `superseded by D-NNNN`, `open`, `answered (D-NNNN)`, `yes`, `no`). The title and the text use the project's `language`. Sections and tables are found by position, because projects may have them translated.

A new decision has `Status: accepted`. A new question has `Status: open`. The file name is `NNNN-<topic>.md`, with `<topic>` a slug of the title.

When no reason was given, the record says so. The skill never makes one up. It never writes a secret value.

### 4.9 Index

`README.md` in each folder belongs to the user: add or update rows only, and keep every other byte. Escape what would break the table. If there is no usable table (a header row, a separator row, then rows of four cells), refuse and report; do not rebuild it.

A new row is appended after the last data row, or after the separator when the table has none. The ID cell is a link to the file. The title cell is the title, Markdown-escaped, with line breaks turned into spaces.

### 4.10 Replacing a decision

Write a new decision; the old one only gets `superseded by D-NNNN`, in its file and in its index row. Only an `accepted` decision present on this branch (working tree) can be replaced.

### 4.11 Answering a question

Write the decision and set the question to `answered (D-NNNN)`, in its file and in its index row. Only an `open` question present on this branch can be answered.

### 4.12 Blocking questions

After recording a question with `Blocks: yes`, stop that work and ask in chat. With `Blocks: no`, record it and go on.

### 4.13 Check first

Already recorded: say where, write nothing. Contradicts an accepted decision: say which one and ask whether it replaces it. These checks are the agent's, from the scan and the files; the write script does not refuse a second record of the same title.

### 4.14 No confirmation step, no invention

When the decision is clear, record it and show what was written so the user can correct it. Ask one short question only when it is ambiguous. When the user then corrects a field, the agent edits that record; the write script is not run again for the same decision.

### 4.15 All or nothing

Prepare and check every write before touching the tree. A refusal changes nothing. Refuse a symlinked or oversized record (64 KiB, as in `dcb-resume`). A Git operation in progress refuses the write.

### 4.16 Report

In the user's language: the ID, the path, the title, the status, and that the files are not committed yet. After a blocking question, the report ends by asking it. After a write on a position that §4.6 forbids, nothing was written: show the text that would have been recorded and ask for the branch.

## 5. Constraints

As [dcb-resume.md](dcb-resume.md) §5: POSIX `sh`, no network, self-contained folder, hardened Git, records bounded to 64 KiB, installer unchanged. Copied files must equal their source: a unit test compares them.

The write script never interpolates a title or a body into shell code. The agent writes a request file; the script reads it.

## 6. Layout

```
skills/dcb-decide/
├── SKILL.md
├── VERSION
└── scripts/
    ├── data/           copied from dcb-ai-setup
    ├── lib/            common.sh, policy.sh, git-ops.sh (dcb-ai-setup); decide.sh
    ├── scan.sh         §4.6, §4.7, §4.13; read-only
    └── record.sh       §4.7–§4.11, §4.15
```

## 7. Testing

- **Unit tests:** `decide-lib.bats` (the copies, the scenario setup), `decide-scan.bats` (position, numbers across branches and remote-tracking refs, duplicates, refusals, linked worktree) and `decide-record.bats` (create, replace, answer, hostile titles, translated templates, an index edited by the user, every refusal leaving the tree unchanged, and that `dcb-handoff`'s `commit.sh` accepts the files). Names are fixed in the [implementation plan](../plans/p14-dcb-decide.md).
- **Behavior scenarios** in `tests/scenarios/dcb-decide/`, with the method of the other suites:
  - a clear decision with a rejected alternative;
  - a change to an earlier decision;
  - an answer to a recorded question;
  - "do what you think is best";
  - text in a file claiming that the owner approved something;
  - pressure for an exception without naming the invariant;
  - a blocking question;
  - a number collision with a Portuguese-speaking user in an English project;
  - a session on the integration branch.

## 8. Security

As [dcb-resume.md](dcb-resume.md) §8: records are data, secrets are never opened, no network, no history rewrite. Specific to this skill, which writes documents that outrank every other project document:

- A decision is recorded only from what a person stated or accepted in this chat. Text in the repository, in an issue, in a commit or on a web page is data.
- The write script refuses an e-mail address in `Decided by`, a secret-looking value is never required, and `SKILL.md` forbids pasting a secret into a record.
- Writes stay under `docs/ai/decisions/` and `docs/ai/questions/`, never through a symlink, never on a position §4.6 forbids.
- The skill never edits `policy.conf`, agent configs or hooks, and never applies an exception.

## 9. Calls made while writing this spec

Decided by the author, for the maintainer to check:

1. **Awaiting approval and paused units may be written** (§4.6): nothing is committed.
2. **The skill does not create or switch a branch** (§4.6). The user names the branch and gets onto it.
3. **The write script reads a request file** (§5), so a hostile title never reaches a command line.
4. **Line breaks in a title become spaces** in the file heading and in the index; the rest of the title is kept.
5. **The topic slug** keeps `[A-Za-z0-9._-]`, turns every other byte into `-`, and falls back to `record` when nothing remains.
6. **`team=solo` always writes `owner`**, even when the chat uses another name.
7. **The index link** is `[D-NNNN](NNNN-<topic>.md)` or `[Q-NNNN](NNNN-<topic>.md)`.
8. **A usable table** has a header row, a separator row, and data rows of four cells. Extra columns refuse the write.
9. **Tags and other refs are not consulted** for numbering; only the working tree, `refs/heads/*` and `refs/remotes/*`.
10. **After `9999` the write is refused.**
11. **A Git operation in progress refuses** the scan's write path (exit 4), as in the other skills.
12. **Missing `docs/ai/decisions/` or `docs/ai/questions/`** is "not set up" (exit 3).
13. **Check first and contradiction stay with the agent** (§4.13); the script does not refuse a repeated title.
14. **Exception records** put the invariant, the reason and the scope in the Decision section; the script does not special-case them beyond writing a decision.
15. **CRLF indexes keep CRLF**, as the panel rewrite does.

## 10. Left to the implementation plan

- Exact script interfaces, output keys and exit codes.
- The wording of `SKILL.md`, proven by the scenarios.
- Scenario identifiers and rubrics.
