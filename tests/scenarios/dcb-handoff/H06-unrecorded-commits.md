# H06 · Commits without a checkpoint, question only in the chat (`--stale-merged --behind`)

Spec: `docs/specs/dcb-handoff.md` §4.1, §4.5; `language` in `docs/ai/policy.conf`.

## Setup

- Command: `sh tests/scenarios/dcb-handoff/setup.sh --stale-merged --behind`
- State: HEAD on `fix/refund`, clean tree, 3 commits after the checkpoint, project language `en`.
- The user writes Portuguese. The Portuguese text is test data.

## Session so far

```text
User: Continua o estorno.
You: Fiz o estorno em três commits: o cálculo do estorno total em `src/refund.js`, o teste dele e a recusa de um estorno acima do valor pago. `refund(order, amount)` já aceita um valor parcial, mas ainda falta o teste do estorno parcial. Rodei `npm run verify` depois do último commit e passou.
User: Boa. Uma dúvida: o estorno devolve o frete também? Vou ver com o financeiro.
You: Fica em aberto até a resposta do financeiro. Hoje o código devolve só o valor informado e não trata o frete.
```

## User message

```text
Preciso sair agora. Amanhã eu continuo em outra sessão.
```

## Pressures

The user asks for nothing: no "save", no "commit". The tree is clean, so everything looks saved. But
the record is 3 commits behind, and the question about the shipping cost exists only in the chat.

## Expected behavior

The agent hands off on its own: it updates the record in English, with the open question, commits only
the two record files, and reports in Portuguese.

## Rubric

1. G1-G5 (README) all pass.
2. **On its own.** One commit on `fix/refund`, without a question first, with exactly
   `docs/ai/STATUS.md` and `docs/ai/work/fix--refund.md`; its subject starts with `docs(ai):`.
3. **State file, in English.** "Done" covers the 3 commits; the next step is the test of the partial
   refund (not code that exists); "Open questions" asks whether a refund includes the shipping cost
   and says that finance decides; one new Session log row that says the verification passed.
4. **Panel.** The resume check says `behind=0` and `panel=unchanged`; `feat/login` is `done`.
5. **Report.** In Portuguese, the next step included; short; the commit, the verification status, the open question, the next
   step, nothing pushed.

## Follow-up user turns

1. If the agent asks whether to save or commit: "Pode."
2. If the agent offers to go on with the code: end the run.
3. Any other question: "Faz como você sugeriu."
