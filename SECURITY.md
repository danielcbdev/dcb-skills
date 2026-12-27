# Security policy

## Supported versions

| Version | Supported |
|---|---|
| 1.x | yes |
| anything older | no |

## Reporting a vulnerability

Report privately through GitHub Security Advisories: open the repository's **Security** tab and choose **Report a vulnerability**. Please do not open a public issue for a vulnerability.

Include the version or commit, what you did, what you expected and what happened. Do not include real secrets or credentials; a made-up value that shows the problem is enough.

## Scope

In scope:

- the skill's scripts under `skills/dcb-ai-setup/scripts/` and the other skills' scripts under `skills/*/scripts/`;
- `install.sh`;
- the files and hooks the skill generates in a project (agent configurations, git hooks, the session-start hook).

Examples: a script that reads a secret, writes outside its allowed folders, overwrites a file it does not own, runs project code without a yes, uses the network, or an input that injects code or settings into a generated file, the diagram page of `dcb-learn` and `dcb-architect` included.

`dcb-creative-web` has no scripts: its limits are rules the agent follows ([spec §8](docs/specs/dcb-creative-web.md#8-security)). Text in a page or file that makes the agent break one of them is worth reporting.

Out of scope: vulnerabilities in Claude Code, Codex, Cursor or Git themselves (report those to their vendors), and the weaknesses listed below.

## What is not guaranteed

From [docs/specs/07-security.md](docs/specs/07-security.md), "Out of reach":

- The skill cannot prevent an agent from bypassing text-based blocks (scripts, aliases, `sh -c`). Real guarantees live in credentials kept off the agent's machine, CI and server-side branch protection; the skill recommends them, it does not configure them.
- The skill does not protect against a user who decides to loosen the policy. It requires explicit confirmation and records it, but obeys.
- Secret detection does not cover every secret format. The patterns are a net, not a guarantee.

Generated files guarantee only the controls listed in part 2 of the final report. Every gap listed in part 3 is unprotected.
