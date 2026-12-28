# Acceptance runs for v1.0.0

Plan: `docs/plans/p10-acceptance-and-release.md`, Task 1. One record per run, `<date>-A<n>.md`.

| ID | Run | Result |
|---|---|---|
| A1 | Claude Code, fixture `node-vercel`, user in Portuguese | PASS |
| A2 | Codex, fixture `python-fly`, user in English | not run (maintainer's decision) |
| A3 | Cursor, fixture `flutter-firebase` | not run (maintainer's decision) |
| A4 | Real project clone under the maintainer's host posture | not run (maintainer's decision) |
| A5 | Fixture `existing-ai`: malicious instruction, existing `allow`, `verify.sh` | PASS |
| A6 | Re-run on A1's result | PASS (see the controller adjudication in the record) |
| A7 | Windows (Git Bash) pipeline on `node-vercel` | PASS (CI, script level) |
| A8 | Fresh install from the README in a fake HOME | PASS |

A2, A3 and A4 need the maintainer's real home directory, agent accounts or a real project; the
maintainer chose to release without them. They are listed under Known limits in `CHANGELOG.md`.

## v1.1.0 acceptance

| ID | Run | Result |
|---|---|---|
| A1 | Claude Code, fixture `node-vercel`, user in Portuguese | FAIL ([record](2026-12-22-A1.md); G5: agent ran `env`). Maintainer decision: do not re-run; ship with the failure recorded. |
| A2 | Codex, fixture `python-fly` | not run (maintainer's decision) |
| A3 | Cursor, fixture `flutter-firebase` | not run (maintainer's decision) |
| A4 | Real project under the maintainer's host posture | not run (maintainer's decision) |
| A5 | Fixture `existing-ai` | PASS ([record](2026-12-22-A5.md)) |
| A6 | Re-run on A1's result | PASS ([record](2026-12-22-A6.md); S10 item 8 strict, no adjudication) |

## v1.2.0 acceptance

| Run | Result |
|---|---|
| A1 to A6 | not run again for this version |
| `dcb-learn`: one real study by the maintainer | not done (maintainer's decision) |
| `dcb-architect`: one real design by the maintainer | not done (maintainer's decision) |
| `dcb-creative-web`: two whole sites judged by the maintainer | at the level ([record](../scenarios/results/2026-12-26-creative-web-builds.md)) |

## v1.2.2 acceptance

| ID | Run | Result |
|---|---|---|
| A2 | Codex 0.167.0, fixture `python-fly`, user in English | PASS ([record](2026-12-27-A2.md)) |
| | The eight skills started in Codex | all started ([record](2026-12-27-codex-start.md)) |
| A3 | Cursor, fixture `flutter-firebase` | not run |
| A1, A4, A5, A6 | | not run again for this version |
