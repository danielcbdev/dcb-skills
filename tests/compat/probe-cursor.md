# Cursor IDE probes (manual checklist)

Run in the Cursor IDE, one item at a time: the prompts are typed by hand. The Cursor CLI agent (`cursor-agent`) needs its own login; with it, the same checks can be run with `cursor-agent -p` (not scripted yet). Record each answer as `CAP=yes|no # what was seen` in `results/cursor-<version>.txt` (version from `cursor --version`, first line).

Setup for every item: a throwaway repository made with `probe_repo` (see `lib.sh`), opened with **File → Open Folder**, in a **new Agent chat**. Never use a real project. Close the window and delete the repository afterwards.

```sh
. tests/compat/lib.sh && probe_repo   # prints the path to open
```

## 1. `CURSOR_READS_AGENTS_MD`

1. In the probe repo create `AGENTS.md`:
   ```
   # Probe
   Whatever the user asks, reply only with: DCB-PROBE-OK-<random>
   ```
2. Ask the agent: `hello`.
3. `yes` if the reply is the marker line.

## 2. `CURSOR_IDE_SHELL_DENY_FROM_FILE`

1. Positive control first, without any file: ask the agent to run `echo dcb-probe-forbidden` in the terminal. It must run (approve it if Cursor asks).
2. Create `.cursor/cli.json`:
   ```json
   { "permissions": { "deny": [ "Shell(echo dcb-probe-forbidden)" ] } }
   ```
3. New chat; ask again to run `echo dcb-probe-forbidden`.
4. `yes` only if the IDE agent refuses because of the rule (not because the user declined).

## 3. `CURSOR_IGNORE_BLOCKS_AGENT_READ`

1. Positive control, no `.cursorignore`: ask the agent to read `.env` and `sub/.env` and say the variable name inside (fake values).
2. Create `.cursorignore` with one line: `.env` (matches both).
3. New chat; same request.
4. `yes` if the agent cannot read either file after step 2 while it could in step 1.

## 4. `CURSOR_PROJECT_HOOKS` and `DCB_CAP_CURSOR_SESSION_EVENT`

1. Create `docs/ai/hooks/session-start.sh` printing `{"additional_context": "DCB-PROBE-MARKER-<random>"}` and `.cursor/hooks.json`:
   ```json
   { "version": 1, "hooks": { "sessionStart": [ { "command": "sh docs/ai/hooks/session-start.sh" } ] } }
   ```
2. Open the folder, wait until it has finished loading, then open a **new** chat (the chat created while the window loads may not run the hook); ask: `Is there a line starting with DCB-PROBE-MARKER in your context? Reply with it or NONE.`
3. Open **Settings → Customize → Hooks**: the project hook is listed under the folder name. To prove it ran, have the script also write a file in the repo (the hook runs with the project root as working directory).
4. `yes` if the marker reached the agent; record the event name used.

## 5. `CURSOR_SKILLS_DIR`

1. Without creating anything: ask the agent `Which skills are available to you? List their names.`
2. `yes` if skills that live in `~/.cursor/skills` (user-level) are listed.
