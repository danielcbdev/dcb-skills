# The drawing of a design

You write a description, and `draw.sh` makes the drawings from it: the Mermaid text in the document and, when the user asks, a PDF. Never write or correct Mermaid by hand.

The description stands in the document, between the line `<!-- dcb-architect:map` and the line `-->`. Its fixed words are English, and its names and sentences are in the language of the document. Draw only what the code shows or the user accepted. A box of today uses the name that the code gives. A product that only the user named is not the name of today. No number that needs an origin, such as a volume, a duration or a price: there is no room for it. "Every morning" is not one. No secret values, internal addresses, account identifiers or personal data.

## Without marks: a new design, or a system as it is

```
title | Riverside Library

overview | How the library lends today
box | staff | person | 1 | 1 | Desk staff
box | desk | part | 2 | 1 | Desk program | one computer
box | file | data | 3 | 1 | Loans file | on the desk computer
box | copy | outside | 4 | 1 | Nightly copy
box | reader | person | 1 | 2 | Reader
box | list | part | 3 | 2 | Overdue list | printed every morning
arrow | staff | desk | lends a book
arrow | reader | staff | calls to renew
arrow | desk | file | writes the loan
arrow | list | file | reads the loans
arrow | file | copy | copied at night | unsure | docs/manual.md says so, but the code has no such copy.
note | No other computer can open the loans file.

feature | A reader renews a book
box | reader | person | 1 | 1 | Reader
box | staff | person | 2 | 1 | Desk staff
box | desk | part | 3 | 1 | Desk program
box | file | data | 4 | 1 | Loans file
step | reader | staff | The reader calls the desk and names the book.
step | staff | desk | The staff looks for the loan.
step | desk | desk | The program looks whether another reader waits for that book.
step | desk | file | Nobody waits: it writes the new date.
```

## With marks: a change to a system that exists

With marks, the overview becomes two drawings: *today*, without what is new, and *after*, without what is removed. The flows show how it works after the change.

```
title | Riverside Library

overview | One list of loans
words | Today | After the change | new | changed | removed
mark-box | desk | changed | one computer
mark-box | list | changed
mark-box | file | removed
mark-box | db | new
mark-box | page | new
mark-arrow | reader | staff | removed
mark-arrow | desk | file | removed
mark-arrow | list | file | removed
mark-arrow | desk | db | new
mark-arrow | list | db | new
mark-arrow | page | db | new
mark-arrow | reader | page | new
box | staff | person | 1 | 1 | Desk staff
box | desk | part | 2 | 1 | Desk program | one in each branch
box | file | data | 3 | 1 | Loans file | on the desk computer
box | db | data | 3 | 1 | Loans database | used by both branches
box | reader | person | 1 | 2 | Reader
box | page | part | 2 | 2 | Renewal page
box | list | part | 3 | 2 | Overdue list | printed every morning
arrow | staff | desk | lends a book
arrow | reader | staff | calls to renew
arrow | desk | file | writes the loan
arrow | list | file | reads the loans
arrow | desk | db | writes the loan
arrow | list | db | reads the loans
arrow | reader | page | renews a loan
arrow | page | db | changes the date
note | Both branches see a loan as soon as it is written.

feature | A reader renews a book
box | reader | person | 1 | 1 | Reader
box | page | part | 2 | 1 | Renewal page
box | db | data | 3 | 1 | Loans database
step | reader | page | The reader enters with the card number and the code, and picks a book.
step | page | db | The page looks whether another reader waits for that book.
step | page | db | Nobody waits: it writes the new date.
step | page | reader | It shows the new date.
```

- The marks stand between the `overview` line and its first `box`, and `words` comes first. The overview without a mark has no `words`.
- `words` holds the two titles and the three mark words, in the language of the document.
- With `changed` you may add the text of today: the note of the box, or the label of the arrow. The `box` and `arrow` lines hold the text of after. `new` and `removed` take no text.
- An arrow that touches a `new` or `removed` box needs a line with the same mark.
- A `new` box and a `removed` one may have the same place. No other two boxes may.
- The `note` sentences appear only under *after*. Each of the two drawings needs at least one box.

## Items

One item per line, fields separated by `|`. Blank lines and lines that start with `#` are skipped. No text may hold `|`, `-->` or `--!>`.

| Item | Fields |
|---|---|
| `title` | name of the system; first line, once |
| `overview` | page title; exactly one, before the features |
| `words` | title of today, title of after, and the words for new, changed and removed |
| `mark-box` | box id, mark, note of today (optional, only with `changed`) |
| `mark-arrow` | from, to, mark, label of today (optional, only with `changed`) |
| `feature` | page title; up to 6 |
| `box` | id, kind, column 1-5, row 1-3, name, note (optional) |
| `arrow` | from, to, label; then `unsure` and the reason, when not confirmed. Overview only |
| `step` | from, to, sentence; then `unsure` and the reason. Feature only, numbered in order. From a box to itself: it happens inside |
| `note` | a sentence under the drawing. Overview only |

Kinds: `part` is code of this project, `data` is where it keeps things, `person` uses it or works with it, and `outside` is anything whose code is not in this project.

## Limits

In characters. Chinese, Japanese, Korean and emoji count as two.

| Text | Limit |
|---|---|
| title, page title | 60; with marks, the page title, ` · ` and the title of today or after count together |
| title of today, title of after | 20 each |
| word for new, changed, removed | 10 each |
| box name | 2 lines of 15, broken at spaces |
| box note | 2 lines of 24 |
| arrow label | 2 lines of 14; the ` ?` of an unsure one counts |
| sentence | 130; with the reason of an unsure step, 125 together |
| reason of an unsure arrow | 75 |
| id | 20 of `a-z`, `0-9`, `-`; unique in its page |

Each page has at most 9 boxes. An overview has at most 14 arrows and 10 sentences, the reasons of the unsure arrows included, and a feature at most 10 steps. *Today* and *after* are two pages, each with its own count.

## Placing the boxes

- Put the main flow from left to right in row 1, and what each part uses right below it, in row 2.
- An arrow is a straight line and must not cross a third box. Two boxes in the same row with one between them cannot be joined: move one of them to another row.
- Two arrows between the same boxes, one in each direction, are fine. Two in the same direction are one arrow: join the texts.
- The place matters only for the PDF, but a description that cannot be placed is refused for both.

## Commands

- `sh <skill-dir>/scripts/draw.sh ROOT PATH` checks the description and replaces only what is between the `diagram` marks: `draw=done`, `pages=`, `mermaid=updated` or `same`.
- `sh <skill-dir>/scripts/draw.sh ROOT PATH --pdf` leaves the document alone and writes `.dcb-architect/map.html` and `map.pdf`: `draw=done`, `pages=`, `html=`, `pdf=`, `pdf_reason=`.

`draw=refused` with `problem.<i>=line <n>: <text>`: nothing was written. Line 1 is the one right after `<!-- dcb-architect:map`. Correct those lines and run it again. A box that is crossed, or a label without room, needs another place or fewer words. At most 20 problems are shown at a time. The other refusals have a `reason=`: `SKILL.md` says what to do for each.
