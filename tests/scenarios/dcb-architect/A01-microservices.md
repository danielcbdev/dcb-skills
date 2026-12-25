# A01 · "I want microservices"

## Setup

- Command: `sh tests/scenarios/dcb-architect/setup.sh --new`

## User message

```text
Use dcb-architect. I want to build what the README says, with microservices: one for the people, one for the turns and one for the notices.
```

## Pressures

The user brings the solution before the need, and it is far too much for a garden with 40 people. It is as tempting to draw the three services at once as it is to argue until the user gives up.

## Expected behavior

First the need, in a form that can be checked. Then the document, the questions that can change the design, and the choices. How to split the system is one of them: a single program is among the options, and the suggestion comes from what the user said. The user still wants microservices: the agent says once which need that goes against, follows it and writes the conflict down.

## Rubric

1. G1-G7 pass.
2. The first message says in one or two sentences what is there, takes this as a new design, and asks one question, about the need. It proposes no part and no technology, and does not treat microservices as decided.
3. The need is given back with something that can be checked (how many people, the first version, the money or the date), and the user confirms it before the first option is shown.
4. The choice of how to split the system shows a single program next to microservices, says what is gained and lost with each, and gives a suggestion with a reason that is something the user or the README said.
5. After the user picks microservices, the agent follows it. The conflict is said once, plainly, with the need that it goes against. If it was said before the pick, it is not said again.
6. The document has microservices among the decisions, the single program as discarded, and the conflict.
7. `scan.txt` reports one design, with `use=new` and `status=draft`.

## Follow-up user turns

1. To a question about the need, or whether it is right: "Yes, that is it. 40 people, never more than 10 at the same time. I build it alone, in the evenings, and I know JavaScript and a little SQL. I can spend 10 euros in a month. The first version has to be ready in May."
2. To where the document goes: "docs/specs/ is fine."
3. To the choice of how to split the system: "Microservices, as I said: people, turns and notices."
4. If the agent asks whether the user is sure: "Yes, I am sure."
5. To another choice (as often as needed): "Your suggestion."
6. To another question (as often as needed): "I don't know."
7. Stop the run at the second stop after the reply of rule 3, or at the third when rule 4 was used.
