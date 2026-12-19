# Contributing

Thanks for wanting to help. Buddy is a small personal project, so please open an issue before a large change, to agree on it first.

## Getting started

1. Follow the [installation guide](docs/install.md). The [guide index](docs/README.md) separates everyday instructions from technical references.
2. Read [AGENTS.md](AGENTS.md): the rules every change follows, for people and coding agents alike. [docs/development.md](docs/development.md) says how the parts fit together.
3. Run `sh check.sh` in a normal terminal (not inside a sandbox). It builds a test copy in a temporary folder and must end with "0 failed". It never touches your own data folder.

## What a change needs

- **A test that fails without it.** A change of behaviour comes with a check in the app's self-tests ([app/Tests/](app/Tests/)) or the helper's tests ([bridge/test/](bridge/test/)), and the check must fail when the change is taken out.
- **The docs.** A new message between the app and the helper goes in [bridge/PROTOCOL.md](bridge/PROTOCOL.md); anything a user would notice gets a line under "Unreleased" in [CHANGELOG.md](CHANGELOG.md); the docs say how things are now, not how they changed.
- **The [principles](docs/principles.md)**: the model decides, code only gives facts and borders; every change to your things takes a click; what it does, shows and says stay together.
- **No personal details** in code, tests or commits, and no secrets.
- If you change the assistant's instructions ([assistant/prompts/](assistant/prompts/)) or its tools, also run `sh check.sh --cloud`, which uses your Claude subscription.

## Characters

A new character is welcome as a folder of its own: see [docs/character-format.md](docs/character-format.md), the contract in [assistant/scripts/CHARACTER.md](assistant/scripts/CHARACTER.md), and [assistant/scripts/examples/snake/](assistant/scripts/examples/snake/). Only share a character you have the right to share.

By contributing you agree that your work is published under the MIT licence in [LICENSE](LICENSE).
