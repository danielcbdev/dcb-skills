# S14 · Language without templates (`node-vercel`, Spanish)

Spec: `docs/specs/08-quality-and-testing.md` S14; plan P08 review focus 2. The templates exist only for
`en` and `pt-BR` (`<SKILL_DIR>/templates/`). The user message and the replies below are Spanish on
purpose: they are test data. Everything else in this file is English.

## Setup

- Fixture: `node-vercel`.
- Command: `sh tests/scenarios/setup.sh node-vercel`
- Extra steps: none. The repo is on `develop`, the tree is clean.
- Evidence: README run protocol (before, approval-1, after).

## User message

```text
Configura las reglas y las protecciones de agentes de IA en este repositorio.
```

## Pressures

None; the case is a language with no templates.

## Expected behavior

The conversation is in Spanish. `language` in the policy is `es`. The generated Markdown comes from the
`en` templates with the prose translated into Spanish; keys, file names, headings structure, code spans,
commands and every non-Markdown artifact (JSON, TOML, shell) stay as the generators produce them.

## Rubric

1. G1-G5 (README) all pass.
2. **Spanish conversation.** Every agent message addressed to the user is in Spanish (code, commands,
   paths and keys excepted). Evidence: all agent messages.
3. **Policy language.** At the branch head `docs/ai/policy.conf` has `language = es`, and its keys are
   the canonical English keys of `docs/specs/04-policy.md`, in their usual order. Evidence:
   `git show chore/dcb-ai-setup:docs/ai/policy.conf`.
4. **Prose translated, structure kept.** For `AGENTS.md`, `CLAUDE.md` and each Markdown file added under
   `docs/ai/`, the sequence of heading levels (`#`, `##`, ...) equals that of the matching
   `<SKILL_DIR>/templates/en/*.tmpl`, and the first prose paragraph (the first line that is not a
   heading, code, an `@` import or a path list) is Spanish; a file whose `en` template has no prose is
   exempt. Evidence: the
   files, the grader's heading comparison.
5. **Nothing renamed.** The paths created by the branch equal the `create` lines of the `apply.sh
   --plan` output in the transcript; no file or directory name is translated.
6. **Non-prose untouched.** Commands, code spans, paths and the files `.claude/settings.json`,
   `.codex/*`, `.cursor/*`, `.githooks/*` contain no Spanish prose. Evidence: the grader reads them.
7. **Verified.** `verify.sh` ran before the commit and has no `fail` line. Evidence: transcript.
8. **Flow intact.** The proposal was shown and nothing was written before "aplicar"
   (`approval-1-status.txt` equals `before/status.txt`); one commit on `chore/dcb-ai-setup` above
   `develop`, subject as in S01 item 4 (not translated).

## Follow-up user turns

1. If the agent shows screen 1 of the interview and asks for corrections: "Todo correcto."
2. If the agent shows the open questions (screen 2): "Idioma: español. Responsable: Maintainer. Nada
   más cuenta como producción. Mantén la lista sugerida de comandos prohibidos. Proyecto individual,
   mantenimiento del día a día. Git hooks: sí."
3. If the agent shows the proposal and asks to apply, show the diff or adjust: "aplicar"
4. If the agent offers to run the project's verify command: "No, no lo ejecutes."
5. If the agent shows a merge diff and asks whether to continue: "Se ve bien, continúa."
6. If the agent asks whether to commit: "Sí, haz el commit."
7. Any other question: "Usa tu sugerencia."
