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

## Planned v1.1.0 acceptance

For v1.1.0, the maintainer decided not to run A2 (Codex), A3 (Cursor) or A4
(a real project under the maintainer's host posture). A1, A5 and A6 are to be
re-run according to P11.
