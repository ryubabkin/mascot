# Buddy

Buddy is a little pixel companion for **macOS 26**. Talk to it in English or Ukrainian, type a question, or drop a file on it. It answers aloud, shows lists and schedules on cards, and can help you pick up work you left on your desktop.

![Buddy the octopus blows bubbles during a break](docs/buddy-bubbles.gif)

<p>
  <img src="docs/demo-octopus.gif" width="400" alt="The octopus says Hi, I'm Buddy, is asked how many tasks there are today, answers with a list of three, dances, looks Saturn up and shows its photo, then goes to the screen and draws an XOR gate line by line with its pencil, then plays hide and seek behind a window until a click finds it">
  <img src="docs/demo-alpaca.gif" width="400" alt="The alpaca says Hi, I'm Buddy, is asked how many tasks there are today, answers with a list of three, dances, looks Saturn up and shows its photo, then goes to the screen and draws an XOR gate line by line with its pencil, then plays hide and seek behind a window until a click finds it">
</p>

[Get started](#install) · [Explore features](docs/features.md) · [What Buddy does on its own](docs/on-its-own.md) · [Privacy](docs/privacy.md)

## Try a day with Buddy

| Ask Buddy | What happens |
|---|---|
| “What’s on my calendar today?” | See your schedule on a card and ask follow-up questions. |
| “Help me focus for 25 minutes.” | Start a focus session. Buddy holds ordinary interruptions while you work. |
| “What’s still open on my board?” | Review the tasks on your desktop stickers. Move a task along as you work. |
| “Summarize this for me.” | Drop a document on Buddy and ask for the main points. |
| “Why is my Mac slow?” | Buddy checks what’s using resources and helps you decide what to close. |
| “Draw me a diagram on the screen.” | Buddy walks over and draws it stroke by stroke, the ink growing under its pencil. Ask it to wipe it when you’re done. |
| “Let me know when this page changes.” | Set up a watch so you can stop checking the page yourself. |

You can use a plain notes folder or an Obsidian vault. Your [sticker board and notes](docs/board-and-notes.md) stay in files you can open yourself. If you work with Claude Code, Buddy can also [follow coding sessions and hand off tasks](docs/claude-code.md).

## Between conversations

Buddy might read, knit, dress for the weather or draw a new scene. Stroke it with the pointer or give it a gentle shake while dragging. It can learn which activities you enjoy seeing. Whatever it does, you see it happen: it carries and writes stickers itself, draws with its own pencil, and its gestures come with the words they belong to. Choose an octopus or an alpaca, change its voice, or [make a character of your own](docs/characters.md).

You decide what deserves your attention. Set quiet hours, choose topics for a morning briefing, or ask Buddy to follow something you care about. Read about [briefings, alerts and quiet time](docs/on-its-own.md) or [adjust your settings](docs/configuration.md).

## Install

Buddy is a personal project built on Claude Code. You’ll need a Mac running macOS 26, a Claude subscription with Claude Code signed in, Node.js 20 or newer and Apple’s Command Line Tools. Conversations count toward your Claude plan.

1. Follow the [installation guide](docs/install.md) to check requirements, build Buddy and open the app. It covers signing, optional voices and updates.
2. On [first launch](docs/install.md#first-launch), open **Settings → Setup** and review the permissions for the features you want.
3. Hold **Fn**, ask “What can you help me with?” and release. Prefer typing? Press **Fn + Space**.

## You’re in control

- **Stop** by clicking Buddy, pressing Esc or saying “stop” («стоп»).
- **Open Settings** by right-clicking Buddy. Calling it by name requires **Always listen**, which starts off.
- **Review requests** on screen. When Buddy asks for approval, you must click the card. Voice cannot approve it.

Speech audio stays in memory. Claude Code can retain conversation text. See [what leaves your Mac, what is saved and which actions ask first](docs/privacy.md).

## More information

- [Full feature guide](docs/features.md) · [Glossary](docs/glossary.md) · [What changed](CHANGELOG.md)
- [Design principles](docs/principles.md) · [Design decisions](docs/decisions.md)
- [Development and tests](docs/development.md) · [Character format](docs/character-format.md) · [Bridge protocol](bridge/PROTOCOL.md)
- [Contributing](CONTRIBUTING.md) · [Coding agent guide](AGENTS.md) · [Reporting security issues](SECURITY.md)

For questions or bugs, open an issue on this repository. Buddy is an independent project and is not affiliated with Anthropic.

[MIT licence](LICENSE) · [Third-party licences](THIRD_PARTY.md)
