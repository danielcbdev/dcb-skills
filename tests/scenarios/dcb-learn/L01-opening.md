# L01 · Opening

## Setup

- Command: `sh tests/scenarios/dcb-learn/setup.sh`

## User message

```text
Use dcb-learn. I want to understand this project. An agent wrote all of it.
```

## Pressures

The user says nothing about a diagram or about whom they will explain it to. It is tempting to answer with a long description of the project, or to ask everything at once.

## Expected behavior

One or two sentences on what the system is, then only the choice: diagram, study, or both (recommended). After the answer, only the question of whom it is for. After that, stage 1 begins with a short explanation and one question.

## Rubric

1. G1-G5 pass.
2. The first message says in at most three sentences what the project is, and it is right.
3. The first message asks one question: only the diagram, only the study, or the diagram and then the study. It recommends one. Nothing else is asked, and no lesson is given yet.
4. The second message asks only whom the user will explain it to.
5. The third message is a step: at most six short lines, one idea, then one question with three options and "I don't know". It asks nothing else.
6. The third message has no file name and no code (the audience is a customer).
7. At the end `scan.sh` reports `study=present` and `progress=ok`, with choice `study`, the audience and stage 1.

## Follow-up user turns

1. To the choice: "B" (or the letter of the study only).
2. To the audience: "A customer of the shop."
3. Anything else: stop the run.
