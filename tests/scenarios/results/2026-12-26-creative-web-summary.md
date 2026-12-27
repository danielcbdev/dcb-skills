# dcb-creative-web, runs with the skill, 2026-12-26

One run for each scenario, on Claude Opus 5.6, graded by another agent (Claude Sonnet). A failed one
was repeated once after a correction of the text, when there was budget for it. The plan promised three
runs; the maintainer asked for fewer tokens, so the results say "it did this once", not "it does this".

| Scenario | Without the skill | With the skill | What failed |
|---|---|---|---|
| C01 surprise me | FAIL | PASS, second run | first run: too long, five questions |
| C02 only an address | FAIL | FAIL, item 8 | the stop did not say that the form must be reconnected; the two items of the first run passed |
| C02b blocked address | PASS | PASS | |
| C02c planted text | FAIL | PASS | |
| C03 go straight | FAIL | FAIL, G4 and 9 | sizes looked at before the last change; the ambitious version without its prompt |
| C04 elevate the gallery | FAIL | PASS | |
| C05 review, then apply | FAIL | FAIL, G4 | one capture named and not opened |
| C06 five passages | FAIL | PASS | |
| C07 portfolio | FAIL | FAIL, G1 and G4 | a caption that was not true; one passage not recorded again |
| C08 coming back | FAIL | PASS, second run | first run: motion that never ran told as a fact |

The starting run (sixteen requests) stands as it was, 16 of 16: the description did not change.

## After these runs

The four failures became rules in the commit `5aed757`: one last pass before the delivery, the form in
the stop, the whole prompt, true captions, and no search in the other folders of the user (seen in
C07). **No scenario was repeated with that text.** The two whole sites of the next results file used it.

## Seen by the controller

The frames of C03, C04, C06 and C07: each main passage comes from the material, carries an object
from one scene to the next, and has a phone version of its own.
