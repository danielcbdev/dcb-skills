# The design document

The user approves this document, and another agent builds from it. So it is short, at most 2,000 words without the description and the drawing, and complete: somebody who has only this file and the repository can start the first stage without asking what the design already decided.

The fixed lines are English. Everything else is in the language of the document, titles and the words of the user included. Write roles, never names of people or customers. No secret values, internal addresses or account identifiers. The whole file has at most 64 KiB.

## A whole document

A change, with one choice still open. `<description>` stands for the lines of [diagram.md](diagram.md).

```
# One list of loans for two branches

<!-- dcb-architect:design -->
- Status: draft
- Use: change
- Date: 2026-03-02
- Read at: <full commit id>

## 1. The need

All of it said by the user.

- In September a second branch opens, and both branches lend from the same list of loans.
- Readers renew a loan from home, at any hour.
- Today: 90 loans in the busiest hour. The second branch brings as many again.
- The desk cannot close on a weekday.
- One person looks after everything, and knows Python. At most 40 euros more in a month.

## 2. Assumptions

- The internet of the second branch works all day (assumed). If it fails every week, that branch has to lend without the list, and decision 1 changes.

## 3. The system today

- The desk program writes every loan in a file on the computer of the desk (desk/store.py). No other computer can open that file: this is what stops the need.
- The overdue list reads the same file every morning (desk/overdue.py).
- docs/manual.md says that the file is copied every night. The code has no such copy.
- Not seen: copies made by hand, and whether another program reads the file.

## 4. The design

<!-- dcb-architect:map
<description>
-->
<!-- dcb-architect:diagram:start -->
<!-- dcb-architect:diagram:end -->

| Part | The need that it serves |
|---|---|
| Loans database: PostgreSQL, at a hosting company | both branches lend from the same list |
| Renewal page: Python, in the same repository as the desk program | readers renew from home |

## 5. Decisions

1. The loans are kept in one PostgreSQL database that both branches use, at a hosting company that makes a backup every day.
   - Discarded: the file as it is, with a call to the first branch for every loan; a database in each branch.
   - Reason: both branches see the same loans. 90 loans in an hour (said by the user) × 2 branches = 180, which is little for one database.
   - Hard to undo: yes, from stage 5 on.
2. Readers renew on a web page, written in Python in the repository of the desk program.
   - Discarded: calling the desk, as today; an app for the phone.
   - Reason: a page opens on every phone, and one person, who knows Python, looks after everything (said by the user).
   - Hard to undo: no.
3. A returned loan keeps the name of its reader for 30 days, or less when the reader asks the desk to remove it.
   - Discarded: keeping it forever, as today.
   - Reason: the library should not know for years what people read (said by the user).
   - Hard to undo: yes. A name that was removed does not come back.

## 6. When something fails

- The database stops: both branches write the loans on paper and type them later, and readers see "try again later". The user accepts it.
- The database loses its data: the backup of the day before comes back, and the loans made after it are lost. The user accepts it.
- One branch loses the internet: that branch writes on paper, and the other goes on. The user accepts it.
- Ten times the use: 10 × 90 loans in an hour (said by the user) × 2 branches = 1,800, one every 2 seconds. Estimate: nobody notices.
- Personal data: the database says who borrowed what. The desk staff sees all of it, and a reader sees only their own loans. Decision 3 says when the name leaves a loan.

## 7. Stages

1. The database, filled every night from the file. Nobody uses it yet.
   - Check: every morning, as many loans in the database as in the file.
   - Depends on: nothing.
   - Way back: stop the nightly copy.
2. The desk program writes each loan in both places, and still reads the file.
   - Check: a comparison every night finds no difference for two weeks.
   - Depends on: stage 1.
   - Way back: a setting that writes only in the file.
3. The desk program and the overdue list use the database. Every night, the file is written again from it. The second branch can open.
   - Check: a loan made in one branch is seen at once in the other.
   - Depends on: stage 2.
   - Way back: a setting that goes back to the file, for the first branch only. The loans of that day are typed again.
4. The renewal page.
   - Check: a renewal on a phone shows the new date at both desks.
   - Depends on: stage 3.
   - Way back: take the page away. The desk renews, as today.
5. The file is no longer kept. **Point of no return:** from here on, only the database has every loan.
   - Before it: a month in which nobody had to go back to the file, and a backup of the database that was restored once as a test.
   - Check: a day of work in both branches with the file moved away.
   - Depends on: stages 3 and 4.
   - Way back: none.

**What the change affects:** the data, because the loans move; the overdue list, which reads another place; the desk staff of both branches. No other company or program.

**How to know that it worked:** both branches lend on the day of the opening, and nobody calls the other branch about a loan.

**When to give up and go back:** in stage 2, when nobody can explain a difference within a day. In stages 3 and 4, when a branch writes on paper twice in the same week.

## 8. Not in this version

- Lending without internet: when a branch writes on paper more than twice in a month.
- An app for the phone: when more than half of the renewals are still made by calling the desk.

<!-- dcb-architect:open -->
- [ ] Which hosting company keeps the database
```

## The fixed lines

`draft.sh` writes them. `draw.sh` refuses the document when a mark is missing, repeated or out of order, or when the title or a line of the head is not as here. Only the `open` mark may be missing, and a byte order mark before the title is fine: leave it there.

- The first line of the file is the title. Change `# Design` to what this design does.
- The `design` mark stays in the first 12 lines, with its four lines right below it, in this order.
- `Date` and `Read at` are the day and the commit (`head=` of the scan, or `none`) at which the cited code was read. Change both together, only after you checked the cited files again.
- The parts before the design go between the head and the `map` comment. The parts after it go between `diagram:end` and the `open` mark. Only `draw.sh` writes between the two `diagram` marks.
- Each mark is alone on its line. The `open` mark is the last one, with one line `- [ ] <choice>` right below it for each choice that is still open. A heading there would hide them from the scan. What is already known about an open choice stays on its line, such as a price with its link and date.
- Write a path as Git names it, `desk/store.py`: the scan looks for these paths to tell which files changed.

## The parts

Leave out a part that the use does not have, and number the others in order. While the design grows, write a part when you have something for it: no empty heading, no "to be decided".

| Part | New | Change | Capacity |
|---|---|---|---|
| The need, in numbers | yes | yes | the question |
| Assumptions, and what changes if they are wrong | yes | yes | yes |
| The system today, and what could not be seen | no | yes | yes |
| The design | yes | today and after | what breaks first, and at what volume |
| Decisions | yes | yes | when there are any |
| When something fails | yes | yes | yes |
| Stages | yes | with the way back | only when the limit is near |
| Not in this version, and the sign that it is time | yes | yes | the signs to watch |

- **The design.** The drawing, then each part with its technology, where it runs and the need that it serves. A part that serves no need leaves the design.
- **When something fails.** One line for each place where data is kept, each outside service, and ten times the expected use: what happens, and what the person who uses the system sees. "The user accepts it" only when they did. Then the personal data: where it is kept, who can see it, how it is deleted.
- **Stages.** Each is small enough for one unit of work, and says what it delivers, how to check it and what it depends on. No list of tasks.
- **Stages of a change in production.** Each can go live alone and says its way back, or that it has none. Data moves in stages that keep the old and the new working together until the new one is verified. Mark the point of no return, with what must be true before it. After the stages: what the change affects, how to know that it worked, when to give up and go back. A system that is not in production needs none of this.
- **Not in this version.** Each line has a sign that somebody can see or measure.

**New.** The first stage is a thin slice that works from end to end and goes through the riskiest part:

```
1. One real book is lent and returned on the phone of the desk, with the real database at the hosting company. No search and no overdue list yet.
   - Check: the loan is still there after the program was started again.
   - Depends on: nothing.
```

**Capacity.** The answer has its calculation, what the user expects, and the signs to watch:

```
## 4. What breaks first

The disk of the scanned newspapers is full in about 5 months (estimate).

- A page takes 8 MB (scan/settings.ini), and 300 pages come in a month (said by the user): 300 × 8 MB = 2,400 MB, about 2.4 GB in a month.
- 12 GB are free (said by the user): 12 ÷ 2.4 = 5 months. The number of pages weighs most.
- The user expects to go on scanning for three years (said by the user), so the limit is near.

## 8. The signs to watch

- Less than 5 GB free: two months are left.
```

## Numbers

Each volume, time, limit or amount of money has its origin on its own line, **every time that it appears**, also in a reason, a table or a summary. A list where all come from the same place may say it once, right above it.

| Origin | Written as |
|---|---|
| the user | `(said by the user)` |
| the code | the path: `(scan/settings.ini)` |
| a web page | link and date: `([price page](https://example.org/prices), 2026-03-02)` |
| nobody knows | `(assumed)`, and a line among the assumptions with what changes if it is wrong |
| calculated | the inputs, each with its own origin, `=` and the result, rounded; `estimate` when it depends on an assumption or on what was not measured |

- A price, limit or version that was not looked up says "confirm before buying", also when you give no number.
- No volumes, times or prices in titles or in the drawing: there is no room for their origin.
- A value that the design itself sets, such as "30 days" or a sign to watch, needs no origin. It is part of a decision that the user accepted.

## Decisions

The reason is the one that the user gave, or the one that you showed with the suggestion that they accepted. When there was none: `Reason: the user gave none.`

- **Against a need.** One more line: `- Goes against: one person looks after everything. The user knows and chose it.`
- **In place of an earlier choice.** Change the decision where it stands. The earlier one goes to the discarded ones: `- Discarded: an app for the phone, chosen before and left because the library cannot publish one (said by the user).` Then correct what follows from it: the drawing, the failures, the stages.
- **In place of a decision of the project,** after the user said that it is replaced: `- Replaces: D-0003 of the project. The user confirmed it.`

## Approval, and after it

At the approval two things change, and nothing else: the line becomes `- Status: approved YYYY-MM-DD`, with the day of today, and the line `<!-- dcb-architect:open -->` leaves the document.

When the user wants to change an approved design, it is a draft again: `- Status: draft`, and the `open` mark comes back as the last part, with the choices that are open now. The change is written as in "In place of an earlier choice", and the document needs a new approval.
