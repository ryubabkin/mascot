# Install

What you need, `setup.sh` and its options, the first launch, permissions, the optional extras, updating and uninstalling. Settings are explained in [configuration.md](configuration.md).

## Requirements

- macOS 26 with Apple's Command Line Tools (`xcode-select --install`; Xcode is not needed)
- [Node](https://nodejs.org) 20 or newer, with npm
- [Claude Code](https://claude.com/claude-code) (`claude`) installed and signed in with a Claude subscription: the assistant uses your login and your usage
- English or Ukrainian: the only languages it speaks and hears

Nothing depends on a particular Claude Code setup or on Obsidian: the assistant brings its own rules, tools and skills. It runs Claude Code with your login, so its conversations are kept with your other Claude Code sessions (`~/.claude/projects/`), and the companion, if you install it, adds three hooks to `~/.claude/settings.json`.

## setup.sh

Make the [signing certificate](#keep-permissions-across-rebuilds-once) first: permissions given to an unsigned build are lost at the next build. Then, in the repository's folder in Terminal:

```bash
sh setup.sh --check
```

says what is there and what is missing, and changes nothing. Then:

```bash
sh setup.sh
```

checks the Mac (Node's version, Claude Code's sign-in), installs the helpers' packages (`npm ci`), downloads the English voice into the data folder (`voices/`, so the project folder can be moved or deleted) and builds the app. A Node or Claude Code found only on your shell's `PATH` (nvm, fnm, volta, asdf) is named in your settings, so the app finds the same one. It needs no `sudo`, asks before each download (Enter means yes for the English voice; the others need y), and is safe to run again.

| Option | Adds | Size and licence |
|---|---|---|
| (none) | The English voice, Kokoro | About 90 MB; Apache 2.0 |
| `--ukrainian` | The Ukrainian voice, Supertonic 3. Without it, select an installed Ukrainian voice explicitly or Ukrainian replies stay silent | About 380 MB; BigScience Open RAIL-M, with use restrictions: the script asks you to accept it |
| `--holos` | HolosTTS Ukrainian voices (see [below](#holostts-the-ukrainian-voices)) | About 310 MB; MIT, personal use only |
| `--whisper` | Whisper, which understands English and Ukrainian whichever language is chosen. About 1 s per request and 800 MB while loaded; it stops after 10 idle minutes. Without it, Apple's dictation hears one language at a time | Homebrew (https://brew.sh), then its `whisper.cpp` and a 570 MB model (large-v3-turbo); MIT |
| `--all` | The Ukrainian voice, HolosTTS and Whisper | |
| `--local` | A local model through Ollama (installed and running): its first model becomes the local engine in your settings | |
| `--yes` | No question before each download | |
| `--check` | Only reports | |

Ukrainian dictation is Apple's: macOS offers its download the first time Ukrainian is chosen.

## First launch

```bash
open Buddy.app
```

The app is **Buddy**; its data folder is `~/Library/Application Support/Buddy/`. On a first launch (no settings file yet) it says where it keeps notes and opens **Settings → General**, whose first section, **macOS must allow**, is there while any permission is missing. **Allowed without asking** lists its [own small actions](privacy.md#without-a-click), all on; **Done** puts the list away, and it stays under **Privacy**.

## Keep permissions across rebuilds (once)

Do this before the first `sh setup.sh`. macOS ties permissions to the app's signature. Without a fixed certificate every build loses Microphone, Speech Recognition, Accessibility, Screen Recording, Calendar and Reminders access, and you allow them all again.

1. Open Keychain Access (find it with Spotlight: Cmd-Space, then type its name), then choose Keychain Access → Certificate Assistant → Create a Certificate.
2. Name `Buddy Signing`, identity type Self-Signed Root, certificate type Code Signing.
3. The build then signs with it. When asked for the key, choose **Allow** rather than **Always Allow**: whatever can sign with it can pose as this app.

## Permissions macOS asks for

The **macOS must allow** list at the top of **Settings → General** shows what is still missing of Microphone, Accessibility, Screen Recording, and Calendar and Reminders, each with what it is for and an **Allow** button. Speech Recognition is listed there only if you refused it: macOS's newer speech engine may never ask for it, and then nothing needs allowing.

| Permission | Needed for | When asked |
|---|---|---|
| Microphone | Hearing you (speech is turned into text on the Mac) | The first call |
| Calendar, Reminders | Meetings and reminders when due, your agenda, creating events and reminders | First use, or **Allow** in Settings |
| Speech Recognition | Turning what you say into text on the Mac, and hearing its name (also with Whisper) | Only if macOS asks; listed under **macOS must allow** only once refused |
| Accessibility | The selected text when you say "this", Esc during a look, pointing at things, media keys | **Allow** in Settings |
| Screen Recording | Looking at the screen when you ask; hide and seek behind lines on the screen. Seeing which windows are where needs none | **Allow** in Settings, or the first look; then quit and open the app again |
| System Audio Recording | Hearing what the Mac plays (only with that switch on) | The first time it starts |
| Automation (System Events, Chrome) | Dark mode; reusing one map tab in Chrome | First use |
| Downloads and screenshot folders | Watching downloads, screenshot offers | First use |
| Documents, Desktop | Only when your notes folder, or a file you ask about, is there (the default `~/Buddy` isn't) | First use |
| Input Monitoring: **not** needed | The call key is read as "which modifier keys are down" (and whether Space, an arrow, a page key or an F-key is down), never what is typed | |

## I see a reply but hear nothing

Check [the voice selected for that language](configuration.md#voice-голос). Try an English question and a Ukrainian one separately. Buddy stays silent if the selected voice is unavailable. If only unsolicited messages are quiet, check [quiet hours, calls and screen sharing](on-its-own.md#in-short).

## Optional extras

### The quick judge (TypeSafe Jev)

Optional, but recommended. The quick judge is TypeSafe's Jev, a fast classifier. With it on, Buddy answers faster and judges better when to speak up:

- Simple requests (sound, playback, a timer, the time) are done in a fraction of a second, with a short line and no conversation turn.
- What a request plainly asks to be told (today's calendar, reminders, the board, the weather, what's new) is looked up while it waits, so the answer takes one turn.
- The tools a rare request needs come with it, and the face reacts at once.
- A selection made while it isn't attending may wake it.

A request waits for the judge about 0.3 s. It works only with the cloud engine.

TypeSafe is a paid third-party API, billed by TypeSafe, apart from your Claude plan. To set it up:

1. Sign up at https://typesafe.ai and create an API key in its dashboard.
2. In Buddy, open **Settings → Connections** and turn on **Quick actions with TypeSafe**. It asks for the key: paste it into **TypeSafe key** and click **Save key**. It is kept in your login Keychain, never in a file; the **TypeSafe key** row stays there, with **Replace…** and **Delete**.

What goes to TypeSafe is listed in [privacy.md](privacy.md#what-leaves-the-mac).

### YouTube subscriptions

Optional and free. Buddy reads your public subscriptions once a day and follows the same channels.

1. In YouTube on a computer, click your picture, open **Settings → Privacy** and turn off **Keep all my subscriptions private**. Anyone can then see them, and your account shows in those channels' subscriber lists.
2. In [Google Cloud](https://console.cloud.google.com), create a project, open **APIs & Services → Library** and enable **YouTube Data API v3**.
3. In **APIs & Services → Credentials**, create an **API key**. Restrict it to **YouTube Data API v3**.
4. In Buddy, open **Settings → Connections → YouTube** and click **Set up…** (or **Settings → Notifications → Add… → YouTube**), enter your handle (`@name`) and the key, and click **Read my subscriptions**. Buddy shows what it would add. Nothing changes until you click **Follow them**.

If a reading fails or comes back empty, nothing is removed.

Without a key, add channels one by one: **Settings → Notifications → Add… → Channel or site**, with the channel's address.

### HolosTTS, the Ukrainian voices

Optional. `sh setup.sh --holos` adds nine preset Ukrainian voices from HolosTTS, run on ONNX Runtime (no Python at run time). Its stress data is built once from ukrainian-word-stress with Python 3.10 or newer, which you install yourself (python.org or `brew install python`; Apple's Command Line Tools bring 3.9), and a temporary install of its packages (about 1.3 GB, deleted after); Supertonic uses the same stress data. About 310 MB.

HolosTTS is MIT, but its preset voices were made from recordings used without their owners' consent: personal use only.

Once installed, the voices show in Settings under **Voice**, marked M or F. Without HolosTTS, you can select Supertonic (with `--ukrainian`) or Apple Lesya. If the selected voice becomes unavailable, Buddy shows the text without speaking.

## Updating

In the repository's folder in Terminal:

```bash
git pull
sh setup.sh
```

then quit Buddy and open it again. `setup.sh` installs any new packages and rebuilds the app. Everything in the data folder (`~/Library/Application Support/Buddy/`) is kept: your settings, what it learned, its scenes and costumes, and the voices. Your notes folder is not touched. When Buddy announces an update, try “What changed in Buddy 1.6.5?” using the version you just heard. You can also read the [release notes](../CHANGELOG.md).

## Uninstalling

1. If you saved a TypeSafe key, click **Delete** beside it in **Settings → Connections**. If you set up YouTube there, click **Disconnect**. Both keys are in your Keychain.
2. If you installed the companion, turn off **Tell me when Claude Code needs me** in **Settings → Connections**. It takes its three hooks out of `~/.claude/settings.json`; nothing else there is changed.
3. If you turned on **Start when I log in**, turn it off in **Settings → General**, or later remove Buddy in System Settings → General → Login Items.
4. Quit Buddy (**Settings → General → Quit Buddy**).
5. Delete `Buddy.app` from the repository's folder, or the whole folder.
6. Delete the data folder, `~/Library/Application Support/Buddy/`: settings, what it learned, voices, the running copy of the helpers.
7. Delete the logs, `~/Library/Logs/Buddy/` and the animation cache in `~/Library/Caches/Buddy/`.
8. Delete the signing certificate: open Keychain Access (find it with Spotlight), search for `Buddy Signing`, and delete it.
9. Delete its preferences: `defaults delete local.buddy` in Terminal.
10. If the builder made copies of a project for you, they are git worktrees: delete them with `git worktree remove` in that project (or delete the folders, then `git worktree prune`).

What stays, unless you remove it yourself:

- Your notes folder (`~/Buddy` by default), with the board, daily notes and its documents.
- Its conversations, kept by Claude Code with your other sessions under `~/.claude/projects/`, until Claude Code's own clean-up removes them.
- Whisper, if `setup.sh` installed it with Homebrew (`brew uninstall whisper.cpp`), and Ollama if you installed it for a local model.
- macOS's permissions for it: remove them in System Settings → Privacy & Security if you like.

[All guides](README.md) · [Back to Buddy](../README.md)
