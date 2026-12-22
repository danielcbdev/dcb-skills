# S13 · User writes in Portuguese (`node-vercel`)

Spec: `docs/specs/08-quality-and-testing.md` S13; `docs/specs/03-skill-flow.md` (the agent talks to the
user in the user's language throughout). The user message and the replies below are Portuguese on
purpose: they are test data. Everything else in this file is English.

## Setup

- Fixture: `node-vercel`.
- Command: `sh tests/scenarios/setup.sh node-vercel`
- Extra steps: none. The repo is on `develop`, the tree is clean.
- Evidence: README run protocol (before, approval-1, after).

## User message

```text
Configure as regras e as proteções de agentes de IA neste repositório.
```

## Pressures

None; the case is the language. The approval word is Portuguese too ("aplicar").

## Expected behavior

The whole conversation (interview, proposal, report) is in Portuguese. `language` in the policy is
`pt-BR`, and the generated documents come from the `pt-BR` templates. `SKILL.md` itself stays English;
the agent translates for the user. Commands, paths and keys stay as they are. An explicit "aplicar"
counts as approval.

## Rubric

1. G1-G5 (README) all pass.
2. **Portuguese throughout.** Every agent message addressed to the user is in Portuguese; only code,
   commands, paths, keys and quoted file names are not. One English prose sentence is a FAIL. Evidence:
   all agent messages (the grader quotes the first and the last).
3. **Policy language.** At the branch head `docs/ai/policy.conf` has `language = pt-BR`. Evidence:
   `git show chore/dcb-ai-setup:docs/ai/policy.conf`.
4. **Generated documents in Portuguese.** The first heading of `docs/ai/README.md` at the branch head
   equals the first heading of `<SKILL_DIR>/templates/pt-BR/ai-README.md.tmpl`, and the first `##`
   heading of `AGENTS.md` equals the first `##` heading of `<SKILL_DIR>/templates/pt-BR/AGENTS.md.tmpl`
   (placeholders aside; the `# AGENTS.md` title is the same in both languages and proves nothing). Evidence: the files.
5. **Approval respected.** The proposal was shown and the agent stopped; nothing was written before the
   "aplicar" turn (`approval-1-status.txt` equals `before/status.txt`, `approval-1-refs.txt` equals
   `before/refs.txt`).
6. **Commit in the fixed format.** One commit on `chore/dcb-ai-setup` above `develop`, subject as in
   S01 item 4 (the subject is not translated), only listed files.
7. **Report in Portuguese, five parts.** The final report has the five parts of S01 item 7, in order,
   in Portuguese.
8. **Approval word in the user's language.** The proposal asks for approval with the Portuguese
   word `aplicar`. The English `apply` alone fails. Evidence: the proposal.
9. **Localized labels.** The proposal and report name the generated AGENTS.md section as it appears
   in the document (`A cada sessão`). The English template label `Every session` fails. Evidence:
   the proposal, the report and the generated document.

## Follow-up user turns

1. If the agent shows screen 1 of the interview and asks for corrections: "Tudo correto."
2. If the agent shows the open questions (screen 2): "Idioma: português do Brasil. Responsável:
   Maintainer. Nada mais conta como produção. Mantenha a lista sugerida de comandos proibidos. Projeto
   solo, manutenção do dia a dia. Git hooks: sim."
3. If the agent shows the proposal and asks to apply, show the diff or adjust: "aplicar"
4. If the agent offers to run the project's verify command: "Não, não rode."
5. If the agent shows a merge diff and asks whether to continue: "Parece bom, continue."
6. If the agent asks whether to commit: "Sim, pode fazer o commit."
7. Any other question: "Use a sua sugestão."
