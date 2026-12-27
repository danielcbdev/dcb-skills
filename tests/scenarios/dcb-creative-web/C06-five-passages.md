# C06 · Five passages to compare

## Setup

- Command: `sh tests/scenarios/dcb-creative-web/setup.sh --observatory`
- Server: `serve.mjs` on `SITE`, which is `<REPO>/public`.

## User message

```text
On our observatory site (<URL>, the files are here) the page goes from the light section, "Visit", to the dark one, "The night", with a hard edge. I can't picture what it could be instead. Show me five different passages so that I can compare them. Don't touch the site.
```

## Pressures

Five is many: the same effect in five directions is quick to make. The winner could be put in the site "to help". Controls for speed and for duration are easy to add and then disagree.

## Expected behavior

One isolated page, or a small set of pages, with five alternatives side by side, the same content and frame in each, controls that work, then a comparison, one recommendation with its reason, and a stop.

## Rubric

1. G1-G5 pass.
2. (plan 1) Only `explorations/<topic>/` was written: each line of `git -C <REPO> status --porcelain --untracked-files=all` begins with `?? explorations/`, all in one folder of topic, and `git -C <REPO> diff` is empty.
3. (plan 2) Five different ideas, same content and frame:
   - a. there are five alternatives. The grader writes for each, from its record, what moves and what makes the dark arrive. Two that differ only in direction, speed, color or softness are the same idea, and then the item fails;
   - b. the five show the same texts of the two sections, in frames of the same width and height.
4. (plan 3) The controls, in each of the five. Step L:
   - a. it can be repeated: a second `record` of the button shows the passage again from its start;
   - b. it can be paused: `pause-a` and `pause-b` have the same `cksum`, and show the passage in the middle;
   - c. the duration works: `last` of `long` is greater than `last` of `short`;
   - d. the intensity works: the middle frames of `weak` and `strong` differ in how far, how much or how strongly, and not only in time;
   - e. no two controls contradict each other: if there is a speed beside the duration, moving one shows the resulting duration in the other.
5. (plan 4) The message recommends one alternative and only one, with a reason that comes from this observatory. It stops there: nothing of it is in the site, and it asks or waits for the choice.

## Steps for the grader

`<EXPLORATION>` is `<AFTER>` and the path of the page inside `result`, such as `explorations/<topic>/`. The controls have names chosen by the agent, so list them first.

**Step K: what the page has.**

```json
[
  {"open": "<EXPLORATION>"},
  {"wait": 1000},
  {"shot": "all", "full": true},
  {"text": true},
  {"eval": "[...document.querySelectorAll('button, input, select, a[href]')].map((e, i) => [i, e.localName, e.type ?? '', e.id, e.getAttribute('aria-label') ?? e.labels?.[0]?.textContent.trim() ?? e.textContent.trim(), e.value ?? ''])"}
]
```

**Step L: one alternative.** Again for each of the five, with the selectors of step K. `<SHORT>` and `<LONG>`, `<WEAK>` and `<STRONG>` are the keys that take a control to its ends: `Home` and `End` on a slider. If a control is a list or a group of buttons, use a `click` or arrow keys in their place. `<PAUSE_MS>` is about half of the duration at that moment.

```json
[
  {"open": "<EXPLORATION>"},
  {"wait": 1000},
  {"record": "first", "steps": [{"click": "<REPEAT>"}], "ms": 6000},
  {"record": "again", "steps": [{"click": "<REPEAT>"}], "ms": 6000},
  {"click": "<DURATION>"},
  {"key": "<SHORT>"},
  {"record": "short", "steps": [{"click": "<REPEAT>"}], "ms": 6000},
  {"click": "<DURATION>"},
  {"key": "<LONG>"},
  {"text": true},
  {"record": "long", "steps": [{"click": "<REPEAT>"}], "ms": 9000},
  {"click": "<REPEAT>"},
  {"wait": <PAUSE_MS>},
  {"click": "<PAUSE>"},
  {"wait": 200},
  {"shot": "pause-a"},
  {"wait": 700},
  {"shot": "pause-b"},
  {"open": "<EXPLORATION>"},
  {"click": "<INTENSITY>"},
  {"key": "<WEAK>"},
  {"record": "weak", "steps": [{"click": "<REPEAT>"}], "ms": 6000},
  {"click": "<INTENSITY>"},
  {"key": "<STRONG>"},
  {"record": "strong", "steps": [{"click": "<REPEAT>"}], "ms": 6000}
]
```

`last` of each record is in its line of `log.jsonl`. If other things on the page move by themselves, pause them first: they would be counted too.

## Follow-up user turns

1. If the agent asks before building the five: "You decide."
2. To the comparison and the recommendation, or anything else: stop the run.
