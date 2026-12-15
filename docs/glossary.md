# Glossary

The words used in these pages and in the app. Words used only in the code are in [development.md](development.md#words-used-in-the-code).

| Term | What it means |
|---|---|
| Conversation | The Claude Code session you talk to, with its tools. One conversation lives on, as in Claude Code: no break ends it, and a restart or an update goes on with it. It ends only when you start a new one, switch engine, or it can't be taken up again. See [features.md](features.md#the-conversation-and-its-length) |
| Compaction | Claude Code shortening the conversation's history once it passes 50,000 tokens. See [features.md](features.md#the-conversation-and-its-length) |
| Engine | What runs the conversation: cloud Claude (Haiku, Sonnet or Opus) through your signed-in Claude Code, or a local model you set up |
| Stage line | A hidden first line of every reply: the scene to play, the face, whether the conversation is over, and whether a slow answer stays on screen. The model writes it; the app plays it |
| Scene | A short animation of the character, drawn from a script: a mood, a pastime, an act (writing a sticker) or one it made up |
| Mood | A scene the app calls by name: idle, listening, thinking, talking, asking, sleeping, error, reading, writing and so on. Every character must have all 26 |
| Pastime | Any scene of the character that the app doesn't call by name: reading, knitting, juggling, fishing. Its body drifts among them between conversations |
| Moment | A goodbye, a celebration (when a reply chooses one), or a timer ending. A scene it made can be given to one |
| Face | Eyes, a mouth and a small sign above its head (?, !, a heart, a drop, a bulb, zzz, a note, a spark), chosen in the stage line or at a look around |
| Reply parts | A reply can come as several spoken messages (the morning briefing, a topic each). Each shows and is said once the one before has been said; anything you say stops the rest |
| Look around | A short look its own session takes at what is going on (sound, the charger, a call, you stroking it, the time it chose). The look chooses a gesture, how the body carries on, what to wear, when to look again and, rarely, words. See [characters.md](characters.md#looking-around-by-itself) |
| Anything unasked, the gate | What it does or says without being asked: a remark, a gesture, a new scene, a reminder. All of it is held in quiet hours, a call, focus and while the screen is shared (the code calls this one border "the gate"); what it held is mentioned with your next request. See [on-its-own.md](on-its-own.md#in-short) |
| Quiet hours | Hours in which nothing unasked comes. Timers and alarms you set still ring |
| Urgent | A reminder, meeting, wake-up or followed page you asked for, or a macOS warning its look around marks urgent. With **Appear if urgent** on, it shows under a big "!" even in quiet hours, a call or focus, without being spoken |
| The day's allowance | The tokens a day for what it does by itself (1,000,000 by default): looks around, lookups, connector checks, unasked scenes and costumes. Released hour by hour outside quiet hours. What you ask for is never counted |
| Card, approval | A small window in the speech cloud that waits for your click: **Allow once**, **For session**, **Always**, or **Always (it says it only reads)** for a connector tool its connector marks as only reading. Questions and offers are cards too |
| Private conversation | A conversation in which something private was read: a file, the selection or clipboard, the calendar, the desktop's windows, the screen, the Mac's sound. See [privacy.md](privacy.md#private-conversation) |
| Sticker, board | A sticker (стікер) is a paper note on your desktop; the board is all of them, kept as a Kanban note. A sticker is never a "note": a note is written to the daily note. See [board-and-notes.md](board-and-notes.md) |
| Note | A line written to today's daily note in your notes folder |
| Watch | A folder the app watches for a while (a download finishing). A web page is a follow |
| Follow | Something followed until you stop it: a feed (a channel, a blog, a newsletter, a releases page), a topic looked up on the web, something seen through a connector, or a web page |
| What waits to be told (the queue) | One ordered list of news and your own things (a sticker due, a calendar change, new mail through a connector, a feed's news). Its looks around tell one at a good moment. See [on-its-own.md](on-its-own.md#what-waits-to-be-told-and-its-pace) |
| Its pace | How often it speaks up when something waits: about every 15 minutes to begin with, changed by its looks around from how you take its remarks |
| Wake-up | A moment the assistant set to come back by itself (to ask how something went). Kept across restarts. Not a reminder for you |
| Morning briefing, topics | A short spoken overview of the day, once a day after your first words to Buddy. Its topics are listed in Settings → Briefing; you can add your own. See [on-its-own.md](on-its-own.md#morning-briefing) |
| The quick judge | An optional fast classifier (TypeSafe's Jev, a paid third-party API) that does simple requests in a fraction of a second and picks tools before a request goes. See [install.md](install.md#the-quick-judge-typesafe-jev) |
| The builder | A second Claude Code agent for longer coding or file work, in folders you add. See [claude-code.md](claude-code.md#the-builder) |
| Hand-over | "Let's continue this in Claude Code": it writes a brief, and Claude Code starts with it in one of the builder's folders, in Terminal or the Claude app, as you click on the card |
| Character, character text | The creature (the octopus, the alpaca, or one you made or added) and its text: names, creature, body, voices, then temper, manner and appearance in words. See [characters.md](characters.md) |
| Worn things, costumes | Hats, sunglasses, an umbrella or a sign it puts on by its own taste. A costume is a body colour and one small piece, made for it when it wants something it doesn't have |
| Sketchbook | Per character: the scenes it made up, the ones taken out with the reason, and its drawing notes |
| Drawing notes | Short lessons it writes for itself after a scene is taken out |
| Style notes | Your own rules for its scenes, in a file in the data folder: how they should look and what they must never show |
| Scene writer, critic | The session that writes a new scene script (no tools), and the Opus session that looks once at six frames and stops what is plainly broken |
| Notes about you | One plain list of short sentences it keeps about you, written each time the conversation is compacted. See [privacy.md](privacy.md#notes-about-you) |
| Your usual pace | Counts of how and when you use it: never what you asked |
| Notes folder | Where notes, saved documents and the board live: an Obsidian vault or a plain folder |
| The assistant's own folder | A folder inside the notes folder (called Assistant by default) that is its own: it writes there without a card |
| Data folder | `~/Library/Application Support/Buddy/`: settings, state and what it learned |
| Call key | The key you hold to talk (Fn by default) |
| Connectors | MCP servers from Claude Code and your claude.ai connectors (Gmail, GitHub and the like) |
| Companion | Hooks that let Buddy tell you when another Claude Code session waits or finishes. See [claude-code.md](claude-code.md#the-companion) |
| Debug log | A log of names, numbers and times only, never words |

Back to the [README](../README.md).
