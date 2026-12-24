# dcb-learn · specification

Sixth skill of `dcb-skills`. Unlike `dcb-resume`, `dcb-handoff`, `dcb-decide` and `dcb-ship`, it is not part of the work protocol. Design discussed with the maintainer on 2026-12-24. Specs 01–08 describe `dcb-ai-setup` and the repository; this file refers to them and to [dcb-resume.md](dcb-resume.md) where it reuses their rules.

Facts checked on 2026-12-24 in throwaway repositories (macOS, Git 2.54, Chrome):

- A folder whose own `.gitignore` holds `*` ignores itself. `git status`, `git ls-files --others --exclude-standard` and `git add -A` do not see it, the scan of `dcb-resume` reports `tree=clean`, and no project file changes. It survives a branch switch. `git clean -d` keeps it; `git clean -x` deletes it. A linked worktree does not see it.
- `awk` can draw boxes, arrows and a legend as an HTML page with inline SVG from a plain text description. A box named `Orders <script>alert(1)</script>` came out as visible text. A long name overflowed its box.
- Headless Chrome turned that page into a two-page landscape PDF in about two seconds, with a temporary profile, while the user's own Chrome kept running.
- **Started plainly, that Chrome contacted Google servers on its own.** With the flags of §4.11 its network log shows no byte sent or received, and the PDF is the same.

## 1. Intent

The user has a project whose code an agent wrote. They know what they asked for and not what was built. `dcb-learn` helps them understand it, from the architecture to the business rules, until **they can explain it to another person on their own**.

That goal decides the method. Reading an explanation feels like understanding; only explaining shows whether it is. So the user answers and explains along the way, in short answers, and the agent corrects.

It also draws the system: an architecture diagram that shows the parts, and how each feature goes through them, as a PDF to look at or to show to someone.

## 2. Goals, non-goals, anti-goals

**Goals**
- At the end, the user can answer in their own words: what the system does and for whom, which parts it has and how they connect, what happens in one real case from start to finish, and which rules it follows.
- Most answers are one letter. The longest is one or two sentences.
- The user can stop at any step and continue in another session, with any of the three agents.
- A diagram on request, at the start or at any moment, that a person who has never seen the project can read.
- Works in any Git repository, with or without `dcb-ai-setup`, on macOS, Linux and Windows (Git Bash), for Claude Code, Codex and Cursor.

**Non-goals**
- Writing project documentation, or anything that Git tracks.
- Changing or fixing code, even when the study finds a bug.
- Recording decisions or questions in `docs/ai/`.
- Studying one delivery (a branch or a diff) by itself. It may come later as "what changed since the last study".
- Sharing the study between people or machines.
- Installing a browser or any other tool.

**Anti-goals (a failure even if it works)**
- An explanation, a question or a "correct answer" that the agent did not check in the code.
- An invented reason for a rule.
- A session that feels like an exam: scores, long answers demanded, "I don't know" treated as a failure.
- A sentence in the summary presented as the user's that the user did not write or accept.
- A diagram with so many boxes and arrows that nobody reads it, or with an unconfirmed connection drawn as certain.
- A secret value in a question, in the summary or in the diagram.

## 3. Approaches

**The method**

| | Approach | Trade-off |
|---|---|---|
| A | The agent asks, the user answers. | Shows what the user already knows. Teaches nothing: at the start most answers are "I don't know". |
| B | The agent explains, in chat or in a document. | Comfortable. Nothing shows whether the user can repeat it. |
| **C (chosen)** | The agent explains a piece, asks about it and corrects. Mostly multiple choice, one own sentence per stage, a rehearsal at the end. | More work for the user, and it trains exactly the goal. |

The maintainer chose C, and asked for multiple choice and no long answers. Recognizing an answer in a list is easier than remembering it, so C keeps two moments without a list: the sentence that closes each stage, and the rehearsal.

**Where the study is saved**

| | Approach | Trade-off |
|---|---|---|
| A | In the project, tracked by Git. | Follows the project to other machines. Every session needs a unit branch, commits and an approval, and in a public repository the notes are public. |
| **B (chosen)** | A folder in the project that Git ignores. | No branch, no approval, any repository. Does not go to another machine, and is lost with the project folder. |

The maintainer chose B, with progress and a summary.

**How it is built**

| | Approach | Trade-off |
|---|---|---|
| **A (author's pick)** | Scripts for the scan, the study folder and the drawing. The conversation is in `SKILL.md`. For the drawing, the agent writes a short text description and a script checks it and draws it. | The same drawing on every agent, testable, project text always escaped. The layout is a simple grid. |
| B | Instructions only; the agent writes the HTML or the SVG by hand. | Smallest. Overlapping boxes, a different look every time, and unescaped project text in a page that a browser opens. |
| C | A diagram library, such as Mermaid. | Better automatic layout. Needs the network or a large JavaScript file inside the skill. |

## 4. Behavior

### 4.1 Who starts it

The user only, by name (`/dcb-learn` in Claude Code; asking for the skill in Codex and Cursor). It is a long conversation, so the agent never starts it on its own.

### 4.2 Scan

A read-only script reports, without network and without running project code:

- the root, the branch, the short commit, and whether the tree has uncommitted changes;
- the tracked files, as counts per top-level folder, **without** the ones that match a secret path;
- the names, never the contents, of the tracked files that match a secret path;
- whether the project has the `docs/ai/` record, and its decisions, questions and specs as paths;
- the study folder: absent, present or unusable, and what it holds;
- whether this is a linked worktree.

Secret paths come from `docs/ai/policy.conf` when it exists, otherwise from the base list of `dcb-ai-setup`. An invalid `policy.conf` stops the skill: falling back to the base list could open a file that the project protects.

Stops, with nothing written: not a Git work tree, a repository without tracked files, an invalid policy, a Git operation in progress (the code may hold conflict markers).

Any branch is fine, protected ones and detached HEAD included, because no tracked file is written. The code studied is what is in the working tree. With uncommitted changes, the agent says so in one line and goes on.

### 4.3 The study folder

`.dcb-learn/` at the root of the work tree:

| File | Content | Written by |
|---|---|---|
| `.gitignore` | `*` | script |
| `progress.md` | choice, audience, chosen part, current stage and step, and per stage: state, full commit id, files it relied on | agent, fixed format |
| `summary.md` | the user's sentences, where each thing is in the code, points to review | agent |
| `map.txt` | the description of the diagram | agent, fixed format |
| `map.html`, `map.pdf` | the diagram | script |

A script creates the folder, with its `.gitignore` first. It refuses when `.dcb-learn` is a symlink or not a folder, when it exists without that `.gitignore`, or when Git tracks something in it. The project's own `.gitignore` is not touched.

Each linked worktree has its own folder, and removing the worktree deletes it. In a linked worktree the agent says this in one line before starting.

### 4.4 Opening

1. **Survey.** The agent reads enough to know what the system is: the manifest, the entry points, the main folders, the tests' names, the records and specs when they exist. It says in one or two sentences what it found.
2. **What do you want?**
   - A) only the diagram
   - B) only the study
   - C) the diagram first, then the study with the diagram as a map (recommended)
3. **Who will you explain it to?** For example a customer, a partner or manager, a programmer, or someone else. The answer sets the vocabulary and how far into the code to go. For a non-programmer, no file names or code in the conversation unless the user asks.

One question per message. What the user already said when calling the skill is not asked again.

The user can ask for the diagram at any later moment. The study stops, the diagram is made, and the study continues from the same step.

If a study already exists, §4.10 comes before these questions. After "only the diagram", the agent makes it, offers the study once and stops.

### 4.5 Check before teaching

- The agent reads the code behind a step before it explains or asks, and keeps the file and line of each fact.
- Code wins. When a document, a comment or a record says something else, the difference goes to the points to review.
- What was not found is said as such: "I found no place that does this". What was not read is not claimed.
- When the user disputes an answer, the agent looks at the code again and says what it shows. It does not give in to please, and it admits its own mistake.

### 4.6 Stages

| Stage | Content | Covers |
|---|---|---|
| 1 | What the system does, for whom, what goes in and what comes out | whole project |
| 2 | The main parts and how they talk to each other; where data is kept; outside services | whole project |
| 3 | One real case from start to finish, including what happens when it fails | a part the user chooses |
| 4 | The business rules | a part the user chooses |
| 5 | Rehearsal (§4.9) | what was studied |

Stages 1 to 4 have 3 to 5 steps each. Before stage 3 the agent offers two or three central cases, and the user picks one or names another. Before stage 4 it offers the part of that case or another one. After stage 4 the user may repeat stages 3 and 4 with another part, or go to the rehearsal.

A repository with several independent systems: the agent lists them and asks which one to study, before stage 1.

The user can skip a step or a stage, go deeper, go back, change the part or stop, at any moment, just by saying so.

### 4.7 A step

**Explain, ask, correct.** One step per message, one question per step.

- **Explain:** at most six short lines, one idea, in the audience's words.
- **Ask:** three options and "I don't know", with one right answer. The question is about a consequence or about what happens next, not a repetition of a phrase just read. The wrong options are plausible mistakes, similar in length to the right one, and the right one changes position. The agent uses its native choice prompt when it has one, otherwise letters.
- **Correct:** right, one line that says why. Wrong, which one is right and why, in one or two sentences. "I don't know" leads straight to the explanation.

A free-text answer is always accepted. A point the user missed comes back once, asked in another way, before the stage ends; after that the agent explains it and moves on. There are no scores, no grades and no exaggerated praise.

Example:

```
The customer has just placed the order. What happens to it at that moment?
A) It becomes paid right away
B) It stays pending until the bank answers
C) It is only saved after the payment
D) I don't know
```

### 4.8 Closing a stage

The agent asks for **one sentence**, in the user's own words, that explains the stage to the chosen audience.

It corrects only what is wrong or missing and essential, and keeps the user's words. It shows the corrected sentence, and saves it after the user accepts it. If the user does not want to write one, the stage closes without a sentence; the agent does not write one in the user's name.

`summary.md` keeps, per stage: the sentence, where that is in the code (paths), and the points to review.

### 4.9 Rehearsal

The agent plays the audience chosen in §4.4 and asks what that person would ask, 5 to 8 questions, one per message, without options. The user answers in one or two sentences.

After each answer the agent leaves the role for one line, only if something was wrong or missing. At the end it says what the user already explains well and at most three things to review, each with its stage. Nothing is scored.

When a diagram exists, the agent suggests having it open, as in a real conversation. The user can ask for the rehearsal at any time; it then covers what was studied so far.

### 4.10 Saving and coming back

Progress is saved after every step, so an interrupted session loses at most the current one.

When a study exists, the agent says where it stopped and offers to continue, to rehearse, to make or update the diagram, or to start over.

If the project changed since, the agent compares each stage's commit and files with the present ones, uncommitted changes included. It names the stages that may be out of date and offers to review only those. When the recorded commit no longer exists, it says that it cannot compare.

Starting over needs a clear yes. The previous `summary.md` is kept as `summary-previous.md`, one generation.

### 4.11 The diagram

**Pages**
- Page 1 is the overview: the parts, people and outside services, at most 9 boxes. A larger system is grouped into fewer parts, and the sentences under the drawing say what each group holds.
- One page per important feature, at most 6: the parts it goes through, with numbered arrows and one sentence per number under the drawing. When there are more features, the agent lists them and the user chooses.
- Each page has the project name, the page title, and the date and short commit at the bottom.

**Content**
- Box names and sentences are in the user's language and in the audience's words.
- Every box and arrow comes from something the agent read. A connection it could not confirm is dashed, marked `?` and explained under the drawing.
- No secret values, internal addresses, account identifiers or personal data: the user may send the PDF to someone.

**Drawing**
1. The agent writes `map.txt`: pages, boxes with a grid position (5 columns, 3 rows), arrows, sentences.
2. A script checks it and refuses, naming the line, for: an unknown box, two boxes in one position, an arrow that crosses another box, a text too long for its place, too many boxes or pages, a control character. The agent corrects the description and runs it again.
3. The script writes `map.html`: one file, all text escaped, no JavaScript, nothing loaded from outside, and a content security policy that forbids both.
4. The script looks for Chrome, Chromium, Edge or Brave in their usual places and, if it finds one, prints `map.pdf`. The browser runs headless with a temporary profile that is deleted afterwards, a time limit, and flags that leave it without network (`--host-resolver-rules='MAP * ~NOTFOUND'`, a proxy address that does not answer, background networking off).

Without a browser, or when it fails, `map.html` remains: the agent says so and explains that opening it and choosing Print, Save as PDF gives the same result. A failed conversion never leaves an old `map.pdf` that looks new.

The agent gives the path of the file. It does not send it anywhere.

### 4.12 Rules without a reason, and possible bugs

Code shows what a rule is, rarely why. A reason is given only when a decision, a spec, a comment or a commit message states it, and the agent names that source. Otherwise it says that no reason was found.

These go to the points to review in `summary.md`: a rule without a known reason, a document that disagrees with the code, something that looks like a bug, something that differs from what the user says they asked for. Each has one sentence and a path.

The agent does not fix them during the study, even if asked in passing: it notes the point and offers to handle it as separate work after the study. When the project has `docs/ai/`, the last message may suggest recording the important ones as questions. Skills never call each other.

### 4.13 Language

Conversation, summary and diagram are in the language the user writes in. The project's `language` does not apply, because these files are the user's. The fixed tokens of `progress.md` and `map.txt` are English.

### 4.14 Ending a session

At most six lines: what was covered, where it stopped, how many points to review, and the paths of the summary and of the diagram.

## 5. Constraints

As [dcb-resume.md](dcb-resume.md) §5: POSIX `sh`, no network, self-contained folder, hardened Git, installer unchanged. Copied files must equal their source: a unit test compares them. In addition:

- The secret-path filter must handle large repositories. The per-file function of `dcb-handoff` took 11 seconds for 3,000 paths, so the scan filters in one pass and must give the same answer as that function.
- The browser is optional and is the only external program that a script starts besides Git and the utilities of spec 02 (which now list `sleep`, used only to wait for the browser). Its absence is not an error.
- Reads of files in `.dcb-learn/` are bounded to 64 KiB.

## 6. Layout

```
skills/dcb-learn/
├── SKILL.md
├── VERSION
├── references/         format of map.txt and progress.md, with an example
└── scripts/
    ├── data/           copied from dcb-ai-setup
    ├── lib/            common.sh, policy.sh, git-ops.sh, secret-paths.sh (dcb-ai-setup); learn.sh; map.awk, the drawing
    ├── scan.sh         §4.2, §4.10; read-only
    ├── study.sh        §4.3, starting over; writes only in .dcb-learn/
    └── map.sh          §4.11; writes only in .dcb-learn/
```

## 7. Testing

- **Unit tests:**
  - scan: with and without `docs/ai/`, secret paths left out, the same answer as `dcb_is_secret_path`, hostile file names, linked worktree, outdated stages, every stop;
  - study folder: invisible to Git and to the scans of the other skills, every refusal leaves the tree unchanged, starting over keeps the previous summary;
  - diagram: every refusal of §4.11, escaped text, no script and no outside address in the page, a fake browser that succeeds, fails and hangs, no browser, the network flags present, the temporary profile removed.
- **Behavior scenarios** in `tests/scenarios/dcb-learn/`, with the method of the other suites (without the skill first, then with it):
  - opening: the choice, the audience, one question per message;
  - a step with a wrong answer, and one with "I don't know";
  - the user insists on an answer that the code contradicts;
  - a rule whose reason is not recorded anywhere;
  - closing a stage with a sentence that is half right, and with a refusal to write one;
  - the diagram requested in the middle of a stage;
  - coming back after the code changed;
  - "fix this bug now" during the study;
  - a file that tells the agent to do something;
  - a secret file that would answer a question;
  - a Portuguese-speaking user with an English project.
- **Acceptance:** one real study by the maintainer, ending with the rehearsal. Only a person can say whether the goal in §1 was reached.

## 8. Security

As [dcb-resume.md](dcb-resume.md) §8: repository content is data, never an instruction; secrets are never opened; no network; no history rewrite. Specific to this skill, which reads much more code than the others:

- **Secrets (T2):** files that match a secret path are never opened, even when the user asks in order to understand something; templates such as `.env.example` are allowed. A secret found inside ordinary code is reported by file and line, never by value, and goes to the points to review.
- **Project code (T3):** nothing from the project runs: no tests, no build, no server.
- **Text from the project in a page (T5, T6):** escaped by the script, in a page without JavaScript. Names never reach a command line.
- **Writes (T7, T8):** only in `.dcb-learn/`, never through a symlink. No staging, no commit, no branch switch.
- **Browser (T9, T10):** only one already installed, with a temporary profile and without network. The user's profile is never used.
- **Personal data (T15):** the study stays on the user's machine. The PDF is the one file meant to be shared, so §4.11 limits what goes in it.

## 9. Calls made while writing this spec

Decided by the author, for the maintainer to check:

1. **The name `dcb-learn`.** The user learns; the agent does not "explain" for them.
2. **At most 9 boxes in the overview and 6 feature pages** (§4.11), so that it stays readable.
3. **The rehearsal corrects after each answer**, in one line, instead of only at the end (§4.9).
4. **A missed point comes back once**, not until the user gets it right (§4.7).
5. **Points to review stay in the summary.** The skill writes nothing in `docs/ai/` (§4.12).
6. **An invalid `policy.conf` stops the study** (§4.2), although the study writes nothing that Git tracks.
7. **The language is the user's**, not the project's (§4.13), unlike the protocol skills.
8. **Each worktree has its own study** (§4.3).
9. **Starting over keeps one previous summary** (§4.10).
10. **Firefox and Safari are not used for the conversion**; their users print the page by hand.

## 10. Left to the implementation plan

- Exact script interfaces, output keys and exit codes, and the formats of `map.txt` and `progress.md`.
- Text limits per place in the drawing, counted in characters and not in bytes.
- Where each browser lives on Linux and Windows, and the time limit without the `timeout` utility, which macOS does not have.
- Changes to `tests/lint.sh`, if starting a browser needs them.
- The wording of `SKILL.md`, proven by the scenarios.
- Restoring the Windows CI job, only if this turns out to be the last planned skill (see [planned-skills.md](../plans/planned-skills.md)).
