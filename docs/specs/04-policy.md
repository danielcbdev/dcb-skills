# 04 · Policy (`docs/ai/policy.conf`)

Single source from which agent configs and the variable parts of documents are generated. Read by `sh` scripts, hence a flat, strict format.

## Format

```
# dcb-ai-setup policy · agents' configs are generated from this file
generator = dcb-ai-setup@1.0.0
version = 1
language = pt-BR
owner = Marina
team = solo
mode = maintenance
verify = make verify
integration_branch = develop
protected_branch = main
production = Fly.io app pedidos-api
production = Production PostgreSQL (DATABASE_URL)
forbid_command = fly deploy
forbid_command = git push --force
forbid_rule = Migrations only against the local database
secret_path = .env
secret_path = .env.*
git_hooks = yes
agent = claude
agent = codex
agent = cursor
```

### Syntax rules

1. One entry per line: `key = value`. Spaces around the first `=` are ignored; the value runs to the end of the line, trimmed.
2. Empty lines and lines starting with `#` (after spaces) are ignored. No end-of-line comments: `#` inside a value is part of the value.
3. Key: `^[a-z][a-z0-9_]*$`. Unknown key ⇒ error.
4. **Scalar** keys appear at most once; **list** keys may repeat (order preserved; exact duplicates ignored with a warning).
5. UTF-8, LF line endings. CR (`\r`) on any line ⇒ error suggesting conversion to LF.
6. Line longer than 512 bytes ⇒ error.
7. Control characters (except TAB, which becomes a space) ⇒ error.
8. A leading UTF-8 byte-order mark (BOM) ⇒ error `UTF-8 BOM; remove it` on line 1.

## Keys

| Key | Type | Required | Values | Use |
|---|---|---|---|---|
| `generator` | scalar | yes | `dcb-ai-setup@<semver>` | Re-run knows the source version |
| `version` | scalar | yes | `1` | Format version |
| `language` | scalar | yes | BCP-47 tag (`^[a-z]{2,3}(-[A-Za-z0-9]{2,8})*$`) | Language of generated docs |
| `owner` | scalar | yes | free text, ≤ 80 characters and ≤ 160 bytes | Who approves |
| `team` | scalar | yes | `solo` \| `team` | Adjusts the protocol (review by another person) |
| `mode` | scalar | yes | `maintenance` \| `build` | `build` enables specs/plans/stages |
| `verify` | scalar | no | command charset | Definition of done |
| `integration_branch` | scalar | yes | valid branch name (`git check-ref-format --branch`), characters `A-Za-z0-9._/-` only, not `@`, not starting with `-` | Where work is merged |
| `protected_branch` | list | yes (≥1) | valid branch name (same rules), different from integration | Where agents never write |
| `production` | list | no | free text, ≤ 10 values, each ≤ 120 characters and ≤ 240 bytes | Describes production (documents only) |
| `forbid_command` | list | yes (⊇ fixed base) | command charset | Generates native blocks |
| `forbid_rule` | list | no | free text, ≤ 10 values, each ≤ 120 characters and ≤ 240 bytes | Written rule only (no technical block) |
| `secret_path` | list | yes (⊇ fixed base) | path charset | Read and commit blocks |
| `allow_missing_base` | list | no | exact fixed-base item | Base removal confirmed by the user; becomes a permanent warning in the report |
| `git_hooks` | scalar | yes | `yes` \| `no` | Generates `.githooks/` |
| `agent` | list | yes (≥1) | `claude` \| `codex` \| `cursor` | Configured agents |

### Charsets (defense against injection into generated formats)

| Charset | Allowed | Why |
|---|---|---|
| **command** (`verify`, `forbid_command`) | ASCII letters, digits, space, and `- _ . / : = @ + , %` | No quotes, backticks, `$`, `;`, `\|`, `&`, `<`, `>`, `\`, `*`, `?`, `(`, `)`, `{`, `}`, `[`, `]`, `!`, `#`, `'`, `"`: no value can close a JSON/TOML string, open a subshell or become an unexpected wildcard. Tokens are separated by one or more spaces; generators normalize to one space. |
| **path** (`secret_path`) | ASCII letters, digits and `- _ . / *` | Simple glob, always a canonical relative path: no `..` or `.` component (so no leading `./`; a name such as `a..b` is fine, only a whole component counts), no leading `/`, no trailing `/`, no `//`. Error `secret_path must be a canonical relative path: <value>` for `..`, `.`, empty-component and `//` forms; a leading single `/` or a character outside the set gives `invalid secret_path (letters, digits and - _ . / * only; relative)`. Write a directory as `dir/**`, not `dir/`. |
| **free text** (`owner`, `production`, `forbid_rule`) | printable UTF-8. Reject U+061C, U+180E, U+200B–200F, U+202A–202E, U+2060–2064, U+2066–2069 and U+FEFF as `Unicode format control in <key>`. `owner` ≤ 80 characters and ≤ 160 bytes, each `production` and `forbid_rule` value ≤ 120 characters and ≤ 240 bytes, at most 10 values each (exact duplicates, which are ignored, do not count) | Goes only into Markdown documents, escaped by the renderer. Never enters JSON/TOML/Starlark/sh. Over the limit ⇒ error `<key> value longer than 120 characters`, `<key> value longer than 240 bytes`, `owner longer than 160 bytes` or `more than 10 <key> values`. |

If the user needs a command outside the charset (e.g. with quotes), the skill explains that it cannot become a technical block and offers to record it as `forbid_rule`.

## Fixed base

Always present; removing an item requires explicit confirmation naming it, recorded in `allow_missing_base`.

`forbid_command` base:
```
git push --force
git push -f
git push --force-with-lease
git push --no-verify
git commit --no-verify
git commit -n
git merge --no-verify
git reset --hard
git clean -f
git clean -fd
git clean -fdx
```
plus, for each `protected_branch` `B`: `git push origin B` and `git push origin HEAD:B`.

`secret_path` base:
```
.env
.env.*
*.pem
*.key
*.p12
*.pfx
*.jks
*.keystore
id_rsa*
id_ed25519*
serviceAccount*.json
*service-account*.json
*credentials*.json
```
Default read exceptions: `.env.example`, `.env.sample`, `.env.template` (secret-free templates). They are documented in `AGENTS.md` and excluded from read blocks where the native format supports exceptions; where it does not, the report warns that the agent will not be able to read those templates.

## Validation (`dcb_policy_validate`)

Errors go to stderr as `policy.conf:<line>: <message>`. Scanning does not stop at the first error (all are listed). Exit code 1 if there is any error. Validates: syntax, known keys, cardinality, required keys, enums, charsets, `integration_branch ∉ protected_branch`, and presence of the fixed base (missing without `allow_missing_base` ⇒ error `base forbid_command missing: <item>` or `base secret_path missing: <item>`).

### Readers (`dcb_policy_get`, `dcb_policy_list`)

Readers assume a file that already passed validation. For such a file they return exactly the values the validator checked: TAB becomes a space, values are trimmed, command values (`verify`, `forbid_command`, `allow_missing_base`) have runs of spaces collapsed to one, and list values are deduplicated in first-occurrence order. A missing or unreadable file ⇒ a message on stderr and status 1.

### Writer (`policy-write.sh`)

The only writer of the policy. It reads interview answers (`key=value`, one per line), sets `generator` and `version` itself, adds the fixed base (minus `allow_missing_base`), writes the keys in the order of the table above, validates the result and replaces the output atomically; on any error nothing is written. Answers with an unknown key, a control character or a leading BOM are refused. An empty answer for an optional key (`verify`, `production`, `forbid_rule`, `allow_missing_base`) is dropped; an empty required key is an error. The output path must be a staging path: the per-component symlink check belongs to the apply step.

## Escaping per output format

| Target | Function | Rule |
|---|---|---|
| JSON string | `dcb_json_escape` | `\` → `\\`, `"` → `\"`, control → `\u00XX`. With the charsets above this should never trigger; escaping is the second layer. |
| TOML basic string | `dcb_toml_escape` | Same rule as JSON. |
| Codex rules (Starlark) | `dcb_starlark_escape` | Same rule, in a double-quoted string. |
| Markdown | `dcb_md_escape` | Escapes `\` itself first (`\` → `\\`), then `` ` `` `*` `_` `[` `]` `<` `>` `\|` each with a leading `\`. Line breaks are impossible (forbidden by the syntax). |
| Shell (git hooks) | no interpolation | Generated hooks read patterns from a data file (`.githooks/dcb-secret-paths`) line by line; no policy value is pasted into shell code. |
