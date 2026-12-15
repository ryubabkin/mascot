# Decisions

Why some things are the way they are. [AGENTS.md](../AGENTS.md) gives the rules; this page gives the reasons, so a change can weigh them.

## The model decides; code gives facts and borders

What the assistant says, when it moves, which scene it plays and when it speaks up are its own choices, taught in its instructions (`assistant/prompts/`). Code gives it facts (the time, the battery, what is on the screen) and enforces borders (what it may touch, how long a scene may last, what takes a click). There are no phrase lists, fixed waits or clamps: a rule written in code can't adapt to what is happening, and the model can.

## Every change to your things takes a click

Changing your files, sending a message, or running a command outside its sandbox asks on screen, and voice never approves: a misheard word must not be able to do anything. A few things run without a click because they only touch its own things (its stickers, timers, its own folder in your notes) or a Mac control you can undo; [privacy.md](privacy.md) lists them. Three tools that only show or look things up (`open_map`, `WebSearch`, `look_up`) also run without one while nothing private and no web page has been read in the conversation: asking for each map or search made talking to it tiresome, and they can't leak anything until something private has been read.

## What it does, shows and says stay together

When it acts on something (a sticker, a drawing), it goes there and handles it while saying so. A delay between the action, the text and the voice reads as a bug, so the code keeps them in step instead of letting each finish on its own.

## A user interface to Claude Code, not a new agent

The conversation is a Claude Code session through the Agent SDK, using your own Claude Code sign-in. Where Claude Code has a default (its sandbox, its compaction, one conversation that goes on), Buddy keeps it rather than inventing its own.

## One conversation that lives on

There is no new conversation after quiet minutes or a restart: it goes on, as in Claude Code, and Claude Code compacts it when it grows. Its notes about you (`notes.md`) are written at each compaction, so what matters survives.

## Characters are folders, and only two ship

A character is one folder (`character.json`, `character.js`, `character.md`, `scenes/`, `worn/`), the same wherever it is, so it can be shared by dropping it on the mascot. Only the octopus and the alpaca ship: a character based on someone else's creation can't be published here, so such characters are shared privately as folders by whoever has the right to.

## The notes folder is any folder of Markdown files

Not everyone uses Obsidian. The notes tools work on plain Markdown files; the Obsidian skills and its command line are an extra, used only when the folder is an Obsidian vault.

## The quick judge is optional

TypeSafe's Jev does simple requests (sound, playback, a timer, the time) in a fraction of a second, picks tools before a request goes to the conversation, and judges whether a selection is meant for it. It is a paid third-party service, so it is optional (off by default); without it every request goes to the conversation, which is slower but does the same.

## HolosTTS stays, with a warning

HolosTTS is the best Ukrainian voice that runs on the Mac. Its preset voices were made from recordings used without their owners' consent, so `setup.sh` says so before downloading it and offers it for your own use only.

## English and Ukrainian only

The voices, the wake phrase, the date and time words and the instructions are written for these two languages. Adding a language means all of them, not a translation of the interface.

Back to the [README](../README.md).
