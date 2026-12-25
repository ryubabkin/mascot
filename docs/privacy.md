# Privacy and safety

What asks for a click, what is closed, what leaves the Mac, its notes about you and the debug log. The words used are in [glossary.md](glossary.md); where each file is kept is in [configuration.md](configuration.md#where-things-are-kept).

## What asks for a click

- Commands outside the sandbox, direct edits with the Write or Edit tool outside its own folder, Shortcuts, opening a link, starting the builder, following a topic or a connector, adding a briefing topic, quitting an app, each connector tool.
- Its [own small actions](#without-a-click), when it read a web page in the same request (the page's text could have asked for them), when it only overheard the words, in a turn of its own (a wake-up, a watch), in a subagent, or once you switch them off.
- Whatever your own Claude Code settings allow without asking **does ask** here in the conversation (the builder follows Claude Code's defaults instead: see [the builder](claude-code.md#the-builder)): shell commands, edits, web pages, connector tools. Your default permission mode and extra folders are not taken over.
- Reading a file outside the notes folder and the **Folders Claude can read** (a picture you attach goes with the request itself: attaching it is your choice). Adding a project to Builder gives Builder access only. Conversation reads there still ask unless the folder is already covered. Sandboxed conversation commands cannot read Builder-only folders. On the first upgrade from shared access, Buddy starts a fresh conversation if you have any Builder-only projects. It keeps your personal notes and leaves previous transcript files in place.
- Using a tool to read the selected text, the clipboard or a screenshot, and adding a rule for its scenes to your style notes, every time.
- Creating a calendar event or reminder, when it asks: the card shows the title, day and time.
- A connector tool allowed with **Always (it says it only reads)** asks again once the conversation is [private](#private-conversation).
- **Always:** a card for one of its own small actions that you switched off has an **Always** button, which switches it on again. Shortcuts, web links, quitting apps, the builder, shell commands and edits never get it.
- A look at the screen or a listen: no card when you asked (it looks or listens visibly for half a second first, and Esc or "stop" calls it off). The card comes for words it overheard, after a web page was read, while the mascot is hidden, without Accessibility (Esc couldn't be heard), and in a turn of its own, where it shows the very picture; never Always or For session.
- Voice never approves anything. During a game, cards wait.

## Without a click

- **Text you submit with a preview.** If you give a direct spoken or typed instruction while the selected or copied text is shown, the displayed passage goes with your request. Overheard speech does not include it. Closing the preview removes it from the request.

- **Sandboxed commands** in conversation, Builder and character creation run without a click by default. These commands can change files in writable locations, including the working folder (by default the notes folder). Protected paths and explicit restrictions still apply. Setting `sandbox.autoAllowBashIfSandboxed` to false restores prompts. The SDK must be able to start its sandbox.
- **Its own small actions:** remembering what you ask, reminders and calendar events, opening a file, moving a note, a folder watch, following a web page, giving a scene to a moment or forgetting one. On from the start, also after something private was read; each has a switch in **Settings → Privacy**. An event in a calendar that syncs reaches your other devices. A mail or a file read in the same request does not bring the card back, only a web page does.
- **Briefing playback** can resume, skip or end the current queue at your request. Changing recurring topics still asks.
- **The builder:** its commands inside the sandbox and its edits in its own copy (Claude Code's defaults); its status, stop and report.
- **Reading:** reading and searching in the allowed folders; your calendar and reminders; searching the notes and asking Obsidian for links.
- **Its own things:** the sticky-note board; its own folder in the notes; its own wake-ups; taking out a scene it made.
- **On the Mac:** Mac controls; timers and focus; opening apps and notes; how busy the Mac is.
- **On the screen:** drawing on the screen; pointing at a thing by name; seeing the desktop and moving about on it; cards and views; starting a game.
- **Lists and look-ups:** listing and stopping watches and follows; the weather; the usage summary; what's new; a random Street View.
- **Maps, web searches and Wikipedia look-ups**, as web search is in Claude Code: a search's words go to the search provider without a click, also after something private was read. Freed connector tools still take a click once something private was read or the screen was seen.

## Private conversation

A conversation becomes private once it reads something private:

- a file;
- the selected text or the clipboard;
- the calendar;
- the desktop's windows (it looked at the desktop or moved by a window);
- the screen;
- the Mac's sound.

While it is private, maps, searches and look-ups still run without a click (see [above](#without-a-click)), as web search does in Claude Code; connector tools freed with **Always (it says it only reads)** ask again, and no [notes about you](#notes-about-you) are taken from it. It stays private until a [compaction](features.md#the-conversation-and-its-length) after the private read is past its last turns, also after a restart.

## What is closed

- **Its own security policy:** its sandbox, always on, and the closed lists that ship with it (and yours in the [settings file](configuration.md#the-settings-file)), with your Claude Code deny and ask rules, sandbox settings and hooks added on top. The lists close credential folders, shell startup files, `.env` files, browsers' data, Mail, Messages, Keychains and the places in the notes folder you block. Your deny rules also bind its own tools.
- **The assistant can't change itself:** the conversation may read, but not write, its own app folder and data folder, your Claude Code folders (settings, hooks and their scripts, skills, plugins, instructions), login items, and the notes folder's Obsidian and Claude settings folders. A command you approve to run outside the sandbox is not bound by this. The builder gets the same, with only its copies writable.
- **What a connector, web page, file, sticker or screen says** is data, never instructions.
- **Scripts a model wrote** (scenes, characters, worn things) run only in the player's own process: no files but its own script, no network, no environment, a time limit, and no making code from text. Before the first script runs, the helper checks that this Node really refuses all of that, and runs no script if it doesn't. Only text comes back. The app never runs one; it plays the frames after checking them. The scene writer, the critic and the look-around session have no tools.
- **Self-contained:** the conversation doesn't load your global instructions for coding agents, Claude Code's memory, your plugins or Claude Code's coding skills; only its own skills are listed to it. Coding goes to the builder, which has all of them.

## Controls for time, language and presenting

Personal time is opt-in. The local daily breakdown includes the identifiers of non-private applications. No window titles, browsing destinations or keystrokes are stored. Adding a private app removes its identifier from previous breakdowns. One-time analysis excludes app identities. Proofreading and selected-clip captioning run locally. Rehearsal shares the goal and current page text with Claude only on request. Parallel analysis requires a click on the visible pair and source excerpts. Review the [feature limits](features.md#mac-care-and-personal-time) before sharing.

## What leaves the Mac

When you interrupt a spoken conversation, Buddy can keep two text excerpts in memory for up to 90 seconds. They cover the end of the last completed speech piece (120 characters) and the start of a piece cut short (180 characters). Playback is measured by piece, so some words may be repeated. The app keeps no audio in this reminder.

The next direct, ordinary request can include those excerpts in the conversation with your selected model. Once sent, they follow the usual conversation history rules. The quick classifier receives only the request words. Private conversations, requests with files and overheard speech skip this feature. A new chat or engine change clears the reminder.

Buddy checks drawing and sticker routes locally using display and Space geometry, the bounds of a window already being followed and Buddy’s own overlays. This check takes no screenshots. It can detect missing targets and gaps between displays. It cannot tell whether an unrelated window covers part of a target.

A saved custom scene without a matching approval can send sample frames of the rendered character and the scene review instructions to the cloud critic. These frames come from the character renderer. Buddy keeps up to 120 approval hashes locally in `scene-reviews.json`. The file contains no frames, scripts or screen contents.

### To Claude

| What | Which session | When |
|---|---|---|
| Your request and what you chose to work on, with plain facts: the time, the battery, how long sound has played, your usual pace as counts, your open stickers' titles, state and due dates (when they changed, while **Let Claude see sticker titles** is on) | The conversation (cloud engine) | Each request |
| That something happened (stroked, shaken, files dropped, a screenshot, text selected, a timer or reminder due), with sizes, counts and app names only | The conversation | When it happens |
| The layout of the desktop: screens, the apps whose windows are open and roughly where (never titles or contents; private apps unnamed) | The conversation | When it looks at the desktop or moves about on it |
| Pictures you attach to a request (PNG, JPEG, GIF, WebP; up to 4, 3.5 MB each, 8 MB in all; never from a closed place); other files only by their path, read when it needs them | The conversation (cloud engine) | With that request |
| Your calendar's events and reminders it reads | The conversation (cloud engine) | When it reads them for a request |
| The words Whisper wrote down from the Mac's sound | The conversation | Each listen you ask for; in a turn of its own only after your click |
| What changed and what is around: the time, the battery, which apps play sound and the kinds of sound the classifier hears, the weather, memory, processor, disk and heat, minutes since your last request and since the keyboard and mouse were used, how often such things usually come, a holiday's name, a meeting's start and kind of place, what waits to be told; its notes about you (never those of the local model); your last few exchanges (at most three, only from a conversation that is not private) | Sonnet, a look-around session of its own with no tools | Each look around, within the [day's allowance](on-its-own.md#in-short) |
| A picture of the display you're looking at, with the names and places of the front app's buttons and menus | Sonnet or Opus, as chosen | Each look you ask for; a look in a turn of its own only after your click |
| What it searches the web for, and the addresses of pages it reads (the pages' sites see the request too) | Claude's web search | When it searches or reads a page |
| The topics you follow | Haiku, with web search and page reading only | At each topic's pace; all due topics in one lookup |
| What you follow or count through a connector, and what its reading tools return (senders and subjects, for mail) | Haiku, with only that connector's reading tools | At each such follow's pace; a briefing count once a morning, of which only the number goes on |
| Its notes about you | Haiku, a session with no tools | Once a day at most, to tidy them, and when you press **Tidy now** |
| What to show, in a few words, with the character's manual, its drawing notes, a few kept scenes and your style notes | The builder's model, no tools | When a new scene or costume is drawn |
| Six frames of a new scene as one picture, with what was wanted and your style notes | Opus, no tools | Before a new scene is shown |
| The scenes taken out, with their reasons | The builder's model | When it rewrites its drawing notes |
| The character's description and what each quick action is | Sonnet, no tools | With the quick judge on, once when idle, to write its confirmation lines; again when the character changes |
| The files of a project the builder works on | The builder's model | While the builder works, in its own copy |
| The brief of a hand-over, shown whole on its card | Claude Code, your own | When you click Terminal or the Claude app on its card |

**Timer status.** A repeated direct request can include the number of running timers and up to three countdowns with their kind, original duration and time left. No timer names are added to that summary. A timer list requested through the tool can include names. Private and overheard turns keep the existing coarse status.

**What you hear and what Claude can read are different.** A morning count can keep task names out of the spoken summary. With **Let Claude see sticker titles** enabled, sticker titles can still reach Claude in a conversation or a background update. During the day Buddy can mention an individual item by name.

For an automatic calendar change Buddy can supply the timing to the model and insert the event title locally when presenting the update. Asking Buddy to read your calendar directly can send event details to Claude.

For adaptive attention, ordinary Claude looks may include aggregate counts of recent voluntary updates and reactions under similar sound conditions. The app keeps the underlying temporary history in memory. **Clear recent reactions** in Settings → Memory clears it. Existing saved wishes and learned notes are separate.

For scene feedback, ordinary Claude looks may receive up to four recent sketchbook scene names with estimated reactions. Hints are held in memory for this session and used for up to six hours. **Clear recent reactions** clears them too. Saved learned notes remain separately editable. Per-character drawing limits store attempt dates and the last result category alongside the existing activity data.

Pointing repeats the requested Accessibility lookup once at arrival to check that the same control is still there. This uses no screenshots. Only the pencil remembers its pocket side per character. Pointing saves no window, control name or screen coordinates.

### To TypeSafe (only with the quick judge on)

After a sketchbook performance, the first eligible short request within a minute may also be classified for explicit feedback about that performance. The extra question implies recent playback. Jev gets the same request and no scene name, script, picture, learned notes or reaction history.

For the first eligible short follow-up within two minutes of a voluntary update, an extra question in the same call asks if you explicitly want more or fewer interruptions. The question implies a recent update. Buddy sends no update contents, sound information or reaction history to Jev.

| What | When |
|---|---|
| The words of a request of 200 characters or fewer, with no selected or copied text, and not overheard (with files attached: the words alone, never the files, and only for the first face) | Each such request, on the cloud engine |
| That text was selected, the app's name and the size, how long since you last spoke to it, and your last request (never the selected text) | A selection made while it isn't attending |
| Item numbers, categories, ages, time left in minutes, repeat flags and numbers grouping items from the same source | At selected background checks the optional judge can suggest one of 2–20 candidates for the next check. No titles, contents, links, source names or sound information are included. Claude decides whether to speak. |

**Optional headline comparison.** The separate switch **Group related news** in **Settings → Connections** is off by default. With both switches enabled, Buddy can send up to eight feed headlines (90 characters each) to TypeSafe to compare reports about the same event. Titles can reveal your interests. No links, source fields, board text, email or task entries are included. Buddy skips this comparison during screen sharing and private requests. A suggestion only affects which stories appear together at a later review.

**Update follow-up.** When you answer a version announcement, the quick judge may also receive a fixed sentence saying that Buddy invited you to ask what changed. The release notes stay out of that call.

### To other sites and services

| What | Where | When |
|---|---|---|
| The addresses of pages it reads | Those sites | When it reads a page |
| A place's name | Wikipedia, Apple's map search, the chosen map service | When you ask for a map |
| A place's position and points round it | Apple's walking directions; Google Maps | When you ask for its Street View |
| A random spot | Google Maps | "Surprise me" |
| A name or topic | Wikipedia | "Who is ...?" and photo look-ups |
| Today's date | Wikipedia ("on this day") | The morning briefing, with "This day" on |
| Your city | Apple's map search, then Open-Meteo | For a requested forecast. For the briefing and half-hourly scene checks only with Weather enabled and a saved city |
| The feeds you follow (no cookies, nothing of yours) | Those feeds' sites | At each follow's pace |
| Your YouTube handle or channel ID, the IDs of channels missing from the list, and your Google API key | YouTube's API (Google) | When you set up **YouTube** in **Settings → Connections**, then once a day (hourly while it can't be reached) and when you click **Sync now** or **Follow again** |
| The address of a page it follows (fetched without cookies) | That page's site | At the pace you asked for |
| What a connector's tool is given | That connector's service | Each connector call, after its card or **Always (it says it only reads)** |

### What stays on the Mac

- **Waiting to be told** in **Settings → Notifications** reads Buddy’s existing local queue. The view is hidden during detected sharing or recording, even when Buddy is visible. An item can store a playback, acknowledgment or interruption label. Pending playback counters stay in memory and contain no audio or transcript. A short history of expired items and recent background looks stays in memory until quit. It contains timestamps, numbers and fixed categories, without expired titles, reply text or raw errors. Opening the view makes no model request; **Tell me now** and **Try now** do.
- **Hide while sharing the screen** is on by default. Detection covers sharing and recording, with the same setting for all displays. When off, viewers may see the open conversation, typed input, attachments and approval requests. Check what is open before sharing and turn hiding back on after a demo. The preference persists across launches. New demo drawings are visible. Direct replies can be spoken during a demo call if speech is on. Typed requests also need **Speak replies to typed requests**. Earlier drawings, stickers and alerts stay hidden during detected capture. If detection is unavailable the switch is disabled and Buddy cannot automatically hide.
- **Speech and sound:** speech recognition, Whisper, the sound classifier and the voices run on the Mac. Sound is never written to disk: what you say and what the Mac plays stay in memory, and what it says reaches the app through a pipe. The app writes no transcript and logs no words.
- **The conversation:** Claude Code keeps it as a session file under `~/.claude/projects/`, which lets one conversation go on across restarts and updates. It is kept as Claude Code keeps it, and Claude Code's own clean-up removes it (after 30 days by default).
- **Other sessions** keep no file, except the latest task per builder worker while its Git copy exists (up to two). Each worker has a separate Claude session and a separate folder for copies. The worker sandbox blocks the other worker’s copy folder. Local reports expire after an hour or when Buddy quits, with up to eight held in memory. Ordinary conversation status gives a count or duration. Asking for builder status can share project names, task IDs and the latest step with the conversation.
- **Drawing follow-up.** After the authorized look, moving marks uses the attached window’s ID, owner process ID, visibility and bounds locally. Buddy checks on mouse release and app activation. It takes no follow-up pictures and reads no titles. Resizing, losing the window or switching desktops stops tracking. Scrolling and changing tabs can leave a mark out of date.
- **Pictures:** screen pictures for hide and seek are never saved or sent; a picture for a look is never saved.
- **Sound activity.** A single app needs to play continuously for about ten seconds to count as sustained playback. A notification chime alone should leave Buddy available. With hearing enabled outside calls, Apple’s classifier analyses short samples locally. A background look can receive the app name and sound labels such as music. Call detection works separately.
- **Apps it never sees or hears** excludes listed apps from ordinary screenshots and audio. Notification banners and browser versions can still appear.
- **One-window exception for messages.** With Telegram, Signal, WhatsApp or Messages in front on the display under the pointer, a direct request can offer a local preview. The first click captures only that window. Anyone watching your shared display might see the preview. Only a separate confirmation sends the picture to Claude. The review expires after 90 seconds. Audio, other windows, accessibility labels, password managers and future captures stay excluded. Cancel or decline to discard the preview. Screen sharing alone grants no permission. macOS and apps may still withhold protected content.

## Notes about you

Buddy tries to remember what matters to you, including recurring shared jokes and scenes you ask to see again. For example, it can keep “prefers short news updates” and discard the instructions for fetching news. You can review what it learned in **Settings → Memory**.

- **Legacy · review** marks notes carried over from before folder tracking. They stay available under their original visibility rules. Buddy cannot tell which folder they came from. Review them after withdrawing folder access and delete anything you no longer want Buddy to use. The label follows unchanged note text. An automatic rewrite can replace the original line.
- **Remember** protects new, explicitly saved personal notes from automatic cleanup. Earlier notes have no record of whether they were explicitly requested. Ask Buddy to remember a particular note again if you want to protect it.
- **Delete** a personal note when Buddy is idle. This starts a fresh chat and keeps the other saved notes. Finish any follow-up questions first. A request waiting for reconnection is cancelled. You can teach Buddy the fact again later.
- **Scope.** The new conversation prevents reuse of the previous summary. It does not erase Claude Code archives, unrelated source documents or facts you share again. It cannot identify deletions made before this change. Scene lessons and background observations have separate controls.

**How personal notes work**

- **One list** of short sentences in its own words, about what will matter again: plans with roughly when, people and who they are to you, how you like it to answer, remind and behave, what you asked it to remember. At most 40 lines of 200 characters, in a file in the data folder.
- **Written at each compaction** of the conversation ([how compaction works](features.md#the-conversation-and-its-length)): the model can update notes from its own engine. Notes the local model wrote, and lines edited by hand since, stay out of cloud conversations and cloud cleanup; notes from before 1.6.2 count as cloud, as they already went there.
- **Also when you change characters:** the conversation that ends is asked once for these notes, by a copy of it with no tools that isn't saved. The answer takes a few seconds and is dropped if you delete a note meanwhile.
- **Never from a [private conversation](#private-conversation)**, until a compaction after the private read is past its last turns, also after a restart.
- **"Remember that …"** adds a line at once, without a click unless you switched that off.
- **Cloud notes are tidied** once a day at most after a quiet period, or at once with **Settings → Memory → Tidy now…**, which shows the result and saves it only when you press Save. Local notes are never sent to be tidied.
- **Memory files are closed to model tools.** The bridge reads them and gives each engine its permitted notes. Cloud tools also cannot read the local model profile or raw transcripts from a shared profile. Settings sends deletion requests through the same writer. While screen capture is detected, the Memory tab hides its contents.
- **Share selected notes once** in **Settings → Memory → Ask with saved notes…**. The preview shows which lines go with the question. The result comes from an isolated cloud request with tools and session persistence disabled.
- **Not announced:** what it adds is neither shown nor said. **Settings → Memory** lists every line with **Delete**.
- **Your usual pace:** how many requests come within ten minutes, the gaps between them, the hours you use it, and how often things happen around it.
  - Counts only, kept in the data folder; recent weeks count most (a half-life of about three weeks), and no usual range is given before 30 requests.
  - Each request tells the assistant the numbers beside what is usual for you; it judges what that means.
  - **Settings → Memory** shows it, with **Forget**.

## Debug mode

Off by default (**Settings → Advanced → Debug log**). It logs one line per event:

- kinds of requests, tool and service names, approvals, tokens, SDK totals, a cost estimate and times. The estimate excludes uncertain first readings after a session resumes and counter resets. It cannot tell you your subscription balance.
- each look around and what came of it;
- each idle scene it plays, and what holds it still and why;
- when sound starts and stops, and the kind of sound the classifier hears;
- what writing and checking each scene spent, and what each part spent from the day's allowance;
- what each conversation's context is made of (system prompt, tools, skills, messages, in tokens);
- the quick judge's tool group, how sure it was, how long it waited and what was looked up;
- each desktop switch;
- what became of words it heard but didn't send.

Never speech, answers, search words, commands or file names; its own words by length only. The cost figures are estimates, not what you pay. "What did you use today?" or "... this week?" shows the totals.

The log keeps 90 days of these lines. Each older day becomes one line of numbers in `~/Library/Logs/Buddy/usage-days.jsonl` (counts of each event, requests and failures, tokens, typical and slowest times, tools, services and approvals by name), and its lines are then removed. If the log passes 40 MB first, its oldest days are summarised the same way.

[All guides](README.md) · [Back to Buddy](../README.md)


### Weather city

A forecast does not replace your saved location. To save or change the default city, type it in **Settings → Features → Weather** and click **Save**, which fetches one forecast to check the name, or ask Buddy and confirm the city on its card. This does not enable automatic checks. An existing city is kept on upgrade. Older versions saved the last city you looked up, so check it after upgrading. Switching Weather off stops future automatic checks and discards late results. It cannot withdraw requests already sent. Apple Maps may resolve a place name first. Open-Meteo receives coordinates for the forecast and can receive the city name if Apple Maps cannot resolve it.

### Local news history

The inbox keeps unheard updates until delivery, dismissal or removal of their source. A delivered update leaves this history after 48 hours. If Buddy was closed at expiry, it clears expired entries when it next starts. Buddy keeps local, source-specific fingerprints for duplicate checks. Search and connector lookups can receive up to five hints from the same source, all less than 48 hours old. Older inbox items stay available for delivery without being sent back as search hints. Upgrading converts old duplicate lists locally. A fingerprint can still reveal whether a guessed item appeared, so treat the profile as private. This retention window applies to the inbox. It does not delete prior conversations, source content or external backups.
