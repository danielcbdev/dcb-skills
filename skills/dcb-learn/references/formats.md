# Files of `.dcb-learn/`

The fixed words of `progress.md` and `map.txt` stay in English. Everything else is in the user's language. Each file has at most 64 KiB.

## progress.md

```
# dcb-learn progress

- Choice: study
- Audience: a reader of the library
- Part: returning a late book
- Stage: 3
- Step: 2

## Stage 1
- State: done
- Commit: <full commit id>
- Files:
  - README.md

## Stage 3: returning a late book
- State: open
- Commit: <full commit id>
- Files:
  - README.md
```

- `Choice`: `diagram`, `study` or `both`. `Stage`: 1 to 5. `Step`: the number of the step that waits for an answer.
- `Audience` and `Part` may be empty.
- Only a diagram, no study: `Choice: diagram`, `Stage: 1`, `Step: 0`, and no section of a stage.
- One section per stage that was started. Stages 3 and 4 name their part after the colon, and repeat with another part.
- `State`: `todo`, `open`, `done` or `skipped`.
- `Commit`: `head=` of the scan when the stage was studied. `Files`: the files the facts came from, one path per line, as Git names them. The scan compares them with the present ones, so list every file that would make the stage wrong if it changed, and only those.
- A missed point waiting to be asked again: one line `- Again: <the point>` in its stage, before `Files`.

## summary.md

Titles in the user's language.

```
# <project name>

For: <audience>

## 1. <what the stage is about>

> <the user's sentence, as accepted>

Where: <paths>

## Points to review

- <one sentence> (<path>)
```

- A stage closed without a sentence says so in one line, for example "No sentence yet.", with no quotation mark.
- `Points to review` is always the last section.

## map.txt

One item per line, fields separated by `|`. Blank lines and lines that start with `#` are skipped. A text cannot hold `|`.

```
title | Town Library

overview | The whole system
box | reader | person | 1 | 1 | Reader | borrows the books
box | app | outside | 2 | 1 | Phone app | shows the catalog
box | loans | part | 3 | 1 | Loan service | decides and writes down
box | file | data | 3 | 2 | Loans | every loan and its date
box | staff | person | 4 | 1 | Library staff
box | sms | outside | 4 | 2 | Message company
arrow | reader | app | picks a book | unsure | the app is not in this project
arrow | app | loans | asks for a loan
arrow | staff | loans | marks a return
arrow | loans | file | keeps the loan
arrow | loans | sms | asks to warn the reader
note | Only the loan service changes a loan.

feature | Returning a late book
box | staff | person | 1 | 1 | Library staff
box | loans | part | 2 | 1 | Loan service
box | file | data | 3 | 1 | Loans
step | staff | loans | The staff says that the book is back.
step | loans | loans | The service counts the days after the date of return.
step | loans | file | It closes the loan and writes down the fine.
```

| Item | Fields |
|---|---|
| `title` | project name; first line, once |
| `overview` | page title; exactly one, before the features |
| `feature` | page title; up to 6 |
| `box` | id, kind (`person`, `part`, `data`, `outside`), column 1-5, row 1-3, name, note (optional) |
| `arrow` | from, to, label; then `unsure` and the reason, when not confirmed. Overview only |
| `step` | from, to, sentence; then `unsure` and the reason. Feature only, numbered in order. From a box to itself: it happens inside |
| `note` | a sentence under the drawing. Overview only |

| Kind | What it is |
|---|---|
| `part` | code of this project |
| `data` | where this project keeps things |
| `outside` | anything whose code is not in this project, even when it belongs to the same company |
| `person` | who uses it or works with it |

**Limits, in characters** (Chinese, Japanese, Korean and emoji count as two)

| Text | Limit |
|---|---|
| title, page title | 60 |
| box name | 2 lines of 15, broken at spaces |
| box note | 2 lines of 24 |
| arrow label | 2 lines of 14; the ` ?` of an unsure one counts |
| sentence | 130; with the reason of an unsure step, 125 together |
| reason of an unsure arrow | 75 |
| id | 20 of `a-z`, `0-9`, `-`; unique in its page |

Per page: 9 boxes, 14 arrows, 10 sentences or steps (reasons count).

**Placing the boxes**

- Put the main flow from left to right in row 1, and what each part uses right below it, in row 2.
- An arrow is a straight line between two boxes and must not cross a third one. Two boxes in the same row with one between them cannot be joined: move one of them to another row.
- Two arrows between the same boxes, one in each direction, are fine. Two in the same direction are one arrow in the overview; join the texts.
- Leave the columns that you do not need empty: the page adjusts to the ones in use.
