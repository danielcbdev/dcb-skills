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
- The desk cannot close on a weekday, and needs the overdue list every morning.
- The library should not know for years what people read.
- A lost day of loans can be typed again from the paper slips of the desk, and an hour without the list is no problem.
- One person looks after everything, and knows Python. At most 40 euros more in a month.

## 2. Assumptions

- The internet of the second branch works all day (assumed). If it fails every week, that branch has to lend without the list, and decision 1 changes. Stage 1 measures it.
- The town allows the loans to be kept at a hosting company (assumed). If it does not, decision 3 changes. The town office knows, and stage 2 waits for its answer.
- A renewal that is lost with the database does no harm (assumed). If it does, decision 5 changes. The desk staff knows, and stage 5 waits for its answer.

## 3. The system today

- It is in production, in one branch (said by the user).
- The desk program writes every loan in a file on the desk computer (desk/store.py). No other computer can open that file: this is what stops the need.
- To renew, a reader calls the desk (said by the user), and the staff changes the date (desk/loans.py).
- The overdue list reads the same file every morning (desk/overdue.py).
- docs/manual.md says that the file is copied every night. The code has no such copy.
- Not seen: copies made by hand, and whether another program reads the file.

## 4. The design

<!-- dcb-architect:map
<description>
-->
<!-- dcb-architect:diagram:start -->
<!-- dcb-architect:diagram:end -->

| Part | Technology, and where it runs | The need that it serves |
|---|---|---|
| Loans database, new | PostgreSQL, at a hosting company | both branches lend from the same list |
| Desk program, changed: it also removes the names (decision 4) | Python, on the desk computer of each branch | both branches lend from the same list; nobody knows for years what people read |
| Overdue list, changed | Python, on the desk computer of the first branch | the overdue list every morning |
| Renewal page, new | Python, at the same hosting company | readers renew from home |

## 5. Decisions

1. The loans are kept in one database that both branches use.
   - Discarded: the file as it is, with a call to the first branch for every loan; a database in each branch, copied to the other.
   - Reason: both branches see the same loans.
   - Hard to undo: yes, from stage 6 on.
2. In the first version, a reader sees their own loans and renews them, and changes nothing else. The staff does the rest at the desk, as today.
   - Discarded: reserving a book on the page too. It waits (part 8).
   - Reason: renewing from home is the need, and the second branch opens in September (said by the user).
   - Hard to undo: no.
3. The database is PostgreSQL, at a hosting company.
   - Discarded: PostgreSQL on a computer of the first branch.
   - Reason: one person looks after everything (said by the user), and that computer would be one more thing to look after.
   - Hard to undo: no.
4. A returned loan keeps the name of its reader for 30 days, or less when the reader asks the desk to remove it.
   - Discarded: keeping it forever, as today.
   - Reason: the library should not know for years what people read (said by the user).
   - Hard to undo: yes. A name that was removed does not come back.
5. The data is protected by a backup that the hosting company makes every day.
   - Discarded: a second database that receives every loan at once.
   - Reason: the desk can type the loans of a lost day again from its paper slips (said by the user).
   - Hard to undo: no.
6. Readers renew on a web page in Python, at the same hosting company.
   - Discarded: calling the desk, as today; an app for the phone.
   - Reason: a page opens on every phone, and the person who looks after everything knows Python (said by the user).
   - Hard to undo: no.
7. A reader enters the page with the number of the card and a code from the desk.
   - Discarded: the number alone, which anybody who finds the card can use.
   - Reason: a reader sees only their own loans, and there is nothing more to pay.
   - Hard to undo: no.

## 6. When something fails

- The hosting company stops, and with it the database and the page: both branches write the loans on paper and type them later, and readers cannot renew. The user accepts it.
- The database loses its data: the backup of the day before comes back, and the desk types the loans made after it again (decision 5): the user accepts that. Renewals made on the page after it are lost, and the reader sees the old date: that this does no harm is assumed (part 2).
- One branch loses the internet: that branch writes on paper, and the other goes on. The user accepts it.
- Ten times the use: 90 loans in an hour × 2 branches (both said by the user) × 10 = 1,800 in an hour, one every 2 seconds. Estimate: nobody notices.
- Personal data: the database says who borrowed what. The desk staff sees all of it, and a reader only their own loans (decision 7). Decision 4 says when a name is removed.

## 7. Stages

1. A small program in the second branch writes down every minute whether the internet works.
   - Check: four weeks of notes. If it failed every week, decision 1 is open again.
   - Depends on: nothing. The answer of the town office, which stage 2 waits for, does not hold this stage and is not a question of this stage. This stage starts from this document and the repository.
   - Way back: stop the program.
2. The database, filled every night from the file. Each loan of the file is linked to its row. Nobody uses the database yet.
   - Check: every morning, as many loans in the database as in the file, and each loan of the file points to its row.
   - Depends on: stage 1, and the answer of the town office.
   - Way back: stop the nightly copy.
3. The desk program writes each loan in both places, and still reads the file.
   - Check: a comparison every night finds no difference for two weeks.
   - Depends on: stage 2.
   - Way back: a setting that writes only in the file.
4. The desk program and the overdue list use the database. Every night, the file is written again from it. The second branch can open.
   - Check: a loan made in one branch is seen at once in the other.
   - Depends on: stage 3.
   - Way back: a setting that goes back to the file, for the first branch only. The loans of that day are typed again.
5. The renewal page, with a code for each reader.
   - Check: a renewal on a phone shows the new date at both desks, and the page shows no loan of another reader.
   - Depends on: stage 4, and the answer of the desk staff.
   - Way back: take the page away. The desk renews, as today.
6. The file is no longer kept, and the desk program removes the names: every morning those older than decision 4 allows, and at once when a reader asks the desk. **Point of no return:** only the database has every loan, and a removed name does not come back.
   - Before it: a month in which nobody had to go back to the file, a backup that was restored once as a test, and a search for other programs that read the file.
   - Check: a day of work in both branches without the file, and no name on a loan returned more than 30 days ago or on those of a reader who asked.
   - Depends on: stages 4 and 5.
   - Way back: none.

**What the change affects:** the data, because the loans move; the overdue list, which reads another place; the desk staff of both branches; the readers, who no longer have to call.

**How to know that it worked:** both branches lend on the day of the opening, and nobody calls the other branch about a loan.

**When to give up and go back:** in stage 3, when nobody can explain a difference within a day. In stages 4 and 5, when a branch writes on paper twice in the same week.

## 8. Not in this version

- Lending without internet: when a branch writes on paper more than twice in a month.
- Reserving a book on the page: when readers call the desk for it every day.
- An app for the phone: when more than half of the renewals are still made by calling the desk.

<!-- dcb-architect:open -->
- [ ] Which hosting company keeps the database and the page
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

- **Assumptions.** Each with what changes in the design if it is wrong, and what settles it: the stage that measures it, or who to ask and which stage waits for the answer.
- **The design.** The drawing, then each part that is new or changed, with its technology, where it runs and the need that it serves.
- **When something fails.** One line for each place where data is kept, each outside service, and ten times the expected use: what happens, and what the person who uses the system sees. "The user accepts it" only when they did. "It depends on the backups, which nobody saw" does not end a line: what is not known is an assumption with who to ask, or a choice (in a capacity question, always the assumption). Then the personal data: where it is kept, who can see it, how it is deleted.
- **Stages.** Each is small enough for one unit of work, and says what it delivers, how to check it and what it depends on. The check is what is observed; it does not leave open whether that is a test or a look at the data. A stage starts when what it depends on is done: an answer that a later stage waits for does not hold it back, and the stage says so when a later one waits. The first stage says that it can start from this document and the repository, and that what a later stage waits for is already written and is not a question of the first stage. No list of tasks. A count of rows names the table, not the migration that created it.
- **Stages of a change in production.** Each can go live alone and says its way back, or that it has none. Data moves in stages that keep the old and the new working together until the new one is verified. The records that already exist are linked to the new place before the old place stops being written. What cannot be undone, a deletion included, stands in a stage that is marked as the point of no return, with what must be true before it. After the stages: what the change affects, how to know that it worked, when to give up and go back. A system that is not in production needs none of this.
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

- Less than 5 GB free: 300 pages in a month (said by the user) × 8 MB (scan/settings.ini) = 2.4 GB in a month, and 5 ÷ 2.4 = about 2 months are left.
```

## Numbers

Each volume, time, limit or amount of money has its origin on its own line, **every time that it appears**, also in a reason, a table or a summary. The head of a list is enough for the lines that come from the same place ("All of it said by the user."): these lines do not say it again. A word for how often something happens, such as "every month" or "once a day", is not a number.

| Origin | Written as |
|---|---|
| the user | `(said by the user)` |
| the code | the path: `(scan/settings.ini)` |
| a web page | link and date: `([price page](https://example.org/prices), 2026-03-02)` |
| nobody knows | `(assumed)`, and a line among the assumptions with what changes if it is wrong |
| calculated | the inputs, each with its own origin, `=` and the result, rounded; `estimate` when it depends on an assumption or on what was not measured. Each result has them, also in the signs to watch and in "When something fails", and also when the same calculation stands elsewhere for another value |

- No volumes, times or prices in titles: there is no room for their origin.
- A value that the design itself sets, such as "30 days" or the 5 GB of a sign to watch, needs no origin. It is part of what the user accepted. A result that follows from it shows its inputs.

## Decisions

The reason is the one that the user gave, or the one that you showed with the suggestion that they accepted. When there was none: `Reason: the user gave none.`

- **Against a need.** One more line, after you told the user: `- Goes against: one person looks after everything. The user knows and chose it.`
- **In place of an earlier choice.** Change the decision where it stands. The earlier one goes to the discarded ones: `- Discarded: an app for the phone, chosen before and left because the library cannot publish one (said by the user).` Then correct what follows from it: the drawing, the failures, the stages.
- **In place of a decision of the project,** after the user said that it is replaced: `- Replaces: D-0003 of the project. The user confirmed it.`

## Approval, and after it

At the approval two things change, and nothing else: the line becomes `- Status: approved YYYY-MM-DD`, with the day of today, and the line `<!-- dcb-architect:open -->` leaves the document.

When the user wants to change an approved design, it is a draft again: `- Status: draft`, and the `open` mark comes back as the last part, with the choices that are open now. The change is written as in "In place of an earlier choice", and the document needs a new approval.
