# Configuration

Every setting, the settings file, and where things are kept. Install and permissions are in [install.md](install.md); what each feature does is in [features.md](features.md).

## Where to start

| Goal | Where to go |
|---|---|
| Choose English and Ukrainian voices | **Voice** |
| Set quiet hours, reorder the morning, follow something, or find a missed reminder, feed or video | **Notifications** |
| Switch a feature on: stickers, maps, weather, hide and seek, hearing the Mac | **Features** |
| Connectors, YouTube subscriptions, the TypeSafe key, holiday calendars, Claude Code alerts | **Connections** |
| Control what Claude can see, or show Buddy in a presentation | **Privacy**, and [Privacy and safety](privacy.md) |

## Settings explained

Right-click the mascot. Ten pages in a sidebar. A control says what it does under its name only where the name can't. Defaults are in brackets.

### General (Загальне)

| Setting | What it does |
|---|---|
| macOS must allow | Only while something is missing: each permission, what it is for and **Allow**. After allowing Screen Recording, quit and open the app again |
| Language (English / Українська) | The language of replies and of the app. Without Whisper it is also the only language heard |
| Start when I log in (off) | Adds the app to login items |
| Notes folder (`~/Buddy`) | Where notes, saved documents and the board live: any folder of Markdown files, or an Obsidian vault, which adds its links and skills. Click to choose another. Made on first use, ready to use: `Assistant/` (its own, with `Documents/`) and `Notes/` (daily notes) |
| My rules for Buddy | **Edit** opens `instructions.md`, added to its instructions: your folders' boundaries, how you like things. A change starts a new conversation |
| Daily tokens for its own activity (1,000,000) | 250,000 to 4,000,000. Its looks around, news searches for your follows, checks and counts through your connectors, and the scenes and clothes it draws by itself. Spread evenly over the hours outside quiet hours, one hour's share at a time, so the morning can't use up the evening; a lookup or a count may use what is left of the whole day. A re-read from the cache counts a tenth. Starting the app begins the count afresh. Your requests are never counted |
| Restart, Quit | Restarts or quits the app |

### Character (Персонаж)

| Setting | What it does |
|---|---|
| Character (Octopus) | Octopus, Alpaca, or one you made or added ([characters.md](characters.md)), with a live preview. Each keeps its own name and voices |
| Eyes follow the pointer (on) | It looks towards the pointer while it stands by, sits, exercises, jumps rope or in a puddle, or holds its coffee between sips. Scenes it concentrates on keep their eyes on what they do |
| Name (Buddy; Жучок) | The name in the language chosen in General; also how you call it ("Hey Buddy", «Жучку», «Привіт, Жучку») |
| Personality | A short description of how it talks and behaves. **Reset personality** keeps names, voices and other changes. Shared instructions stay hidden |
| Scenes and clothes | Built-in scenes, scenes it made and clothes it made: [what each list does](characters.md#the-scenes-tab) |

### Voice (Голос)

| Setting | What it does |
|---|---|
| Call key (Fn) | Hold to talk, with Space to type. Fn, right Option, right Command, right Control, or Control + Option, for keyboards without Fn or where macOS uses Fn for something else. The key with another modifier is ignored. A single Fn tap still switches the input source if macOS is set to. With a key other than Fn, Space may also type into the app in front |
| Always listen for "Hey Buddy" (off) | Keeps the microphone on: Bluetooth headphones drop to call quality. Double-clicking the mascot always works |
| Wait for a follow-up (1 min) | Shown while it always listens. 10 seconds to 5 minutes: how long it hears you without its name after an answer |
| Voice (Kokoro af_heart; Supertonic F2) | English: Kokoro voices or Apple voices. Ukrainian: Supertonic voices, HolosTTS voices (if installed, marked M or F; see [install.md](install.md#holostts-the-ukrainian-voices)) or Apple Lesya. Buddy uses the selected voice for each language and skips audio on failure. Apple voices require explicit selection. English names and terms inside Ukrainian sentences use Ukrainian pronunciation for speech only. For sentence openings, Supertonic and Holos prefer common Ukrainian word stress and respect explicit stress marks. Supertonic gets an extra intonation cue for yes-or-no questions. The displayed text stays unchanged. Using both languages can load both local models until a language or voice change or restart. Each character has its own voice; a newly chosen one introduces itself. He or she follows the voice. In Ukrainian the voice's licence forbids medical advice, so it declines that |
| Speed (Normal) | 0.9× to 1.4×, kept for each character |
| Speak replies to typed requests (off) | Also speak those, when the selected voice is available |
| Vocabulary | [Names it should hear and say right](#personal-vocabulary) |

Whisper, when installed, is always used: it understands both languages on this Mac.

### Notifications (Сповіщення)

| Setting | What it does |
|---|---|
| Quiet hours (none) | From and to, by the hour. Nothing unasked: no reminders of its own, no scenes, no remarks. What it held is mentioned when you next speak to it. The same hour twice means none. Timers and alarms you set still ring |
| Show urgent messages anyway (on) | In quiet hours, a call or focus, what you asked to be told (a reminder, a meeting, a wake-up, a page it watches) and a macOS warning it finds urgent still appear, under a big "!", not spoken; one click closes it. Off: wake-ups, pages and its warnings wait until you next speak to it; reminders and meetings come in the usual way |
| How often it speaks up (about every 15 min) | Shown, not set here: Buddy chooses it from your reactions. Ask it to speak up more or less often. A conversation leaves this clock alone |
| Morning briefing (on) | [After your first words](on-its-own.md#morning-briefing) each day. Open **Topics** to drag topics by their handles, switch each on or off, and ask Buddy to add up to eight of your own. **Remove** deletes one of those |
| Following | Each [follow](on-its-own.md#follows) and each folder watched: what it is, how often, when last checked, and "unreachable lately" or "failed lately" if so; **Remove** ends it. **Add…** takes a channel or site (YouTube, Telegram, a blog), your YouTube subscriptions, a topic, something in a connector, or a folder. Channels, sites and folders use no tokens; topics and connectors do |
| Waiting to be told | Why things wait and when the next chance comes. After a failure it says what is wrong and when it tries again; **Try now** ends that wait. **Tell me now** asks for what is waiting. Below: what waits, what was told and what expired. Opening it changes nothing |

### Features (Можливості)

One block for each thing it can do beyond talking: what it does, its options, and what it sends out.

| Setting | What it does |
|---|---|
| Stickers → Let Claude see sticker titles (on) | For conversation and daytime reminders. The automatic morning summary gives counts. [Board guide](board-and-notes.md#reminders-about-stickers) |
| Stickers are on another desktop? | **Bring them here** moves the board to the desktop you are on |
| Maps (Google Maps) | Google Maps or Apple Maps. Only Google Maps has Street View. To find a place, its name goes to Wikipedia, then Apple's map search if needed, and to the chosen map |
| Weather | Your city, saved once a forecast for it came (it goes to Apple Maps and Open-Meteo). **Check it by itself** (off): for the morning briefing and its scenes; the same switch as Weather in the briefing |
| Hide behind lines on the screen (off) | In hide and seek. Needs Screen Recording. Pictures are taken only during a game and never saved or sent |
| Offer help with new screenshots (off) | Nothing is sent unless you accept |
| Hear what the Mac plays when I ask (off) | Keeps the last 30 seconds of the Mac's own sound in memory, captured while another app plays. Asked, it listens for half a second (Esc calls it off), then Whisper writes it down and only the words go to Claude. Not the microphone; its own voice and the apps it never hears are left out. macOS asks once for System Audio Recording; Whisper is needed |
| Tools | **Open** for [slides](features.md#present-a-pdf), [captions for a clip](features.md#local-text-and-clip-review) and [time in apps](features.md#mac-care-and-personal-time), each in a window of its own. Asking for one, or dropping a PDF or a clip on Buddy, opens it too |

### Connections (Підключення)

| Setting | What it does |
|---|---|
| Connectors | Switching one off removes its pending, postponed and delivered news at once. Follow settings and local duplicate fingerprints stay. Losing connectivity alone keeps the queue. Tool changes apply to the next request. **Check now** lists them |
| Quick actions with TypeSafe (off) | The quick judge: simple requests are done in a fraction of a second, the face reacts at once, and a selection made while it isn't attending may wake it. Switched on without a key, it asks for one: kept in your Keychain, never in a file. See [what goes to TypeSafe](privacy.md#to-typesafe-only-with-the-quick-judge-on) and [how to get a key](install.md#the-quick-judge-typesafe-jev) |
| TypeSafe key | There whenever a key is kept, with the switch on or off: **Replace…** or **Delete**, which also switches TypeSafe off |
| Group related news (off) | With TypeSafe on: sends it the headlines of waiting news |
| YouTube (off) | [Follows your public subscriptions](install.md#youtube-subscriptions): once a day it adds new channels and removes the ones you left. More than five gone at once wait for your click. A channel you **Remove** in **Notifications** stays off until **Follow again**. **Sync now** reads the list at once. **Disconnect** deletes the key and keeps the channels |
| Calendars it reads (all) | Events, alerts about them and the count of birthdays come from the calendars in the Calendar app. **Open Calendar** to add one. Turn one off in the list and Buddy skips it, in answers too. Nothing changes in the Calendar app. Holidays to dress up for are chosen separately, below |
| Dress up for holidays (none) | **Add…** one of the calendars on this Mac, **Remove** it, or open Calendar to subscribe to another. Add only public holiday calendars (such as macOS's Holidays). On a holiday the name of that day's all-day event goes to Claude at its looks around, so it can dress for it. Needs Calendar access |
| Tell me when Claude Code needs me (off) | The [companion](claude-code.md): adds three hooks to your Claude Code settings; off takes them out |

### Claude

| Setting | What it does |
|---|---|
| Model (Sonnet) | For the conversation, from your next request on, in the same conversation. Haiku is the fastest; Opus thinks longest and uses the most of your plan. Looks at the screen use the same model, or Sonnet if it is Haiku. How much it thinks first is `cloud.effort` in the settings file (low) |
| Claude runs (In the cloud) | In the cloud or on this Mac. Shown only when a local model is set (`local` in the settings file) |
| New conversation | **Start** begins afresh. Nothing else does, except switching engine, a change to the settings file or your rules, or a conversation that can't be taken up again |
| More → Advisor (Off) | Claude Code's advisor for the conversation: a stronger model it may consult when it chooses. Each time it reads the whole conversation at that model's rates, against your plan, and a spoken reply waits a few seconds. Not on the local engine |
| Builder folders | Where the builder may change files. Add only folders you trust: the project's own hooks and rules apply. Its tasks are listed below, with **Stop** while they work |
| Model (Sonnet), for the builder | Sonnet, Opus or Fable; also the model that writes new scenes |
| More → Advisor (Opus), for the builder | Off, or a model at or above its own, which it may consult for a plan or a hard bug, reading the whole task so far at that model's rates; the task card names it. Off sends none, but an `advisorModel` in your own or the project's Claude Code settings still applies, as in Claude Code |

### Memory (Пам’ять)

| Setting | What it does |
|---|---|
| Response preferences | Up to eight short wishes, lasting or for an hour ([examples](features.md#response-preferences)) |
| What it has learned | Its notes on drawing scenes, its [notes about you](privacy.md#notes-about-you), what its looks learned about how you take it, and your usual pace, each with **Delete**. **Tidy now…** and **Ask with saved notes…** |

### Privacy (Приватність)

| Setting | What it does |
|---|---|
| Folders Claude can read (Documents, Desktop, Downloads) | Read freely besides the notes folder; a file anywhere else asks with a card. Credential folders stay closed whatever is listed |
| Archive | Folders [searched only when you ask](features.md#search-and-organise-documents) |
| Hide while sharing the screen (on) | On all displays during detected sharing or recording. Off, viewers see new replies, cards, typed input and drawings. Direct replies can be spoken during a demo call if speech is on. Earlier drawings, stickers and alerts stay hidden. Disabled when macOS cannot detect capture |
| Apps it never sees or hears | Apps whose windows a look leaves out, whose buttons are never read and whose sound is never kept. Starts with password managers, Keychain and private messages. **Remove**, or **Add an open app** |
| Allowed without asking (on) | A switch for each of its [own small actions](privacy.md#without-a-click), and the connector tools an **Always** on a card allowed, each with **Ask again** |

### Advanced (Додатково)

| Setting | What it does |
|---|---|
| Status | How full the conversation is and when it was last summarised, the model, the local server, the microphone, the helper, Whisper, the battery saver, the version, whether Node and Claude Code are found, the last problem |
| Recent background checks | The last 12, with what came of each |
| Debug log (off) | [What it logs](privacy.md#debug-mode). **Show logs** opens the folder. **View usage…** reads the available local samples for today or the last seven calendar days ([usage measurements](development.md#usage-measurements)) |
| Backup and storage | [Snapshots, export and restore](#back-up-or-move-to-another-mac), and the animation cache |
| Settings file | **Show** reveals `Configuration/config.json` in the data folder ([below](#the-settings-file)). A change there starts a new conversation, once the request or builder task under way has ended. A file that doesn't parse is never written over: Settings says so in red, and the assistant doesn't start until it is corrected |
| Personal folder | **Show** opens the portable part of the data folder, `Personal/` |

**Always on, with no switch:** acting things out with its body; reminders said when due and meetings when its look chooses, with their titles; a slow answer kept until seen when it judges so; a card waiting mentioned once; the selected text when you say "this" (with Accessibility); a look at the screen when you ask (with Screen Recording); stickers on the desktop.

Your Claude Code rules are not a setting: when `~/.claude/settings.json` exists, its deny and ask rules, sandbox settings and hooks apply on top of the assistant's own (its allow rules ask here). If that file can't be read, it goes on without them and tells you once.

## The settings file

Your choices are in `Configuration/config.json` in the data folder, which survives updates; `assistant/config/config.json` in the repository holds only what ships. These keys have no switch:

| Key | What it is (shipped value) |
|---|---|
| `vault`, `readable` | The notes folder and the folders read without asking (set in General and Privacy) |
| `local` | A local model (none; `sh setup.sh --local` sets one up): `url` (Ollama's, `http://127.0.0.1:11434`), `model`, and optionally `configDir` (a Claude Code profile of its own; `~/.claude` if none), `modelFile` (a file whose text names the model, read at each start) and `serverctl` (a script the app runs to start and stop the server) |
| `cloud.parallelJudge` | `true`: with **Quick actions with TypeSafe** on, Claude starts at once instead of waiting about 0.3 s for the judge. Early expressions and quick actions still work; Claude loads a rare tool group itself, one step more in the few requests that need one. `false`: the judge first, with its tool and read hints. |
| `cloud.precomputeCompaction` | `true`: asks Claude Code to prepare the summary of a long conversation in the background, so that you don't wait for it. It may use some extra tokens. `false`: summarised when the limit is reached. The app never asks for a compaction itself. |
| `cloud` | The conversation's models and effort (`claude-sonnet-5-5`, effort `low`; Haiku, Sonnet, Opus ids), Claude Code's config folder (`~/.claude`), and `compactAt` (70,000: past this many tokens of history Claude Code [compacts the conversation](features.md#the-conversation-and-its-length)) |
| `around` | Its looks around: model (`sonnet`), effort (`low`), and `sessionTokens` (32,000 by default). Above this size the next look begins a new session with recent observations and learned notes |
| `builder` | The builder's model ids, `maxTurns` (120) and `maxBudgetUsd` (5) |
| `claude`, `node`, `whisperServer`, `obsidian` | Programs in unusual places; otherwise found in the usual ones |
| `secretPaths`, `secretPatterns` | Closed places: credential folders, shell startup and history files, `.env` files, browsers' data, Keychains, Mail, Messages, `~/Library/Containers` |
| `blockedInVault` | Places in the notes folder left out of everything, copies of their top folder included ("Money 1" beside "Money") |
| `areas` | Folders whose notes don't move out of them, `*` standing for any one folder (`["Work/*"]`: each folder in Work is an area of its own; a note right in Work stays there too). The longest matching entry counts. Kept by `move_note`; none |
| `properties` | The properties a new daily note (`daily`) or document (`document`) starts with, `{date}` for today (`{"document": {"status": "to-review", "created": "{date}"}}`): one-line values or lists; none |
| `board`, `dailyFolder`, `assistantFolder` | The board's note (`Board.md`), the daily notes' folder (`Notes`, unless Obsidian's daily-notes setting says otherwise) and its own folder (`Assistant`) |
| `privateApps` | Apps never pictured or heard, by the start of their bundle id (also edited in Privacy) |
| `surroundings` | Which apps mean a call: `browsers` (their sound helpers) and `callers` (Zoom, Teams, FaceTime, Slack, Discord, WhatsApp, Telegram and the like) |
| `plugins` | The assistant's own skills (`assistant/plugins/conversation`), always loaded |
| `charactersPath` | Your own folders of characters (one path or a list), looked in after those that ship and before the data folder's |
| `vaultPlugins` | The Obsidian skills (`assistant/plugins/obsidian`), loaded only when the notes folder is an Obsidian vault |

## Where things are kept

Buddy uses `~/Library/Application Support/Buddy/` for this macOS account. **Settings → Advanced → Personal folder → Show** opens the portable part, `Personal/`. The Git checkout and installed program have separate lifecycles. The first start moves files from the previous layout and keeps a copy of the small originals under `Backups/Before-layout-…`. Leave Buddy open while it finishes. If both layouts already contain an item, it stops before replacing either copy.

### Back up or move to another Mac

1. Open **Settings → Advanced → Backup and storage**. Choose **Back up now** for a local snapshot or **Export…** to select a destination. Keep the entire dated folder, including `Buddy-v1.json`. Treat it as private. It contains readable personal notes and character scripts.
2. On the destination Mac, install Buddy and choose **Restore…** in the same place. Select that dated folder. Only import a backup you trust. Integrity checks detect damage but cannot establish who made it.
3. Confirm and relaunch Buddy. You can cancel before relaunch. Buddy takes a snapshot of the current profile before switching to the restored one. Open **Backups** to find it. **Restore only…** can recover memory, the selected character or its preferences independently.

Profiles include installed packs, character customizations, generated scenes and costumes, personal features, notes, memory and instructions. Characters referenced from external folders need their original files. Select your notes folder or vault separately and install the required voice models on the new Mac. Account credentials, app preferences, tasks in progress, caches, logs, downloaded models and the external vault are outside the export. Keep a separate backup of the vault. For recovery from an update, preserve the whole support folder before downgrading. A previous app may expect the old layout.

**Clear cache** removes rendered frames. The original characters and saved scripts stay available. Buddy regenerates frames as needed.

| What | Where |
|---|---|
| Machine preferences and paths | `Configuration/config.json` |
| Personal instructions and scene style | `Personal/Instructions/instructions.md`, `Personal/Instructions/art-style.md` |
| Learned notes and their origins | `Personal/Memory/` |
| Installed character packs | `Personal/Characters/<id>/` |
| Character preferences, sketchbook and generated costumes | `Personal/Library/<id>/Preferences.md`, `Scenes.json`, `Costumes/` |
| Disabled scenes and personal features | `Personal/removed-scenes.json`, `Personal/Features/` |
| Conversation reference, timers, watches, wake-ups, follows, pending news and attention | `State/` |
| Board positions, reminder history and earlier board versions | `State/board-places.json`, `State/board-reminders.json`, `State/board-history/` |
| Helper lists, recent activity and handover files | `State/` |
| Voice models and Whisper | `Models/voices/`, `Models/whisper/` |
| Snapshots, older versions of replaced packs and migration copies | `Backups/` |
| Builder workspaces and installed helpers | `builds/`, `runtime/` |
| Companion hook and events | `companion.sh`, `companion/` |
| Animation cache | `~/Library/Caches/Buddy/Films/` |
| Logs and daily usage totals | `~/Library/Logs/Buddy/` |
| Board, daily notes and documents | In the configured notes folder or Obsidian vault |
| The TypeSafe key and the Google API key for YouTube | Your Keychain |
| The conversation | Claude Code's session file under `~/.claude/projects/`, kept as Claude Code keeps it (its own clean-up removes it after `cleanupPeriodDays`, 30 days by default) |

[All guides](README.md) · [Back to Buddy](../README.md)

### Personal vocabulary

Open **Settings → Voice → Vocabulary**. Enter a spelling and optionally how Buddy should say it, select English or Ukrainian and save. Select an existing word to correct it. A project name activates just that project's terms plus general terms. Clear the project name to return to general vocabulary. The active project resets on quit. Choose the project explicitly when switching work.

The editor records the source, last entry or observation time and the number of recent corrections. Pin a short or ambiguous term to include it among general recognition hints. Disable a misleading hint or forget it. Reset asks before clearing every project. Pronunciations are for speech only. The written answer stays intact.

Optional learning starts off. When enabled in a named project, mixed-case identifiers such as MyLibrary from two separate short typed requests can become local hints. Voice transcripts, assistant responses, files and attached selections never train this list. Disable learning to suppress inferred entries. Unconfirmed candidates are limited to 200 and expire after 30 days. Confirmed words remain until removed. The dictionary is stored under Personal/vocabulary.json outside shareable characters. Private conversations and screen sharing suppress personal hints and pronunciation substitutions.

Whisper gets up to 12 names, with a conservative 64 UTF-8 byte ceiling including punctuation. Cyrillic uses more bytes per letter. Apple wake detection retains its own small context so an open microphone session cannot retain a forgotten project hint.
