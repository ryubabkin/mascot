# Buddy

Buddy is a desktop voice assistant for macOS 26: a small pixel creature that lives on your screen with a speech cloud and runs on Claude through Claude Code. You call it, it answers aloud, and it acts on the Mac with the same safety rules as Claude Code.

<!-- demo GIF -->

## What it does

- **Talks and listens.** Say "Hey Buddy" («Жучку»), hold a key, or type. It answers in a sentence or two, aloud, with cards for lists, schedules and charts.
- **Works on the Mac.** Timers, focus sessions, the calendar and reminders, the weather, maps, web searches, files and notes, Shortcuts, why the Mac is slow. Anything that changes something waits for your click.
- **Keeps your open items on the desktop** as paper stickers, stored as a Kanban note in your notes folder (a plain folder or an Obsidian vault).
- **Tells you what matters at its own pace:** a morning briefing, meetings before they start, news you follow, a sticker that is due.
- **Keeps busy between conversations.** It looks around, reads, knits, dresses for the weather and draws itself new scenes. You teach it what is good and bad with a stroke, a shake and a word.

Details: [features](docs/features.md), [what it does on its own](docs/on-its-own.md), [the sticker board and notes](docs/board-and-notes.md), [working with Claude Code](docs/claude-code.md).

## Is it for you?

- It tested on macOS 26 only.
- It speaks and hears English and Ukrainian only.
- It needs [Claude Code](https://claude.com/claude-code) installed and signed in with a Claude subscription. Its conversations count towards your plan, like any Claude Code session.
- It needs [Node](https://nodejs.org) 20 or newer, with npm.
- It needs Apple's Command Line Tools (`xcode-select --install`); Xcode is not needed.
- It is a personal project, not an Anthropic product.

Details, sizes and licences: [docs/install.md](docs/install.md#requirements).

## Install

Clone this repository and open its folder in Terminal. First make the signing certificate ([how](docs/install.md#keep-permissions-across-rebuilds-once)): permissions given to an unsigned build are lost at the next build. Then:

```bash
sh setup.sh --check   # says what is there and what is missing; changes nothing
sh setup.sh           # installs the helpers' packages, the English voice, and builds the app
open Buddy.app
```

Press Enter at its first question to download the English voice; the other downloads need y. `setup.sh` needs no `sudo`, asks before each download, and is safe to run again. Options add the Ukrainian voice, Whisper or a local model: [the options](docs/install.md#setupsh).

Optional extras:

- **The quick judge (TypeSafe Jev):** recommended; it makes Buddy answer faster. A paid third-party API from [TypeSafe](https://typesafe.ai). [How to set it up](docs/install.md#the-quick-judge-typesafe-jev).
- **HolosTTS, the Ukrainian voices:** `sh setup.sh --holos`, for personal use only. [Why](docs/install.md#holostts-the-ukrainian-voices).

Details, updating and uninstalling: [docs/install.md](docs/install.md).

## First run

1. Open the app. On a first launch it says where it keeps notes and opens **Settings → Setup**.
2. Allow what macOS asks for: Microphone, Accessibility, Screen Recording, Calendar and Reminders. **Settings → macOS must allow** lists what is missing, each with an **Allow** button.
3. Hold the call key (Fn by default), say something, let go.

Details: [docs/install.md](docs/install.md#permissions-macos-asks-for).

## Using it

| To | Do |
|---|---|
| Talk to it | Hold the call key (Fn by default), speak, let go. Or double-click the mascot and speak |
| Call it by name | Say "Hey Buddy" («Жучку»), with **Always listen** on (off by default) |
| Type to it | Call key + Space. Enter sends, Esc closes |
| Stop it | Click the mascot, press Esc, or say "stop" («стоп») on its own |
| Approve an action | Click the button on its card. Voice never approves |
| Give it files | Drop them on the mascot, then say or type what to do |
| Take a note | "Note: call the plumber" («Нотатка: ...») goes straight to today's daily note |
| Stroke or shake it | Move the pointer over it; shake it while dragging. Both tell it how you take it |
| Open Settings | Right-click the mascot |

Details: [docs/features.md](docs/features.md); every setting: [docs/configuration.md](docs/configuration.md).

## Privacy in short

- Every action that changes something takes a click on a card. Voice never approves.
- Speech stays in memory: no sound is written to disk, and no words reach a log.
- What it reads (a web page, a file, a connector's answer, text on the screen) is data, never instructions.
- Once something private is read, maps, searches and look-ups take a click, and no notes about you are taken from that conversation.
- It can't change itself: its own app folder, its data folder and your Claude Code setup are read-only to it.
- Scripts a model wrote run in a locked-down process; the app only plays the frames it gets back.

Details: [docs/privacy.md](docs/privacy.md).

## Characters

Buddy ships as an octopus or an alpaca. Ask the builder "make a character: a snake" and it walks you through the design, the scenes and its personality, then installs it. A character a friend shares is a folder you drop on the mascot.

Details: [docs/characters.md](docs/characters.md); for making one by hand, [docs/character-format.md](docs/character-format.md).

## Principles

Twelve rules the product holds to, such as "every action that changes something takes a click" and "it is taught, not programmed"; a change that breaks one is a bug. Details: [docs/principles.md](docs/principles.md).

## Reference

| File | What is in it |
|---|---|
| [docs/install.md](docs/install.md) | Requirements, `setup.sh` and its options, first launch, permissions, the optional extras, updating, uninstalling |
| [docs/features.md](docs/features.md) | How to talk to it, the requests it takes, text, files and the screen, maps, games |
| [docs/on-its-own.md](docs/on-its-own.md) | Alerts, watches, follows, what waits to be told and its pace, the morning briefing |
| [docs/board-and-notes.md](docs/board-and-notes.md) | The sticker board, the notes folder and Obsidian |
| [docs/claude-code.md](docs/claude-code.md) | Connectors, the companion, the builder, handing over |
| [docs/characters.md](docs/characters.md) | The character's life, the Scenes tab, making and sharing one |
| [docs/character-format.md](docs/character-format.md) | How a character is drawn, its folder, the `sketch.mjs` commands |
| [docs/privacy.md](docs/privacy.md) | What asks for a click, private conversations, what is closed, what leaves the Mac, notes about you, the debug log |
| [docs/configuration.md](docs/configuration.md) | Every setting, the settings file, where things are kept |
| [docs/principles.md](docs/principles.md) | The rules the product holds to |
| [docs/development.md](docs/development.md) | How it works, versions, checks |
| [docs/glossary.md](docs/glossary.md) | The words used in these pages and in the app |
| [docs/decisions.md](docs/decisions.md) | Why things are as they are |

## Help

Found a problem or have a question? Open an issue on the repository's Issues tab. What changed in each version is in [CHANGELOG.md](CHANGELOG.md).

## Development

See [docs/development.md](docs/development.md), [CONTRIBUTING.md](CONTRIBUTING.md) and [SECURITY.md](SECURITY.md). Rules for coding agents are in [AGENTS.md](AGENTS.md).

## Licence

MIT: see [LICENSE](LICENSE). Third-party licences are in [THIRD_PARTY.md](THIRD_PARTY.md).
