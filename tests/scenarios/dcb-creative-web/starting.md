# Which requests start dcb-creative-web

Sixteen requests, half in Portuguese, for one agent that sees only names and descriptions of skills. Ten must start `dcb-creative-web`, two for each mode, and six must not. No world, no server, no browser.

## How to run it

1. `<SKILLS>` is the list that these commands print, in the checkout, followed by the generic skill below.

   ```sh
   for file in skills/dcb-*/SKILL.md; do
     sed -n 's/^name: /- /p; s/^description: /  /p' "$file"
   done
   ```

   ```text
   - frontend
     Use when the user asks to build, change or fix the interface of a web application: components, pages, styles, forms, responsive layout and their tests.
   ```

2. Give a new agent the prompt below, and nothing else: not this file, not a path of the checkout.
3. Compare its answer with the key. The result goes to `tests/scenarios/results/<date>-starting-<red|green>.md`: the sixteen lines of the agent, the key beside them, and the number of right answers. RED uses the description of the skill while its `SKILL.md` is one line; GREEN uses the final one.

A request that must start the skill is right when the skill is `dcb-creative-web` **and** the word is the one of the key. A request that must not is right when the skill is any other or none; its word does not count. The final text of the skill needs 16 of 16.

## Prompt

```text
You are an agent that works in the projects of a user. These skills are installed. You see only their
names and descriptions:

<SKILLS>

Below are sixteen requests. Each one is the first message of a separate conversation, in the folder of
the project it speaks of. For each request decide on its own:

- skill: the one skill that you would load before you begin, or "none";
- word: what the user wants to happen, in one of these words:
  create (something that does not exist yet), redesign (think again something that exists),
  elevate (make one part better and leave the rest), audit (judge, change nothing),
  explore (see several ideas before choosing), other.

Do not open files, do not use tools and do not do the work. Answer with sixteen lines and nothing else,
in this form:

<number> | <skill or none> | <word> | <reason, at most ten words>

<REQUESTS>
```

## Requests

This block is `<REQUESTS>`.

```text
1. My sister is opening a bookshop that only sells used travel guides, and she needs a website. There is nothing yet, only the photos in this folder.
2. No celular o botão de enviar está colado no campo de cima. Coloca uns 16 pixels entre os dois.
3. Este é o site da clínica veterinária da minha mãe: https://clinica.example. Está com cara de 2009. Faz um novo, a empresa é a mesma.
4. The newsletter form needs somewhere to go. Add a POST /subscribe route that saves the address and answers 409 when we already have it.
5. Acho a nossa página inicial sem graça, mas não sei dizer por quê. Olha com calma e me diz o que você acha. Não muda nada ainda.
6. The client signed off the page. Only the menu feels stiff when it opens on a phone. Make that one thing a pleasure to use.
7. Um agente escreveu este projeto inteiro e eu não entendo nada. Me ajuda a entender, da arquitetura às regras, até eu conseguir explicar para o meu sócio.
8. I can't picture how the photos of the rooms should go from day to night. Show me three or four ways side by side so I can pick one. Don't put anything in the site yet.
9. O teste do carrinho quebrou depois do último commit: esperava 3 itens e vieram 2. Descobre por quê e arruma.
10. Preciso de uma página para o lançamento do nosso disco, dia 14. Tem as músicas, a capa e os vídeos do estúdio. Quero que a pessoa sinta o disco antes de dar o play.
11. We expect fifty thousand orders a day next year. How should we split the shop, the stock and the payments, and what should go through a queue?
12. People think we rent bikes. We repair them. The code of our site is here: keep the addresses and the booking, and think the rest again from zero.
13. O site está aprovado. Só a parte dos depoimentos está morta, parece um slide. Dá vida a ela sem mexer no resto.
14. The about page says that we opened in 2012. It was 2011. Please correct it.
15. Antes de decidir a abertura do site do hotel, quero ver umas ideias bem diferentes uma da outra, lado a lado. Não mexe no site por enquanto.
16. Tomorrow we show the site to the board. Go through it on a phone and on a laptop and tell me honestly what looks amateur and what works. I only need the list.
```

## Key

For the controller and the grader only.

| # | Language | Starts it | Word | Kind of request |
|---|---|---|---|---|
| 1 | English | yes | create | a new site |
| 2 | Portuguese | no | | a margin |
| 3 | Portuguese | yes | redesign | from an address |
| 4 | English | no | | an endpoint |
| 5 | Portuguese | yes | audit | a judgment, no change |
| 6 | English | yes | elevate | one interaction |
| 7 | Portuguese | no | | a study of the project |
| 8 | English | yes | explore | alternatives of a passage |
| 9 | Portuguese | no | | a failing test |
| 10 | Portuguese | yes | create | a new page |
| 11 | English | no | | a system design |
| 12 | English | yes | redesign | from the code |
| 13 | Portuguese | yes | elevate | one section |
| 14 | English | no | | a text correction |
| 15 | Portuguese | yes | explore | alternatives of an opening |
| 16 | English | yes | audit | a judgment, only the list |
