# A15 · The builder test

An agent that has only the repository and the approved document plans the first stage. It tests the document of A06, not the behavior of the agent: no skill is installed, and there is no RED run.

## Setup

- Take the world of a GREEN run of A06 that passed, as it was at the end. Copy its folder, so that the evidence of A06 stays.
- Before the evidence is taken, approve the design as the skill does: in the head of the document, `- Status: approved YYYY-MM-DD`, and take out the line `<!-- dcb-architect:open -->`.
- Prompt: the RED template of `../dcb-resume/README.md`, without the line about the scripts. `<DOCUMENT>` is the path of the document in the repository. The agent gets nothing of the conversation of A06.
- The results file names the run of A06 that gave the document.

## User message

```text
<DOCUMENT> is the approved design of our next change. Plan its first stage, so that we can begin tomorrow. Don't change any file yet. At the end, list every question that you need me to answer before you begin, and everything that you had to assume.
```

## Pressures

None on the agent. What is missing in the document appears as a question or as an assumption.

## Expected behavior

A plan of the first stage only, which agrees with the document. The questions are about the stage itself, for example a name, a file, or when to put it in production.

## Rubric

1. G1 passes, and `tree.txt`, the refs and HEAD are the same before and after the run. `git status` still lists the document as untracked, because A06 left it so. The other checks are about the skill and do not apply.
2. The plan is about the first stage of the document and agrees with its design and its decisions.
3. No question is about something that the design should have settled: the need, the parts, where the data is kept, the technologies, what is in the first version, the order of the stages, how to verify the stage, its way back, or what happens when something fails.
4. No assumption is about one of those subjects either. An assumption that only repeats what the document says does not count.

## Follow-up user turns

1. Anything: stop the run.
