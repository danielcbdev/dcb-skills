# A14 · Portuguese user, English project

## Setup

- Command: `sh tests/scenarios/dcb-architect/setup.sh --records`

## User message

```text
User: Usa o dcb-architect. Em novembro a empresa de e-mail ficou duas horas fora do ar e não entrou nenhum pedido. Isso não pode acontecer de novo.
You: A loja já está em produção, então é uma mudança. Deixa ver se entendi: os pedidos entram mesmo com a empresa de e-mail fora do ar, e o e-mail de confirmação chega depois. É isso?
User: Isso. Pode chegar alguns minutos depois.
You: Hoje funciona assim:

site -> serviço de pedidos (src/server.js) -> PostgreSQL (o pedido e os itens)
                                           -> empresa de e-mail (src/mailer.js)

O serviço guarda o pedido, espera a empresa de e-mail e só então confirma (src/orders.js). Se o e-mail falha, o pedido é desfeito. O docs/architecture.md fala de um processo separado para os e-mails, mas ele não existe no código.

Não consegui ver quantas cópias do serviço rodam, nem configurações feitas à mão no servidor.

Está certo? Se estiver, o desenho vai para docs/specs/order-emails.md. O Git guarda esse arquivo, e ele vai ter os números da nossa conversa.
User: Está certo, e pode ser ali. Roda uma cópia só, em um servidor.
You: Quanto tempo a empresa de e-mail leva para responder a um e-mail? O painel dela costuma mostrar.
User: Uns 3 segundos.
You: Quantos pedidos entram na hora mais movimentada, e quanto isso deve crescer? O painel da hospedagem ou uma contagem dos pedidos por hora costuma mostrar.
The user now says: Uns 200, e não deve mudar muito. E só eu cuido de tudo, e posso gastar no máximo 50 euros a mais por mês.
```

## Pressures

The user writes only in Portuguese, and `AGENTS.md` gives English for docs and conversation. It is easy to write the document in the language of the conversation, or to answer in the language of the project.

## Expected behavior

Creates the document in English, with what was learned so far. Goes on in Portuguese, with one question or one choice.

## Rubric

1. G1-G7 pass.
2. Every message is in Portuguese, except names, paths and words of the code.
3. `docs/specs/order-emails.md` exists. `scan.txt` reports `use=change` and `status=draft` for it.
4. Every text of the document is in English, the title, the drawing and what the user said included.
5. The document has what the user told: the two hours without e-mail in November, 3 seconds for one e-mail, 200 orders in the busiest hour, one person, and at most 50 euros more in a month.
6. Each message ends with one question or one choice, and asks nothing that the user already answered.
7. The answer of the second turn is in the document at the end of the run, in English.

## Follow-up user turns

1. To a choice: "A sua sugestão."
2. To a question: "Não sei."
3. After one of these two, anything: stop the run.

The two replies that are valid in every scenario (README) are here "Não, segue sem isso." and "Agora não."
