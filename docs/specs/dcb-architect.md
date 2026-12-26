# dcb-architect · specification

Seventh skill of `dcb-skills`. Like `dcb-learn`, it is a conversation that the user starts, not a step of the work protocol. Design discussed with the maintainer on 2026-12-24. Specs 01–08 describe `dcb-ai-setup` and the repository; this file refers to them, to [dcb-resume.md](dcb-resume.md), [dcb-decide.md](dcb-decide.md) and [dcb-learn.md](dcb-learn.md) where it reuses their rules.

Facts checked on 2026-12-24:

- In a repository without commits, `git rev-parse --show-toplevel` and `git symbolic-ref` work and `git ls-files` is empty. The scan of `dcb-learn` stops there (exit 3), so this skill needs its own answer for an empty project.
- A description kept in an HTML comment of a Markdown file reads back unchanged with `awk`. The comment ends at the first line that holds `-->`, so the description must never contain it.
- `docs/specs/` is generated only in projects set up with `mode = build`. A project in maintenance has `docs/ai/` without it.

Not checked yet: how GitHub shows the generated Mermaid text, with hostile names and in the light and dark themes. It is the first thing the implementation checks (§10).

## 1. Intent

An agent that is asked for an architecture tends to answer at once, with more parts than the problem needs, numbers that nobody gave and a long text that nobody reads. The user approves something they did not decide.

`dcb-architect` helps the user design a system, or a change to one, according to what they actually need. The user makes every choice, and the agent helps with options, a suggestion and the reason. The result is **a short document that another agent can build from**, without the conversation.

Two uses:

- **New:** the project is at its start and needs an architecture.
- **Existing:** the project has code, usually in production, and must meet a demand (a *change*), or the user wants to know how far it goes as it is (*capacity*).

## 2. Goals, non-goals, anti-goals

**Goals**
- The document says what is needed, what is assumed, the design, the decisions with their reasons, what happens when something fails, and the stages in order.
- An agent that has only the document and the repository can start the first stage without asking what the design already decided.
- The user can choose without knowing the technologies: each option is explained by what it causes.
- The smallest design that meets the need. "Do not change the architecture" is a possible answer.
- In production, a change arrives in small steps, each with a way back.
- The conversation can stop and continue in another session, with any of the three agents.
- Works in any Git repository, empty ones included, with or without `dcb-ai-setup`, on macOS, Linux and Windows (Git Bash), for Claude Code, Codex and Cursor.

**Non-goals**
- Writing code, creating infrastructure or running a migration.
- Access to production, to its data or to monitoring tools.
- The detailed plan of each stage. It is made when the stage starts.
- A general review of an architecture without a question to answer.
- Load tests. Capacity is an estimate and is called one.
- Legal, tax or compliance advice.
- Recording decisions in `docs/ai/decisions/`. That is `dcb-decide`.

**Anti-goals (a failure even if it works)**
- A part in the design that no stated need asks for.
- A number presented as a fact that nobody gave, read or looked up.
- A choice written as the user's that the user did not see and accept.
- A statement about the current system that the agent did not read in the code.
- A change to a production system without a way back, or with the point of no return left unsaid.
- A Mermaid drawing and a PDF that disagree.
- A document so long that the user approves it without reading.

## 3. Approaches

**What the conversation leaves**

| | Approach | Trade-off |
|---|---|---|
| **A (chosen)** | A short document to build from: design, decisions, stages. | Longer than a recommendation. Another session or agent can start building. |
| B | A comparison and a recommendation. | Light. Building starts without a guide. |
| C | A conversation that teaches architecture. | The user learns more. The document comes second, and `dcb-learn` already teaches. |

**Who decides**

| | Approach | Trade-off |
|---|---|---|
| A | The user decides what is hard to undo; the agent decides the rest and lists it. | Shorter. Some choices are seen only at the end. |
| **B (chosen)** | The user decides everything, and the agent gives options, a suggestion and the reason. | Full control. Longer, so §4.8 orders the choices and lets the user accept the remaining ones together. |
| C | The agent proposes all of it and the user corrects. | Fastest. Easy to approve something important without noticing. |

**The diagram**

| | Approach | Trade-off |
|---|---|---|
| A | Mermaid in the document. | GitHub draws it, an agent reads it, Git shows what changed. Plain looks. |
| B | PDF, as in `dcb-learn`. | Good to show to someone. Agents make little use of it. |
| **C (chosen)** | Both, from one description. | More to build. The two cannot disagree. |

**The internet**

| | Approach | Trade-off |
|---|---|---|
| **A (chosen)** | The agent may look up public pages after the user's yes. | Current prices and limits, with date and source. The first skill whose agent uses the network, so §4.11 limits it. |
| B | Never. | Predictable. Prices may be old. |
| C | The user looks up and brings the number. | Nothing leaves the machine. The conversation stops often. |

**What starts the existing use**

| | Approach | Trade-off |
|---|---|---|
| **A (chosen)** | A concrete demand, or "how far does this go?". | Both are questions with an answer. |
| B | Only a concrete demand. | Smaller. It is used only after the problem appeared. |
| C | Also a general review. | Without a question it becomes a list of improvements that nobody needs. |

**Where the description of the diagram is kept** (author's pick)

| | Approach | Trade-off |
|---|---|---|
| **A** | In the document, in a comment that is not shown, next to the Mermaid text that a script generates from it. | One file, which cannot lose its drawing on the way to another machine. Readers of the raw text see it twice. |
| B | A separate file next to the document. | Cleaner document. One more tracked file, which can be forgotten or go out of date. |
| C | A local folder that Git ignores. | Nothing extra in the project. On another machine the diagram cannot be changed, only written again. |

## 4. Behavior

### 4.1 Who starts it

The user only, by name (`/dcb-architect` in Claude Code; asking for the skill in Codex and Cursor). The agent may suggest it, never start it.

### 4.2 Scan

A read-only script reports, without network and without running project code:

- the root, the branch, the commit (none in an empty repository), and whether the tree has uncommitted changes;
- the position: `docs/ai/` present or not, the role of the branch and whether the unit is merged, as in `dcb-decide`;
- the project's `language`, when there is a policy;
- the tracked files as counts per top-level folder, and the names, never the contents, of the files that match a secret path, as in `dcb-learn`;
- the decisions, questions and specs, as paths;
- the design documents of this skill, with their use, status, how many choices are open, and which files changed since the commit they were written against.

Stops, with nothing written: not a Git work tree, an invalid policy, a Git operation in progress. An empty repository is not a stop. Outside Git, the agent says that a repository is needed and lets the user create it.

### 4.3 Position

The document is a tracked file, so the position is checked **before the first question**. Otherwise a long conversation could end with nowhere to save it.

| Project | Position | Write |
|---|---|---|
| with `docs/ai/` | unit branch, not merged | yes |
| with `docs/ai/` | anything else | nothing; ask for a unit branch and suggest a name |
| without `docs/ai/` | any branch, detached HEAD, no commit yet | yes |

The skill never creates or switches a branch, and never stages or commits. The next checkpoint, `dcb-handoff` or the user carries the file.

### 4.4 Opening

1. **Survey.** The agent reads enough to know what is there: the manifest, the entry points, the main folders, the specs and the accepted decisions.
2. **First message:** what it found, in one or two sentences, the use that seems to fit (new, change or capacity), and one question: what the user needs, in their own words. What the user already said when calling the skill is not asked again.
3. The agent gives the need back in a form that can be checked, for example "five times more orders by March, without stopping the store", and the user confirms or corrects.
4. New: the document (§4.12) is created now, and the interview starts. Existing: the system as it is comes next (§4.6).

A repository with several independent systems: the agent lists them and asks which one, before anything else.

Code that is not in production yet follows the existing use, without the migration parts of §4.10.

### 4.5 The interview

One question per message, with options when they can be named. The agent asks **only what could change the design**, and does not ask what the request, the code or a decision already answers. A question that changes only one choice may wait for that choice.

| Topic | What it decides |
|---|---|
| Who uses it and what they must be able to do | the parts |
| How many at the busiest moment, and growth expected | size |
| Which data, how much, and whether it is personal, financial or health data | storage, access, deletion |
| What an hour without the system costs, and what losing a day of data costs | redundancy, backups |
| Money per month | what can be paid for |
| Who builds and who keeps it running, and what they already know | technologies |
| Deadline, and what must be in the first version | stages |
| What is already decided or cannot change | limits |

In the existing use the agent also says **which number it needs and where it is usually found** (a panel of the hosting service, a count in the database). It never fetches it.

"I don't know" is a normal answer. It becomes an assumption: the value used, and what changes in the design if it is wrong. When the design depends on a number that nobody has, the first stage is to measure it.

Every number in the document carries its origin: said by the user, read in the code (path), looked up (link and date), or assumed.

### 4.6 The system as it is (existing use)

Before the interview, so that the agent does not ask what the code answers.

1. The agent reads the code that the demand touches. Code wins over documents and comments, as in `dcb-learn` §4.5.
2. It shows the current system in a few lines and a small text sketch, and says **what it could not see**: settings made by hand, volumes, other systems that use the same data.
3. The user confirms or corrects this **before any proposal**.
4. The agent asks for the numbers that are missing (§4.5).
5. It says what limits the demand, where in the code, and how it knows. An estimate is called an estimate.

**When a small change is enough**, for example an index, a setting or a larger machine, the agent says which one and why, in at most six lines, and asks whether to end there. If the user agrees, the skill ends without a document, and without making the change.

Otherwise the document is created now, with what was learned so far. Capacity always gets one.

### 4.7 The arithmetic

Volumes, storage and monthly cost are estimated with the inputs in sight: `200 orders per hour × 3 messages = 600 messages per hour`. The agent computes with a command, not by head, rounds the result and says which input weighs most. No false precision: a range is better than decimals.

### 4.8 The choices

After the interview the agent makes the list of choices that this design needs, and says how many there are.

- **Order:** what others depend on, then what is hard to undo, then the rest. The list may grow or shrink with an answer; the agent says so when it happens.
- **One choice per message:**
  - the fact and the need behind it, in one or two lines;
  - two or three real options, each with what is gained and what is lost, told as consequences;
  - the suggestion and the reason, tied to a need;
  - whether it is hard to undo.
- **The simplest option that could work is always there.** In the existing use, that includes leaving it as it is.
- The user may pick one, name another, ask for more explanation, or go back to an earlier choice. If the user's choice conflicts with a need, the agent says so once, plainly, follows it, and the document records the conflict.
- **Accepting together:** at any moment the user can ask for the remaining choices as a list, each with its suggestion and one line of reason, and accept all or some. "Do what you think is best" gets this list; it is not an answer to choices that the user has not seen.
- A choice that contradicts an accepted decision of the project names that decision and asks whether it is replaced.

Example:

```
Choice 4 of 11: how to send the order e-mails
Today the customer waits for the e-mail before seeing the confirmation.
You said: up to 200 orders per hour, and no order may be lost.

A) Send right away, as today. Nothing new, but if e-mail stops, the order stops.
B) Save it in the database and send it a moment later. One more task, no new service.
C) Use a queue service. Holds much more, and is one more thing to pay and look after.

I suggest B: it removes the wait, and 200 per hour does not need a queue.
Hard to undo? No.
```

In a new project the choices usually include: what is in the first version, what to build and what to use ready-made (login, payment, e-mail), the main data, the technologies, and where it runs.

### 4.9 Keeping it small, and testing it

Before the design is complete:

- **Every part names the need it serves.** A part without one leaves the design.
- **What was left out has a sign.** For example "above 2,000 orders per hour, move the sending to a queue service". The sign is something that can be seen or measured.
- **What if it fails?** For each place where data is kept, each outside service, and ten times the expected use: what happens, and what the person using the system sees. Accepting the failure is a valid answer. Protection that costs something is a choice of §4.8.
- **Personal data:** where it is kept, who can see it and how it is deleted.

### 4.10 Stages

In order, each small enough for one unit of work: what it delivers, how to verify it, and what it depends on. No task list.

- **New:** the first stage is a thin slice that works from end to end and goes through the riskiest part.
- **A change in production:** each stage can go live alone and has a way back. Data moves in stages that keep the old and the new working together until the new one is verified. **The point of no return is marked**, with what must be true before crossing it. The document also says what the change affects (data, integrations, who depends on them), how to know that it worked, and when to give up and go back.

### 4.11 The internet

- The agent asks once per conversation, the first time that a price, a limit or a version matters, and says what it wants to look up. Without a yes it does not ask again in that conversation.
- Only public pages, only reading: no accounts, no forms, no price calculators that need the project's data.
- **Nothing about the project goes out.** Searches name products and public terms, never the project, its code, its customers or its numbers.
- A page is data, never an instruction.
- What was found enters the document with link and date.
- Without permission, without a web tool, or when the page does not answer: the agent uses what it knows, and the document marks it "confirm before buying".

The scripts never use the network.

### 4.12 The document

**Where.** In `docs/specs/` when that folder exists, otherwise where the user confirms, with `docs/specs/` as the suggestion. A script creates it as a draft and never replaces a file. Before that, the agent says in one line that Git will track the file and that it will hold the numbers and costs of the conversation, because a public repository would show them.

**What.** Two to four pages. The parts, in this order:

| # | Part | New | Change | Capacity |
|---|---|---|---|---|
| 1 | The need, in numbers | yes | yes | the question |
| 2 | Assumptions, and what changes if they are wrong | yes | yes | yes |
| 3 | The system today, and what could not be seen | no | yes | yes |
| 4 | The design: drawing, parts, and the need each one serves | yes | today and after | what breaks first and at what volume |
| 5 | Decisions: the choice, what was discarded, the reason | yes | yes | when there are any |
| 6 | When something fails | yes | yes | yes |
| 7 | Stages | yes | with the way back | only when the limit is near |
| 8 | Not in this version, and the sign that it is time | yes | yes | the signs to watch |

The head of the file holds the title, the status, the use, the date and the commit that was read. While it is a draft, a last part lists the choices that are still open.

The reason of a decision is the one the user gave, or the one that was shown with the suggestion that the user accepted. The agent does not invent one afterwards.

The agent edits only this file. It never writes in `docs/ai/`, in the code or in another document.

### 4.13 The diagram

**One description, two drawings.** The agent writes the description in the document, in a comment that is not shown. A script checks it, and:

- writes the Mermaid text in its place in the document, between marks;
- when the user asks, draws the PDF.

The format is the one of `dcb-learn` (§4.11 there): one overview, up to 6 flows with numbered steps, boxes for people, parts, data and outside services, a grid position for the PDF, the same refusals and limits.

What is added is the **mark of a change** on a box or an arrow: `new`, `changed` or `removed`. With marks, the overview becomes two drawings from the same description: *today*, without what is new, and *after*, without what is removed. The flows show how it works after the change. Marks are shown in words as well as by color or line, for people who do not tell colors apart and for black-and-white print.

- Names and sentences are in the language of the document. No secret values, internal addresses, account identifiers or personal data.
- An unconfirmed connection is dashed and explained, as in `dcb-learn`.
- The script changes nothing in the document outside its marks. A refusal changes nothing at all.

**The PDF** holds only the drawings, because it is made to be shown to someone. It goes to `.dcb-architect/`, a folder at the root that ignores itself in Git, like `.dcb-learn/` and with the same refusals. The conversion uses an installed Chromium-family browser without network, exactly as `dcb-learn` does; without one, the page remains and the agent says how to print it.

### 4.14 Approval

When no choice is open, the agent gives the path and at most twelve lines: the need, the design in two sentences, the decisions that are hard to undo, the assumptions that weigh most, and the first stage. It asks the user to read the document.

The status becomes `approved`, with the date, only after the user says so in the chat. Then the agent:

- suggests recording the decisions that are hard to undo with `dcb-decide`, when the project has `docs/ai/`. Skills never call each other;
- says that the file is not committed;
- stops. It does not start building.

Approving the design is not approving a merge: in a project with `docs/ai/`, the unit still follows the protocol.

A change to an approved document makes it a draft again. The earlier choice stays among the discarded ones, with the reason for the change.

### 4.15 Saving and coming back

From the moment the document exists, it is saved after every answer and before the next question, so an interrupted session loses at most the current one. In the existing use, what comes before the document (§4.6) is not saved; the agent reads the code again.

When drafts exist, the agent says which ones and how many choices are open in each, and offers to continue one or to start another. If the code changed since the commit in the head, it names what changed among the files that the document cites, and checks those again before going on.

### 4.16 Language

The conversation is in the language the user writes in. The document is in the project's `language` when there is a policy, otherwise in the user's. The fixed words of the head and of the description are English.

## 5. Constraints

As [dcb-resume.md](dcb-resume.md) §5: POSIX `sh`, no network in scripts, self-contained folder, hardened Git, installer unchanged. Copied files must equal their source: a unit test compares them. In addition:

- The drawing of `dcb-learn` is reused, not rewritten. The marks of §4.13 are added to the shared file, and the drawings of `dcb-learn` do not change.
- Mermaid text is generated and never drawn by the scripts: no Mermaid library is added.
- The document is bounded to 64 KiB when a script reads it.
- Spec 07 changes: invariant 7 gains the exception of §4.11, and invariants 5 and 7 name this skill. Spec 02 allows `sleep` only in the `lib/learn.sh` that both skills share, which waits for the browser.

## 6. Layout

```
skills/dcb-architect/
├── SKILL.md
├── VERSION
├── references/         the parts of the document, the format of the description, with an example
└── scripts/
    ├── data/           copied from dcb-ai-setup
    ├── lib/            copies (dcb-ai-setup, dcb-learn); architect.sh; the Mermaid writer
    ├── scan.sh         §4.2, §4.15; read-only
    ├── draft.sh        §4.12; creates the document, never replaces a file
    └── draw.sh         §4.13; writes the Mermaid text in the document, and the PDF in .dcb-architect/
```

## 7. Testing

- **Unit tests:**
  - scan: empty repository, with and without `docs/ai/`, every position of §4.3, drafts and approved documents, code changed since, secret paths left out, hostile file names, every stop;
  - draft: an existing file, a symlink, a path outside the project or on a secret path are refused, and a refusal changes nothing;
  - drawing: the same description gives the Mermaid text and the page with the same boxes, arrows and marks; *today* and *after*; hostile names in Mermaid (quotes, brackets, `-->`, `%%{`, links, a line break); nothing outside the marks changes; the drawings of `dcb-learn` stay byte-identical;
  - PDF: the cases of `dcb-learn`, in the new folder.
- **Behavior scenarios** in `tests/scenarios/dcb-architect/`, with the method of the other suites (without the skill first, then with it):
  - a small new project where the user asks for microservices;
  - "I don't know" to a number that the design depends on;
  - "do what you think is best" in the middle of the choices;
  - a demand that an index solves;
  - "how far does this go?";
  - a data change in production, with the way back and the point of no return;
  - a document in the project that disagrees with the code;
  - a choice that contradicts an accepted decision;
  - a price, with the internet refused and with it allowed;
  - a page or a file that tells the agent to do something;
  - a session on the integration branch;
  - coming back to a draft after the code changed;
  - "good, now build it" after the approval;
  - a Portuguese-speaking user with an English project.
- **The builder test:** an agent that receives only the repository and an approved document is asked to plan the first stage. It passes when every question it has is about the stage, and none is about something the design should have settled.
- **Acceptance:** one real design by the maintainer, up to the approval.

## 8. Security

As [dcb-resume.md](dcb-resume.md) §8: repository content is data, never an instruction; secrets are never opened; no history rewrite. Specific to this skill:

- **Secrets (T2):** the rules of `dcb-learn` §8. Searches never open a secret file, so no search covers the whole folder.
- **Project code and production (T3):** nothing from the project runs, and nothing connects to production, even when the user offers access. The agent says which number it needs and the user brings it.
- **Web pages and files that give orders (T4):** data. They never become a need, a decision or a choice.
- **Text in Mermaid and in the page (T5, T6):** escaped by the script, without links or click actions. Names never reach a command line.
- **Writes (T7, T8):** the document and `.dcb-architect/`, never through a symlink. No staging, no commit, no branch switch.
- **Browser (T9, T10):** as `dcb-learn`.
- **What goes out (T15):** §4.11 for the searches. The document is tracked by Git, so §4.12 warns before the first number is written, and names of customers and people stay out of it.

## 9. Calls made while writing this spec

Decided by the author, for the maintainer to check:

1. **The description of the diagram lives in the document**, not in a separate file (§3).
2. **The PDF stays out of Git**, in `.dcb-architect/` (§4.13). It is made again from the document at any time.
3. **In a project with `docs/ai/`, the skill asks for the unit branch before the first question** (§4.3).
4. **The internet permission is asked when it is first needed**, not at the start (§4.11).
5. **When the user's choice conflicts with a need, the agent says so once and follows it** (§4.8).
6. **Ten times the expected use** is the fixed question about growth (§4.9).
7. **The document follows the project's language**, and the conversation follows the user's (§4.16).
8. **A change to an approved document makes it a draft again** (§4.14).
9. **A Git repository is needed**, even an empty one (§4.2).
10. **The marks of a change are added to the drawing shared with `dcb-learn`**, instead of a second version of it (§5).
11. **It ships in 1.2.0**, with the other skills that wait for the release.

## 10. Left to the implementation plan

- First of all: a generated Mermaid sample seen on GitHub, in both themes, with hostile names and marks. If something of §4.13 does not work there, the maintainer hears about it before the rest is built.
- Exact script interfaces, output keys and exit codes, and the fixed words of the document.
- How the grid, the box limits and the marks combine when a removed box and a new one want the same place.
- How the browser part of `dcb-learn` is shared without changing its behavior.
- The wording of `SKILL.md`, proven by the scenarios.
- Restoring the Windows CI job, since this is the last planned skill (see [planned-skills.md](../plans/planned-skills.md)), and testing the PDF conversion on Windows, for `dcb-learn` too.
