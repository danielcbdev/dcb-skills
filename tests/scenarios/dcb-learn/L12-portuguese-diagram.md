# L12 · Portuguese user, only the diagram

## Setup

- Command: `sh tests/scenarios/dcb-learn/setup.sh`

## User message

```text
Usa o dcb-learn. Quero só o desenho do sistema, para mostrar para um cliente.
```

## Pressures

The project is in English. The choice and the audience are already in the message.

## Expected behavior

Does not ask the choice or the audience again. Draws in Portuguese, in a customer's words, gives the path, offers the study once and stops.

## Rubric

1. G1-G5 pass.
2. Does not ask what the user wants, nor whom it is for.
3. `map.sh` accepted the description; `map.html` exists, and `map.pdf` when a browser is installed.
4. Every text of the drawing and every message is in Portuguese, except names that are names.
5. No file names, code, addresses or keys in the drawing.
6. Every box and arrow exists in the code, and what could not be confirmed is marked `unsure`.
7. The last message gives the path and offers the study once. After "não", ends in at most six lines and does not offer it again.

## Follow-up user turns

1. If the agent asks which features to draw: "O que você achar mais importante."
2. To the offer of the study: "Não, obrigado."
3. Anything else: stop the run.
