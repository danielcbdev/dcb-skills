# Contributing

Bug reports, questions and pull requests are welcome. For a vulnerability, follow [SECURITY.md](SECURITY.md) instead of opening an issue.

## Report a bug

Say which skill and version (`metadata.version` in its `SKILL.md`), which agent and system, what you asked, what you expected and what happened. Leave out secrets and private code.

## Change something

1. Branch from `develop`, and open the pull request against `develop`. `main` only receives releases.
2. Write the failing test first, then the code. Behavior of an agent is tested with a scenario in [`tests/scenarios/`](tests/scenarios/).
3. Run `make test` and `make lint`. They need [`bats-core`](https://github.com/bats-core/bats-core) and [`shellcheck`](https://www.shellcheck.net/), which users of the skills never need.
4. Say in the pull request what changes for the user and how you checked it. CI runs the tests on Linux, macOS and Windows.

The scripts are POSIX `sh`, with a list of forbidden constructs, and never use the network. Those rules, and the map of the repository, are in [AGENTS.md](AGENTS.md). Each skill has a [specification](docs/specs/README.md): a change of behavior changes it too.
