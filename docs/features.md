# Features

Start with [the controls](#how-to-interact) or jump to [requests](#requests-and-tools), [files and pictures](#text-files-and-pictures), [games](#games) or [working with Claude Code](claude-code.md).

## Try a conversation

| Start with | Follow up |
|---|---|
| “What’s on my calendar today?” | “How much free time do I have before the first meeting?” |
| “What’s on my sticker board?” | “Mark ‘Book the train’ as done.” |
| “Anything new from my subscriptions?” | “Open the second video.” |
| “Draw an XOR gate.” | “Wipe the drawing.” |
| «Які завдання на сьогодні?» | «А які з них прострочені?» |

For a quiet overview of the day, choose your [briefing topics](on-its-own.md#morning-briefing). For a specific item, ask by title or refer to the update you just heard.

## How to interact

| To | Do |
|---|---|
| Talk to it | Hold the call key (Fn, the Globe key, by default) for a moment, speak, let go: it is sent at once. Or double-click the mascot and speak |
| Call it by name | Say "Hey Buddy" (in Ukrainian «Жучку» or «Привіт, Жучку»), with **Always listen** on (off by default). The name follows the one you give it in Settings |
| Type to it | Call key + Space. Enter sends, Esc closes. (With a call key other than Fn, Space may also reach the app in front) |
| Stop it | Click the mascot, press Esc, or say "stop" («стоп») on its own. Holding the call key while it works stops it at once and listens while the key is down |
| Hush a long answer | Click the mascot: the speech stops, the text stays to be read |
| Move it | Drag it; it stays where you leave it, also after a restart. Or ask ("go to the other screen", "come over to Safari") |
| Give it files | Drop files or folders on the mascot or its cloud, then say or type what to do. A character's folder is offered as a character instead ([characters.md](characters.md#sharing-and-adding-a-character)) |
| Approve an action | Click the button on its card. Voice never approves |
| Stroke or shake it | Move the pointer over it to stroke it; shake it while dragging. Both tell it how you take it |
| Open Settings | Right-click the mascot |

### What to expect when you talk

- **A spoken request ends** after a 1.2-second pause, or when you let go of the call key. The words show as you speak. The Claude session opens as soon as you call, while you are still speaking.
- **Answers are short:** a sentence or two, the answer first. Lists, schedules and numbers come as a card; a well-known person, place or thing may come with its Wikipedia photo. Ask "tell me more" for detail.
- **Spoken requests get spoken replies.** Typed ones get text only, unless **Speak replies to typed requests** is on. Each sentence uses the selected voice for its language. If that voice is unavailable, the reply stays visible and the affected audio is skipped.
- **Once an answer has been said aloud, its words leave the cloud.** A typed conversation, a card, a list, words with a link under them, and anything waiting for a click stay.
- **Words before a tool are spoken when the tool starts** ("Let me look that up"), not saved up for the end.
- **A reply can come in parts:** each part is shown and said after the previous one ends. Speaking to it stops the rest.
- **Before a click is needed,** it says in one short sentence exactly what it is about to do, so the card makes sense. Things that need no click it just does.
- **A slow answer** (over 20 seconds) comes with a chime and waits on screen while you're away, unless the reply itself marked it as not worth waiting for. Once you've been at the Mac long enough to read it, it goes by itself; a click closes it sooner. Only what needs a decision from you has buttons.
- **While it works** for you (a request, a scene you asked for, Whisper writing down your words), its thinking scene plays, whatever tool it uses.
- **Words not meant for it** (you talking to someone else, the television) get silence; it keeps listening. Whether a conversation is over is its own judgement; ending, it plays its goodbye.
- **A card left waiting** (an approval, a question, an offer):
  - It is mentioned once, at the moment its look around judges best.
  - Two minutes later it is settled the safe way: the action isn't done, the question stays unanswered, the offer is "not now".
  - If no look around chose to mention it, the app reminds you after half an hour at the Mac.
- **After an update**, ask “What changed in Buddy?” for release notes. For subscriptions, ask “What’s new on the channels I follow?”
- **If the cloud can't be reached,** it says so and holds the request for two minutes, sending it if the connection comes back. A request with a file is not sent later: ask again once online. The local model is used only when you choose it.

### Ending an exchange or repeating a request

Try “Never mind, forget it” or «Та неважливо, забудь» after a reply. Buddy can acknowledge you with a gesture and stop waiting for more. To remove a saved personal fact, use [Settings → Memory](privacy.md#notes-about-you).

Try “Set a timer for five minutes.” Repeat that request while it is running. Buddy can tell you about the existing countdown. To start a second one, try “Keep that one going and start another five-minute timer.” You can ask “Which timers are running?” at any time.

### The conversation and its length

- **One conversation lives on,** as in Claude Code: a break, a restart of the app or an update doesn't end it. You can start over with **Start a new conversation** or by switching engines. If the saved session is gone, Buddy tells you it lost the thread. [Deleting a personal note](privacy.md#notes-about-you) also starts a fresh chat.
- **Compaction:** Claude Code compacts the conversation by itself once its history passes 70,000 tokens (you can change the figure in the [settings file](configuration.md#the-settings-file)).
  - Its subjects are kept by name and their particulars dropped (addresses, codes, prices, exact times); its last turns are kept word for word.
  - Its [notes about you](privacy.md#notes-about-you) are written at each compaction, never from a [private conversation](privacy.md#private-conversation).
  - A conversation stays private until a compaction after the private read is past its last turns.
- With **Always listen** on, after an answer to a spoken request it keeps listening for a while (a minute by default; **Wait for a follow-up**), so you can go on without calling it again. After hold-to-talk it doesn't: hold the key again.
- With **Always listen** off, the microphone opens only when you call it (the call key, a click), never for a follow-up, which keeps Bluetooth headphones out of call quality: type a follow-up or call again.
- With the language set to Ukrainian and **Always listen** on, an English listener runs alongside just for "Hey Buddy", because the Ukrainian recogniser drops the name.
- If the microphone can't be used (unplugged, taken by another app), it tries again every 30 seconds, and at once when you call it or the Mac wakes. An error is shown only if you had called it.

### During calls and screen sharing

- **In a call outside a screen-sharing demo** (a calling app, or a browser using the microphone): no speech, chimes or sounds, no listening for "Hey Buddy", and alerts show as silent cards. Calling it by hand still works, and its answers then show without being spoken. It doesn't move by itself, but a scene you asked for still plays ("jump on one leg").
- **Sharing or recording the screen** hides Buddy on all displays when capture is detected. To give a demo, right-click Buddy before sharing, open **Settings → Privacy** and turn off **Hide while sharing the screen**. Buddy and its conversation stay visible, including typed input and approval requests. New demo drawings are visible. Direct replies can be spoken during a demo call if speech is on. Typed requests also need **Speak replies to typed requests**. Earlier drawings, stickers and alerts stay hidden. The switch takes effect immediately and stays set until you change it.
- **Reduce motion** (macOS): it doesn't move about by itself: no scenes or gestures you didn't ask for, no running to where it acts.

### Moving between desktops and screens

When you switch desktops, the mascot comes along: it walks in from the side of the desktop it left and stays just inside the edge. When that can't be told, while a scene plays, or with Reduce motion on, it plays its arrival where it stands. With two screens it follows only its own screen's desktop. When its display is unplugged, it comes onto the nearest screen, clear of the Dock and menu bar; stickers left on a missing display show on the screen at hand.

## Everything goes to Claude, with two shortcuts

Every request goes to the conversation, which uses its tools. Two things skip it:

- **Stop:** "stop" or «стоп» by itself ends listening at once, like Esc, and stops a request at work.
- **Notes:** "Note: call the plumber" or «Нотатка: ...» (perhaps after its name) goes straight to today's daily note, offline too. Text that looks like a password is refused. "Take a note" in other words goes to Claude.

## Requests and tools

Which of these take a click, and when, is in [privacy.md](privacy.md#what-asks-for-a-click).

| Area | What you can ask |
|---|---|
| Timers | "Set a pasta timer for 10 minutes", add time, cancel, list. A countdown shows above the mascot; at the end a sound, speech and a card, the chime repeating every few seconds for up to a minute until you click or call it. Timers survive a restart |
| Focus | "Let's focus": a work session followed by a short break. The mascot stays quiet with the minutes left; reminders, screenshot offers and slow-answer sounds wait for the break; meetings and approvals don't |
| Mac controls | Volume, mute, play, pause, next, previous, dark mode |
| Calendar and reminders | "What's on tomorrow?", "remind me to call the bank on Friday at 10", "add a meeting". Creating needs no click unless you [switched that off](privacy.md#without-a-click). Nobody is invited |
| Weather | Now, the coming hours (an hourly chart) and each day up to a week ahead, for the city it knows from its notes (it asks once if it doesn't). A village with its region ("Hallstatt, Upper Austria") is found by Apple's map search. Beyond a week it searches the web |
| Who or what is … | A Wikipedia summary and photo, shown at once |
| Web | Search for anything current (rates, news, prices), with dates checked; read a page |
| Opening things | Apps, links, files, notes, Shortcuts |
| Files | [Search approved folders, cite a passage, compare copies and preview moves](#search-and-organise-documents) |
| Saving | "Save this as a note": a document in its own folder; "remember that …" goes to its notes about you |
| Shortcuts | List and run your Shortcuts |
| Cards and pictures | Agendas, lists, tables, bar and line charts, small custom drawings in its cloud |
| Links | A button under the answer with the site's name for the page the answer is about (news you follow, a search result). Nothing opens until you click |
| Usage | "What did you use today?" or "... this week?" (needs the [debug log](privacy.md#debug-mode)) |
| Release notes | “What changed in this version of Buddy?” or “What version are you?” |

Asked for something it can't do, it offers the [builder](claude-code.md#the-builder).

## Why is my Mac slow?

Ask in any wording ("my laptop is slow, why?", "is anything heavy we could close?"). Claude reads the battery, memory, swap, disk, heat, graphics and the heaviest apps (about two seconds, no admin rights) and names the plain cause. The heaviest apps come as a table: processor, memory, energy impact or graphics, with an app's helpers counted as the app and a lock on what can't be quit.

It can quit an app or stop a background process you agree to: a card shows what is quit and its memory, and you click **Allow**. An app is asked to quit as with Cmd-Q, so it can ask to save; a force quit is a separate card that warns unsaved work is lost. Parts of macOS, other users' processes and the assistant itself can't be quit.

## Maps and Street View

- **Map:** Google Maps in the browser by default (it has Street View), or Apple Maps (Settings → Features → Maps). After a look-up that finds a place, the cloud shows a **Show on map** button.
- **Street View:** asked in any wording ("street view of Tower Bridge", or in Ukrainian «закинемо людинку», "let's drop the little man in", for the last place shown), or a random spot ("surprise me").
  - It looks for the nearest view out of sight, preferring Google's own photos over someone's photosphere, and opens only that view, turned toward the place.
  - If there is none, the map of the place opens.
- **One tab:** with Chrome as the default browser, the same tab is reused. macOS asks once to let the app control Chrome. If refused, each map opens a new tab.
- **What is sent:** see [privacy.md](privacy.md#what-leaves-the-mac).

## Search and organise documents

1. Open **Settings → Privacy → Archive** and choose a folder. Pick **Names only** or **Search and read**, then **until quit** or **until removed**. For one file, attach it to the conversation. Attaching a document grants no access to its neighbours.
2. Ask “Find my proposal about local speech engines.” Buddy can search approved locations with Spotlight. It ranks a sample locally by filename matches and date and returns up to five paths. Search without an explicit location uses archive folders only. A missing result can mean Spotlight missed a document. Try “Check the filenames directly in this folder.” The direct scan checks up to 300 entries at that level.
3. Try “Show the paragraph about memory on page two.” With content permission Buddy can quote a short passage from UTF-8 text or a PDF page and cite the source. It uses local recognition for images and scanned pages. Check extracted numbers against the original. Files over 24 MiB, links, hidden files, blocked paths and offline placeholders are excluded.
4. Ask “Compare these two drafts.” Equal hashes identify exact copies. If the bytes differ, Buddy can show the first text difference on a selected page. Similar text alone cannot establish which draft came later.
5. Try “Propose clearer names for these documents and show me the changes.” Review the source, destination and reason for each move. Only **Move** applies the batch. Buddy carries a file icon and moves the document at drop. Stop to cancel the remaining moves. Ask “Undo the last batch” and review the reversal. Occupied destinations and changed documents stay untouched.

The archive tool supports up to eight folders and up to eight moves per batch inside one approved tree. Use existing destination folders and keep the extension. Undo is in memory until the next successful batch, an archive permission change or quit. Movement must be available. Reduce Motion, for example, prevents the drop.

**Privacy.** Search results and excerpts can reach the conversation provider. No background index is built. The archive uses its own permissions. Existing read permissions, attached files, Builder access and separately approved tools keep their own rules. Revoke a folder to invalidate pending archive results and start a fresh chat. Previously sent material can remain with the provider. If a folder changes identity, revoke it and add it again. macOS can also require permission.

## Response preferences

In **Settings → Memory → Response preferences**, save a short preference such as “For diagnostics, give me the conclusion first.” Saved preferences apply generally. Repeated, consistent feedback about interruptions can suggest a draft here. Review and edit it, then use **Save** if you want to keep it. The draft alone changes no saved settings.

A new request can override saved preferences. Temporary preferences last up to an hour or until quit. Edit or forget an entry to start a fresh chat. Recent notification reactions have their own six-hour window. A single interruption never saves a preference. No extra model call is needed.

## Text, files and pictures

- **"This":** what "this" means is the conversation's judgement.
  - To translate a passage, select it in the foreground app, hold **Fn** and check for **Selected text** above the buttons. Say “Translate this into Ukrainian” and release Fn. The preview keeps the passage you selected even if the original app loses focus.
  - If no preview appears, check **System Settings → Privacy & Security → Accessibility → Buddy**. Electron apps (Obsidian, Slack, VS Code) expose their selection only once asked: the first time you call Buddy over one, it asks that app to turn on its accessibility and reads again while you speak. In VS Code this may switch on its screen-reader mode. Some apps still don't expose a selection; copy the passage yourself and ask Buddy to translate what you copied, or paste it into the typing line. Buddy never presses Copy on your behalf. A selection longer than 20,000 characters is not cut short: Buddy says so and asks for a shorter one.
  - After a translation or rewrite of a selection, Buddy can put the result in its place: it offers a **Replace** button under the answer, or replaces at once when you ask ("put it in place"). It replaces only where the same text is still selected and the app lets its text be changed from outside; otherwise it leaves the text as it was and says why, and the result stays on screen. Nothing goes through the clipboard. Some apps, Electron ones especially, may refuse.
  - When the selection is available but no preview was shown, the conversation can ask to read it with a tool. That requires a click.
  - A request typed or said while the selection or copied text is shown, or a button on that card, sends the text itself; above the answer it then says what it took ("Using the selected text (120 characters)").
  - With the quick judge on, a selection made while it isn't attending may wake it.
- **Clipboard:** the clipboard card can translate, make text more polite, summarise or explain it. Rewrites can replace the clipboard. **Fix grammar** opens a separate local review. Asked in words ("translate what I copied"), Claude reads it after a click and gives the new text. Copies marked private by password managers are left alone; texts over 20,000 characters are refused.
- **Dropped files** get buttons: summarise, translate, explain, save a note. The conversation is told that files were dropped (how many and of which kinds, never what is in them).
- **Screenshots** (off by default): after ⌘⇧4 it shows the new picture and the conversation is told one was taken; it looks only when you ask or click.
- **Looking at the screen:** "look at my diagram", "what's wrong here?", "what is this?". Needs Screen Recording.
  - When you ask, it looks about for half a second (Esc or "stop" calls it off) and takes a picture of the display you're looking at.
  - A stronger model (the conversation’s, or Sonnet if that is Haiku) answers and marks it up: corrections in red, what's right in green, placed on the app's own buttons and lines where it can. The marks move with the window and go when it closes or changes.
  - The picture is kept in memory only, never saved or logged.
- **Hearing what the Mac plays** (off; Settings → Features): "what did he just say?", "what song is this?". It listens visibly for half a second (Esc calls it off), then Whisper on this Mac writes down the last 30 seconds and only the words go to the conversation. Songs are named from their words only. Needs Whisper.
- **Pointing:** "where is the export button?", "help me find the Mail icon", «де …»: it finds the thing by name in the app in front (window, toolbar, menu bar) and in the Dock, walks to it and points by hand. A second lookup checks the control at arrival. Ask for a circle to use a temporary pencil mark instead. Reduce Motion uses a stationary circle. It reads only the names and places of controls, never typed or document text, and opens nothing. Needs Accessibility.
- **Drawing on the screen:** to explain, or when you ask for a picture, it draws on the screen.
  - Lines, arrows, circles, boxes, crosses, underlines, short labels and free-hand paths, red unless it chooses a colour, dashed when it is unsure. The mascot runs there first and draws.
  - The marks stay until you ask it to clean up ("clear that", «прибери»), press Esc, or another app comes to the front; cleaning up, it goes there and wipes them off.
  - While marks show, "clean up" means them, not the stickers.

## Mac care and personal time

Ask “What changed just before my Mac slowed down?” Buddy can bring coarse network changes and sustained CPU, memory, heat or disk observations into a normal conversation. It checks for repeated readings over 90 seconds before calling a trend sustained. A route change alone cannot identify a VPN or DNS fault. Buddy runs no background network probes and makes no automatic repairs. Pressure can pause background drawing and trim older animation frames while idle.

Ask Buddy “How long was I in each app today?” and approve: a small window, **Time in apps**, opens. **Count time in apps** starts off. Pick Personal or Work. Every 15 seconds while tracking, Buddy estimates activity from the foreground app and recent input. Lock, sleep, private apps, gaps and app switches break the uninterrupted interval. Brief visits can be missed. Focus and calendar busy minutes fall within observed activity. Calendar use requires separate selection and existing permission. Overlapping events count once. No measurement establishes productivity.

Daily totals and the longest interval stay local for seven days by default, configurable from one to fourteen. Expand a day to see app totals. Pausing lasts until resume or quit. Disabling collection retains unexpired history. Delete clears both workspaces. The one-time Claude analysis button sends the displayed daily summaries without the app breakdown.

## Local text and clip review

Choose **Fix grammar** on the selection or clipboard card to run macOS spelling and grammar checks. Tick each spelling change you want. Grammar hints are advisory and vary by language. The review skips capitalised tokens and common code patterns. Check technical terms manually. When the original selection and uniform formatting can be verified, Buddy offers replacement. Otherwise use the copy option. A spoken or typed request to rewrite text can still use Claude.

Drop an audio or video file on Buddy and choose **Play with captions**, or ask for captions and approve. A small window plays up to five minutes of the file. Buddy prepares short sections with installed Whisper before playback, so there may be gaps between sections. Choose original captions or an installed English–Ukrainian language direction. No language packs are downloaded. Stop clears the current line. Closing the window, starting a conversation or sharing the screen ends captioning.

## Two research questions

Ask for independent analyses when different sources or questions warrant it. Buddy gathers references through the usual tools. The approval card shows the objective, both questions and each worker’s sources. Each gets one Claude turn, a 60-second timeout and a short answer budget. Workers cannot access files, search the web or launch other workers. They run sequentially under resource constraints. Use **Stop research 1** or **Stop research 2** for one lane. A cancelled worker may leave usage unknown. Ask Buddy to identify conflicts, missing evidence and the total reported worker tokens. The main conversation uses additional tokens.

## Present a PDF

Before sharing, drop a public PDF on Buddy and choose **Show as slides**, or ask to present one and approve. Enter a goal and a time limit and open it. The separate window renders one page at a time. **Resume** starts the countdown. Rehearsal sends the goal and up to 4,000 characters of the current PDF page to Claude only after a click. PDF text can include hidden material, so check the document first. You can type a public cue and choose when to speak it using your selected voice.

Page changes pause the timer and discard annotations made during the session. A return visit counts the page only once. Window moves and display changes require fresh positioning. During detected sharing the private bubble and rehearsal fields are suppressed. Keep **Hide when screen sharing** enabled to hide Buddy as well. Share only the slide window when possible. Closing the window discards the session.

## Battery saver

On battery below 50%, or in macOS Low Power Mode, the keys and the pointer are looked at half as often. Everything still works. **Settings → Advanced** shows whether it is on.

## See Buddy draw

![Buddy draws an XOR gate, tracing the strokes with its pencil.](demo-draw.gif)

This example uses the character player and a sample request. [How drawing and privacy work](privacy.md).

## Games

- **Hide and seek:** "let's play hide and seek", «давай пограємо в хованки».
  - What it says, where it hides and when it gives a hint are its own choice each round.
  - It tells you to close your eyes, sets off two seconds after its words end, and hides behind a window's or the screen's edge with only a little of it showing; click that part to find it. Moving or closing its window gives it away. Esc or calling it brings it out.
  - With **Hide and seek: also behind lines on the screen** on, it can also hide by a long straight line it sees, such as a horizon in the desktop picture.
- **Catch me:** "let's play catch me", «спіймай мене». A simple game for anyone learning the touchpad: it runs over the screen, faster with every catch. A nearly invisible layer takes every click, so a miss opens nothing. Esc or holding the call key ends it; it ends by itself after two minutes.
- **Cards during a game wait.** It says it has something for an adult to answer, and shows them once the game is over, with **Allow** off for a moment so the next click can't approve anything by accident. After a game it stays where it was caught or found.

[All guides](README.md) · [Back to Buddy](../README.md)

### Inspect a shared chat window

Bring the Telegram call or chat window to the front, keep the pointer on its display, then ask Buddy to look. Click once to preview that window locally. Check it for messages you want to keep private, then approve sending that picture or decline. The same flow supports listed Signal, WhatsApp and Messages windows. For a document you are presenting, you can instead bring the original document to the front and ask about it directly. Buddy sees the local window, not a separate copy of the outgoing stream.
