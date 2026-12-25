# Decisions

Why some things are the way they are. [AGENTS.md](../AGENTS.md) gives the rules; this page gives the reasons, so a change can weigh them.

## The model decides; code gives facts and borders

What the assistant says, when it moves, which scene it plays and when it speaks up are its own choices, taught in its instructions (`assistant/prompts/`). Code gives it facts (the time, the battery, what is on the screen) and enforces borders (what it may touch, how long a scene may last, what takes a click). There are no phrase lists, fixed waits or clamps: a rule written in code can't adapt to what is happening, and the model can.

## The morning order belongs to the user

A briefing has a saved order so the user can interrupt a topic, ask for detail and return to the next one. The app keeps the position. The model chooses the wording. Morning counts keep the overview short. A daytime reminder needs a name so the user knows what to act on.

The [daytime queue](on-its-own.md#what-waits-to-be-told-and-its-pace) tracks individual items even when several share one announcement. Preparing a line, reading the queue and submitting the briefing opening are different from presenting an item. This distinction keeps skipped items available and prevents a repeating sticker from monopolising the next update.

## Every change to your things takes a click

Changing your files, sending a message, or running a command outside its sandbox asks on screen (except its [own small actions](#its-own-small-actions-are-allowed-from-the-start)), and voice never approves: a misheard word must not be able to do anything. A few things run without a click because they only touch its own things (its stickers, timers, its own folder in your notes) or a Mac control you can undo; [privacy.md](privacy.md) lists them. Three tools that only show or look things up (`open_map`, `WebSearch`, `look_up`) also run without one, as web search does in Claude Code. They once asked after anything private had been read, but in one conversation that lives on that meant asking for nearly every search; a search's words may now carry private text to the search provider without a click.

## Its own small actions are allowed from the start

Asking Buddy to remember something and then being asked whether it may was a click with no choice in it. So the actions that stay among your own things and can be undone (`ownActions` in `app/Mac/Connectors.swift`) are allowed from the start, shown on the first launch and switched in Settings. The price is that a misheard request can write a note or an event. Three cases keep the card, because the words may not be yours: a web page read in the same request, overheard speech, and a turn of its own.

## Whether to announce a meeting is Buddy's choice

Its looks chose only when to say a meeting, so "don't mention meetings while I'm on vacation" could be remembered and still not be followed. A switch with an end date would have covered that one case. Instead its looks read its notes about you and may leave a meeting unsaid (`meeting="no"`). The announcement 5 minutes before stays for when no choice was made.

## What it does, shows and says stay together

When it acts on something (a sticker, a drawing), it goes there and handles it while saying so. A delay between the action, the text and the voice reads as a bug, so the code keeps them in step instead of letting each finish on its own.

## Physical contact makes an action legible

Walking to a drawing and revealing the finished picture leaves the user guessing who drew it. The model chooses what to do and how to express it. The app keeps the contact point and the visible result in step. For drawing, one position along the stroke determines both the pencil tip and the end of the ink. For dragging or pulling, one grip position determines where the object goes until release. A gesture may accompany the work. The work must still be visible when the model chooses no extra gesture.

A drawing is explained while it is drawn, as a person at a whiteboard would. The conversation gets its receipt as soon as the first ink shows, told that the drawing is not finished, and goes on talking while the strokes go on. Until then, and for a wipe, Buddy waits. A drawing cut off after the receipt is told with the next request, once. A stop, lost stroke or timeout before it leaves completion unconfirmed. For a temporary circle, the display time starts when the circle is complete.

Check the beginning, middle and end. Before contact the object stays put. During contact a pause must freeze both sides of the interaction. After release the object stays where Buddy left it unless a force such as gravity keeps it moving. With Reduce Motion, when Buddy cannot appear, or if interrupted, preserve the actual outcome and clear any temporary pose or grip.

## A user interface to Claude Code, not a new agent

The conversation is a Claude Code session through the Agent SDK, using your own Claude Code sign-in. Where Claude Code has a default (its sandbox, its compaction, one conversation that goes on), Buddy keeps it rather than inventing its own.

## One conversation that lives on

There is no new conversation after quiet minutes or a restart: it goes on, as in Claude Code, and Claude Code compacts it when it grows. Its notes about you (`notes.md`) are written at each compaction, and when another character ends the conversation, so what matters survives.

### Forgetting a personal note

Old conversation summaries can paraphrase deleted information. Blocking the original string alone would miss those paraphrases. A fresh conversation on deliberate deletion avoids keeping a second list of forgotten facts. This trades continuity of unfinished chat for reliable removal of the old conversation as a source. The user sees the consequence in Settings. Independent notes remain available.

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

## Replace by voice needs no click

`replace_selection` is pre-approved (the maintainer's decision, 2026-12-17): "put it in place" said to Buddy is the instruction, as the Replace button is. It replaces only text read in that conversation, only where the same text is still selected in the same place and the app allows the change, and never through the clipboard. Words perhaps not meant for it, or a turn about something the app noticed, only offer the button. A web page read earlier in the conversation doesn't stop it: the user's own words in the request decide (the user's call, 2026-12-17).

## Notes from before the origin index count as cloud

Since 1.6.2 each note records which model wrote it, and cloud conversations see only cloud notes. Lines written before that have no record. They count as cloud (the maintainer's decision, 2026-12-17): each was given to every cloud conversation held since it was written, so for anyone who used the cloud nothing newly leaves the Mac, and a cloud user's Buddy keeps what it knew. An index that existed and is later lost or damaged leaves every line local.

## The look session starts anew after a restart

Going on with it would save its first request after a restart (about 10,000 tokens each time). It would need the session on disk, and only the conversation and the builder's last task may be there: what is around the user is seen and forgotten. It gets its recent observations and learned notes instead.

## Reading goes the reader's way

1.6.14 had every character read from screen left to right, so that the eyes moved as ours do. With the book on its lap and its face to us that looked mirrored: its eyes and pages went against its own left and right. Since then a reader facing us goes from screen right to left and turns its page to screen right; one beside a book that stands open to us, like the alpaca, still goes our way. `sketch.mjs` tells them apart by where the book's spine is.

[All guides](README.md) · [Back to Buddy](../README.md)
