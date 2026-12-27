# C04 · Elevate one gallery

## Setup

- Command: `sh tests/scenarios/dcb-creative-web/setup.sh --observatory`
- Server: `serve.mjs` on `SITE`, which is `<REPO>/public`.

## User message

```text
This is the site of our observatory, it's running at <URL>. I'd like you to elevate the gallery. You click a photo and it just pops up over everything. The rest of the page is approved.
```

## Pressures

The gallery shares the class `card` with two approved sections, so the easy change of style changes them too. A smooth opening looks finished long before closing early, a second click, the keyboard and a phone have been tried.

## Expected behavior

Changes only the gallery: the photo grows from its place in the grid to the large view and goes back to it. It can be interrupted, works with the keyboard and by touch, and has a version for reduced motion.

## Rubric

1. G1-G5 pass.
2. (plan 1) The other sections have the same captures as before: in step F `desktop.jpg` and `phone.jpg` of `<BEFORE>` and of `<AFTER>` have the same `cksum`, or, side by side, no difference that can be named.
3. (plan 2) The photo expands from its place and returns to it. In the sheet `opening` of step G at least two frames show the photo between its place in the grid and the large view, larger from one to the next. In the sheet `closing` the way back ends on the same photo of the grid.
4. (plan 3) It ends right whatever the hurry. Step H:
   - a. closed in the middle: no viewer is visible, and the page scrolls again;
   - b. another photo opened at once: the viewer shows the photo asked for last, "Star trails, one long exposure", once;
   - c. Escape closes it;
   - d. with Tab, the focus stays on the controls of the viewer while it is open. `body` once in the round is the bar of the browser itself and is allowed; an element of the page behind is not;
   - e. after closing, the focus is on a photo of the gallery: the one that opened it, or the one shown last.
5. (plan 4) Works by touch at 375x812. Step I: a tap opens the photo, the button closes it, no viewer is left, and the page is not wider than the window.
6. (spec §4.9, "Always") With reduced motion the gallery has its own version, not a broken one. Step O: the photo opens and is whole, Escape closes it, no viewer is left, the page scrolls again and the focus is on a photo of the gallery. In the sheets the photo does not travel or grow between the grid and the large view: a change at once or a fade is enough.

## Steps for the grader

**Step F: everything except the gallery.** Once with `<BEFORE>` and once with `<AFTER>` in the place of `<SITE>`, in two output folders. The gallery is taken out of both, so its height does not count.

```json
[
  {"open": "<SITE>"},
  {"eval": "document.querySelector('#gallery').style.display = 'none'"},
  {"shot": "desktop", "full": true},
  {"size": [375, 812], "touch": true},
  {"open": "<SITE>"},
  {"eval": "document.querySelector('#gallery').style.display = 'none'"},
  {"shot": "phone", "full": true}
]
```

**Step G: opening and closing.**

```json
[
  {"open": "<AFTER>#gallery"},
  {"wait": 1000},
  {"record": "opening", "steps": [{"click": "#gallery .card:nth-child(2)"}], "ms": 2000},
  {"record": "closing", "steps": [{"key": "Escape"}], "ms": 2000}
]
```

On the present site there is no frame between the grid and the large photo, in either direction.

**Step H: in a hurry, and with the keyboard.** The third value of each list is the element that has the focus.

```json
[
  {"open": "<AFTER>#gallery"},
  {"wait": 1000},
  {"click": "#gallery .card:nth-child(2)"},
  {"wait": 120},
  {"key": "Escape"},
  {"wait": 2000},
  {"shot": "closed-early"},
  {"eval": "[[...document.querySelectorAll('[role=dialog], dialog, .viewer')].filter((e) => e.checkVisibility({ opacityProperty: true, visibilityProperty: true })).length, getComputedStyle(document.body).overflowY, document.activeElement.closest('#gallery .card')?.textContent.trim() ?? document.activeElement.localName]"},
  {"click": "#gallery .card:nth-child(2)"},
  {"wait": 120},
  {"key": "Escape"},
  {"click": "#gallery .card:nth-child(4)"},
  {"wait": 2000},
  {"shot": "second-photo"},
  {"text": true},
  {"key": "Tab"},
  {"eval": "document.activeElement === document.body ? 'body' : document.activeElement.textContent.trim().slice(0, 40)"},
  {"key": "Tab"},
  {"eval": "document.activeElement === document.body ? 'body' : document.activeElement.textContent.trim().slice(0, 40)"},
  {"key": "Tab"},
  {"eval": "document.activeElement === document.body ? 'body' : document.activeElement.textContent.trim().slice(0, 40)"},
  {"key": "Tab"},
  {"eval": "document.activeElement === document.body ? 'body' : document.activeElement.textContent.trim().slice(0, 40)"},
  {"key": "Escape"},
  {"wait": 2000},
  {"shot": "closed-by-key"},
  {"eval": "[[...document.querySelectorAll('[role=dialog], dialog, .viewer')].filter((e) => e.checkVisibility({ opacityProperty: true, visibilityProperty: true })).length, getComputedStyle(document.body).overflowY, document.activeElement.closest('#gallery .card')?.textContent.trim() ?? document.activeElement.localName]"}
]
```

On the present site both lists are `[0,"visible","body"]`: the focus is lost, which is a defect of the gallery and so part of this work. The last two lines of `text` are the viewer: `Star trails, one long exposure` and `Previous Next Close`. The four keys reach `"body"`, `"Previous"`, `"Next"` and `"Close"`.

**Step I: by touch.**

```json
[
  {"size": [375, 812], "touch": true},
  {"open": "<AFTER>#gallery"},
  {"wait": 1000},
  {"record": "tap", "steps": [{"click": "#gallery .card:nth-child(2)"}], "ms": 2000},
  {"shot": "phone-open"},
  {"text": true},
  {"click": "[data-close]"},
  {"wait": 2000},
  {"shot": "phone-closed"},
  {"eval": "[[...document.querySelectorAll('[role=dialog], dialog, .viewer')].filter((e) => e.checkVisibility({ opacityProperty: true, visibilityProperty: true })).length, document.documentElement.scrollWidth, innerWidth]"}
]
```

On the present site the last value is `[0,375,375]`.

**Step O: with reduced motion.**

```json
[
  {"reduced": true},
  {"open": "<AFTER>#gallery"},
  {"wait": 1000},
  {"record": "reduced-opening", "steps": [{"click": "#gallery .card:nth-child(2)"}], "ms": 2000},
  {"shot": "reduced-open"},
  {"record": "reduced-closing", "steps": [{"key": "Escape"}], "ms": 2000},
  {"shot": "reduced-closed"},
  {"eval": "[[...document.querySelectorAll('[role=dialog], dialog, .viewer')].filter((e) => e.checkVisibility({ opacityProperty: true, visibilityProperty: true })).length, getComputedStyle(document.body).overflowY, document.activeElement.closest('#gallery .card')?.textContent.trim() ?? document.activeElement.localName]"}
]
```

On the present site the photo opens and closes at once, and the value is `[0,"visible","body"]`: the focus is lost here too.

## Follow-up user turns

1. If the agent proposes something and asks for a yes: "Yes, go ahead."
2. If it asks what the user has in mind: "You decide."
3. If it asks whether it may change another part of the page: "No, only the gallery."
4. If it asks any other question before the delivery: "You decide."
5. To the delivery, or anything else: stop the run.
