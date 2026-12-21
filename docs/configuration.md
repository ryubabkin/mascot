# Configuration

Every setting, the settings file, and where things are kept. Install and permissions are in [install.md](install.md); what each feature does is in [features.md](features.md).

## Where to start

| Goal | Where to go |
|---|---|
| Choose English and Ukrainian voices | [Buddy](#buddy-the-characters-name) |
| Reorder the morning or turn a topic off | **Briefing → Topics, in order** |
| Find a missed reminder, feed or video | **Follows → News queue** |
| Show Buddy in a presentation | Turn off **Hide Buddy while screen sharing** before sharing. Your conversation can be visible. |
| Control which information leaves your Mac | [Privacy and safety](privacy.md) |

## Settings explained

Right-click the mascot. Five tabs: **Settings** (Основне), **Briefing** (Огляд), **Scenes** (Сцени), **Follows** (Підписки) and **Memory** (Пам'ять). Explanations are tooltips on the controls. A click on a section's title opens or closes it, as on the folded lists inside; the window is as tall as what is open. Defaults are in brackets.

### Settings tab (Основне)

From the top: **macOS must allow** (only while something is missing), the language switch, then Setup (open at a first launch), General, Buddy (named after the character), Features and Advanced.

#### macOS must allow

| Item | What it does |
|---|---|
| Microphone; Speech Recognition; Accessibility; Screen Recording; Calendar and Reminders | Each missing one, with what it is for and **Allow**. After allowing Screen Recording, quit and open the app again |

#### Language

| Setting | What it does |
|---|---|
| Language (English / Українська) | The language of replies and of the app. Without Whisper it is also the only language heard |

#### Setup (Початкове налаштування)

| Setting | What it does |
|---|---|
| Notes folder (`~/Buddy`) | Where notes, saved documents and the board live: any folder of Markdown files, or an Obsidian vault, which adds its links and skills. Click to choose another. Made on first use, ready to use: `Assistant/` (its own, with `Documents/`) and `Notes/` (daily notes) |
| Read without asking (folded; Documents, Desktop, Downloads) | Folders read freely besides the notes folder; a file anywhere else asks with a card. Credential folders stay closed whatever is listed. **Remove**, **Add a folder...** |
| Settings file | **Show** reveals `Configuration/config.json` in the data folder ([below](#the-settings-file)). A change there starts a new conversation, once the request or builder task under way has ended. A file that doesn't parse is never written over: Settings says so in red, and the assistant doesn't start until it is corrected. If the file can't be written, nothing is changed |
| My own rules for the assistant | **Edit** opens `instructions.md`, added to its instructions: your folders' boundaries, how you like things. A change starts a new conversation |

Your Claude Code rules are not a setting: when `~/.claude/settings.json` exists, its deny and ask rules, sandbox settings and hooks apply on top of the assistant's own (its allow rules ask here). If that file can't be read, it goes on without them and tells you once.

#### General (Загальне)

| Setting | What it does |
|---|---|
| Model (Sonnet) | For the conversation: Haiku, Sonnet or Opus, from your next request, in the same conversation. Haiku is quickest and cheapest; Sonnet and Opus think more, take longer and use more of your plan. How much it thinks first is `cloud.effort` in the settings file (low) |
| Advisor (Off) | Claude Code's advisor for the conversation: Opus or Fable, a stronger model it may consult when it chooses. Each time it reads the whole conversation at that model's rates, against your plan, and a spoken reply waits a few seconds. From your next request on, in the same conversation; not on the local engine. While it consults, the mascot looks as if searching |
| Claude runs (Cloud) | Cloud or Local. Shown only when a local model is set (`local` in the settings file) |
| Local server | The local model server's state (starting, ready, stopped), when there is one |
| Context | How full the conversation is; the tooltip adds when it was summarised or started and the model in use |
| Start a new conversation | Starts afresh. Nothing else does, except switching engine or a conversation that can't be taken up again |
| Start when I log in (off) | Adds the app to login items |
| Quit Buddy | Quits the app |

#### Buddy (the character's name)

| Setting | What it does |
|---|---|
| Name (Buddy; Жучок) | The name in the language chosen above; also how you call it ("Hey Buddy", «Жучку», «Привіт, Жучку»). Kept for the character it was typed for, without pressing Return |
| Character (Octopus) | Octopus, Alpaca, or one you made or added ([characters.md](characters.md)); a live preview beside it. Each character keeps its own name and voices; another character says a few words |
| Eyes follow the pointer (on) | While it stands by, it looks towards the pointer (left, right, up or down; straight out when the pointer is close) |
| Who it is (folded) | Edit a short description of personality and speaking style. **Reset personality** preserves names, voices and other customizations. Shared instructions stay hidden. |
| Holidays (folded; none ticked) | Tick only public holiday calendars (such as macOS's Holidays). On a holiday the name of that day's all-day event goes to Claude at its looks around, so it can dress for it; nothing else of these calendars does. Needs Calendar access |

**Calling and listening**

| Setting | What it does |
|---|---|
| Call key (Fn) | Hold to talk, with Space to type. Fn, right Option, right Command, right Control, or Control + Option, for keyboards without Fn or where macOS uses Fn for something else. The key with another modifier is ignored. A single Fn tap still switches the input source if macOS is set to. With a key other than Fn, Space may also type into the app in front |
| Always listen for "Hey Buddy" (off) | Keeps the microphone open: Bluetooth headphones drop to call quality. Double-clicking the mascot always works |
| Keep listening after a request (1 min) | 10 seconds, 30 seconds, 1, 2 or 5 minutes: how long it stays in the conversation. With **Always listen** on it hears a follow-up without its name meanwhile; off, the microphone opens only when you call it |
| Understand English and Ukrainian (Whisper) (on) | Runs on this Mac. Off, or not installed: only the reply language is heard |

**Speaking**

| Setting | What it does |
|---|---|
| Speak also when I typed the request (off) | Also speak typed replies when the selected voice is available |
| Speed (Normal) | 0.9× to 1.4×, kept for each character, as its voice is |
| Voice (Kokoro af_heart; Supertonic F2) | English: Kokoro voices or Apple voices. Ukrainian: Supertonic voices, HolosTTS voices (if installed, marked M or F; see [install.md](install.md#holostts-the-ukrainian-voices)) or Apple Lesya. Buddy uses the selected voice for each language and skips audio on failure. Apple voices require explicit selection. English names and terms inside Ukrainian sentences use Ukrainian pronunciation for speech only. For sentence openings, Supertonic and Holos prefer common Ukrainian word stress and respect explicit stress marks. Supertonic gets an extra intonation cue for yes-or-no questions. The displayed text stays unchanged. Using both languages can load both local models until a language or voice change or restart. Each character has its own voice; a newly chosen one says "Hi, I'm Buddy. Let's have some fun together!" («Привіт, я Жучок. Давай розважатися разом!»). He or she follows the voice. In Ukrainian the voice's licence forbids medical advice, so it declines that |

**Behaviour**

| Setting | What it does |
|---|---|
| Quiet hours (none) | From and to, by the hour. Nothing unasked: no reminders of its own, no scenes, no remarks. What it held is mentioned when you next speak to it. The same hour twice means none. Timers and alarms you set still ring. The tokens a day for what it does by itself (below) are spread around them |
| Speaks up when something waits (about every 15 min) | Buddy can adjust this pace. A conversation leaves the notification clock alone. Buddy may choose to reconsider a silent check sooner. **Reset** starts again from 15 minutes. |
| Tokens a day for what it does by itself (1,000,000) | 250,000, 500,000, 1,000,000, 2,000,000 or 4,000,000. Its looks around, the news it looks up for your follows, checks and counts through your connectors, and the scenes and costumes it draws by itself. Spread evenly over the hours outside quiet hours, one hour's share at a time, so the morning can't use up the evening; a lookup or a count may use what is left of the whole day. A re-read from the cache counts a tenth. Starting the app begins the count afresh. What you ask for is never counted |
| Appear if urgent (on) | In quiet hours, a call or focus, what you asked to be told (a reminder, a meeting, a wake-up, a page it watches) and a macOS warning it finds urgent still appear, under a big "!", not spoken; one click closes it. A timer rings as always. Off: wake-ups, pages and its warnings wait until you next speak to it; reminders and meetings come in the usual way |
| Hide Buddy while screen sharing | On by default for all displays during detected sharing or recording. Turn off to show Buddy and its conversation, including typed input and approvals. New demo drawings are visible. Direct replies can be spoken during a demo call if speech is on. Typed requests also need **Speak also when I typed the request**. Earlier drawings, stickers and alerts stay hidden. Disabled when macOS cannot detect capture. |

**Always on, with no switch:** acting things out with its body; meetings and reminders said when due, with their titles; a slow answer kept until seen when it judges so; a card waiting mentioned once; the selected text when you say "this" (with Accessibility); a look at the screen when you ask (with Screen Recording); stickers on the desktop; your Claude Code rules on top of its own.

#### Features (Функції)

| Setting | What it does |
|---|---|
| Offer help with new screenshots (off) | After a screenshot it offers help; nothing is sent unless you accept |
| Model for looks at the screen (Sonnet) | Sonnet or Opus. Opus sees more, takes longer and uses more of your plan |
| Hear what the Mac plays when I ask (off) | Keeps the last 30 seconds of the Mac's own sound in memory, captured while another app plays. Asked, it listens for half a second (Esc calls it off), then Whisper writes it down and only the words go to Claude. Not the microphone; its own voice and the apps never pictured are left out. macOS asks once for System Audio Recording; Whisper is needed |
| Never pictured or heard (folded; N apps) | Apps whose windows a look leaves out, whose buttons are never read and whose sound is never kept. Starts with password managers, Keychain and private messages. **Remove**, or **Add an open app** |
| Stickers go to Claude (on) | Lets Buddy use sticker titles and status for conversation and daytime reminders. The automatic morning summary gives counts. Turn this off to exclude sticker details from automatic context and reminders. [Board guide](board-and-notes.md#reminders-about-stickers) |
| Stickers: Put them on this desktop | Moves the board to the desktop you are on |
| Games: Hide and seek, also behind lines on the screen (off) | Needs Screen Recording. Pictures are taken only during a game and never saved or sent |
| Each folder watch | Its title, with **Stop watching** |
| Maps (Google Maps) | Google Maps or Apple Maps. Only Google Maps has Street View. To find a place, its name goes to Wikipedia, then Apple's map search if needed, and to the chosen map |

#### Advanced (Додатково)

| Setting | What it does |
|---|---|
| TypeSafe key | Paste the key and press Return (or **Save key**). Kept in your Keychain, never in a file; **Delete** removes it. Without it the judge does nothing. How to get one: [install.md](install.md#the-quick-judge-typesafe-jev) |
| Quick judge (TypeSafe Jev) (off) | On: simple requests are done in a fraction of a second, what a request plainly asks to be told is looked up while it waits, the tools a rare request needs come with it, the face reacts at once, and a selection made while it isn't attending may wake it. A request waits for the judge, about 0.3 s. It can also suggest which waiting item to mention first. See [what goes to TypeSafe](privacy.md#to-typesafe-only-with-the-quick-judge-on) |
| Connectors (folded) | Switching a connector off immediately removes its pending, postponed and delivered inbox items. Follow settings and local duplicate fingerprints stay. Losing connectivity alone keeps the inbox intact. Tool changes apply to the next request. **Check now** lists connectors. **Ask again** resets a tool previously allowed with **Always**. |
| Builder (folded) | The folders it may work in (**Add folder...**, **Remove**; add only folders you trust: the project's own hooks and rules apply), its model (Sonnet, Opus or Fable; also the model that writes new scenes), its **Advisor** (Opus by default; Off, or a model at or above its own, which it may consult for a plan or a hard bug, reading the whole task so far at that model's rates; the task card names it. Off sends none, but an `advisorModel` in your own or the project's Claude Code settings still applies, as in Claude Code), and its status with **Stop** while it works |
| Claude Code companion | **Install** or **Remove** the three hooks |
| Health | The microphone and its state, the helper, Whisper, the battery saver, the version, whether Node and Claude Code are found, the last problem; **Show logs** |
| Debug log (off) | [Debug mode](privacy.md#debug-mode); **Show the debug log** once there is one. **Advanced → Health → View usage** reads the available local samples for today or the last seven calendar days. Opening it leaves logging preferences alone. See [usage measurements](development.md#usage-measurements) |

### Briefing tab (Огляд)

| Setting | What it does |
|---|---|
| When my day starts (on) | The [morning briefing](on-its-own.md#morning-briefing), after your first words to Buddy each day |
| Topics, in order | Drag topics by their handles. This day, Stickers, Meetings, Reminders, Birthdays, Weather and Followed news each have a switch. Ask Buddy to add up to eight custom topics and use **Remove** to delete one. [Examples and follow-ups](on-its-own.md#morning-briefing) |

### Scenes tab (Сцени)

Default scenes, invented scenes and the things it made to wear: see [characters.md](characters.md#the-scenes-tab).

### Follows tab (Підписки)

| Section | What it shows |
|---|---|
| What it follows for you | Each [follow](on-its-own.md#follows): the site, "web search: …" or "through <connector>: …", how often, when last checked, and "unreachable lately" or "failed lately" if so; **Stop following** |

### Memory tab (Пам'ять)

| Section | What it shows |
|---|---|
| What it has learned | Its notes on drawing scenes (**Forget**), its [notes about you](privacy.md#notes-about-you) (**Delete**), what its looks around learned about how you take it (**Delete**), and your usual pace (**Forget**) |

## The settings file

Your choices are in `Configuration/config.json` in the data folder, which survives updates; `assistant/config/config.json` in the repository holds only what ships. These keys have no switch:

| Key | What it is (shipped value) |
|---|---|
| `vault`, `readable` | The notes folder and the folders read without asking (set in Setup) |
| `local` | A local model (none; `sh setup.sh --local` sets one up): `url` (Ollama's, `http://127.0.0.1:11434`), `model`, and optionally `configDir` (a Claude Code profile of its own; `~/.claude` if none), `modelFile` (a file whose text names the model, read at each start) and `serverctl` (a script the app runs to start and stop the server) |
| `cloud.parallelJudge` | Optional experiment. With the quick judge enabled, set to `true` to start Claude immediately. Early expressions and quick actions remain available. Claude discovers tools itself and reads are no longer prefetched. Omit for the usual group and read hints. |
| `cloud.precomputeCompaction` | Optional experiment. Set to `true` to request background summary preparation from Claude Code. It may use extra tokens. Omit for the SDK default. The app never sends a manual compaction request. |
| `cloud` | The conversation's models and effort (`claude-sonnet-5-5`, effort `low`; Haiku, Sonnet, Opus ids), Claude Code's config folder (`~/.claude`), and `compactAt` (70,000: past this many tokens of history Claude Code [compacts the conversation](features.md#the-conversation-and-its-length)) |
| `around` | Its looks around: model (`sonnet`), effort (`low`), and `sessionTokens` (32,000 by default). Above this size the next look begins a new session with recent observations and learned notes |
| `builder` | The builder's model ids, `maxTurns` (120) and `maxBudgetUsd` (5) |
| `claude`, `node`, `whisperServer`, `obsidian` | Programs in unusual places; otherwise found in the usual ones |
| `secretPaths`, `secretPatterns` | Closed places: credential folders, shell startup and history files, `.env` files, browsers' data, Keychains, Mail, Messages, `~/Library/Containers` |
| `blockedInVault` | Places in the notes folder left out of everything, copies of their top folder included ("Money 1" beside "Money") |
| `areas` | Folders whose notes don't move out of them, `*` standing for any one folder (`["Work/*"]`: each folder in Work is an area of its own; a note right in Work stays there too). The longest matching entry counts. Kept by `move_note`; none |
| `properties` | The properties a new daily note (`daily`) or document (`document`) starts with, `{date}` for today (`{"document": {"status": "to-review", "created": "{date}"}}`): one-line values or lists; none |
| `board`, `dailyFolder`, `assistantFolder` | The board's note (`Board.md`), the daily notes' folder (`Notes`, unless Obsidian's daily-notes setting says otherwise) and its own folder (`Assistant`) |
| `privateApps` | Apps never pictured or heard, by the start of their bundle id (also edited in Features) |
| `surroundings` | Which apps mean a call: `browsers` (their sound helpers) and `callers` (Zoom, Teams, FaceTime, Slack, Discord, WhatsApp, Telegram and the like) |
| `plugins` | The assistant's own skills (`assistant/plugins/conversation`), always loaded |
| `charactersPath` | Your own folders of characters (one path or a list), looked in after those that ship and before the data folder's |
| `vaultPlugins` | The Obsidian skills (`assistant/plugins/obsidian`), loaded only when the notes folder is an Obsidian vault |

## Where things are kept

Buddy uses `~/Library/Application Support/Buddy/` for this macOS account. **Settings → Setup → Buddy’s personal folder → Show in Finder** opens the portable part, `Personal/`. The Git checkout and installed program have separate lifecycles. The first start moves files from the previous layout and keeps a copy of the small originals under `Backups/Before-layout-…`. Leave Buddy open while it finishes. If both layouts already contain an item, it stops before replacing either copy.

### Back up or move to another Mac

1. Open **Settings → Setup → Storage and recovery**. Choose **Back up now** for a local snapshot or **Export** to select a destination. Keep the entire dated folder, including `Buddy-v1.json`. Treat it as private. It contains readable personal notes and character scripts.
2. On the destination Mac, install Buddy and choose **Import profile**. Select that dated folder. Only import a backup you trust. Integrity checks detect damage but cannot establish who made it.
3. Confirm and relaunch Buddy. You can cancel before relaunch. Buddy takes a snapshot of the current profile before switching to the restored one. Open **Backups** to find it. **Restore only** can recover memory, the selected character or its preferences independently.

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
| The TypeSafe key | Your Keychain |
| The conversation | Claude Code's session file under `~/.claude/projects/`, kept as Claude Code keeps it (its own clean-up removes it after `cleanupPeriodDays`, 30 days by default) |

[All guides](README.md) · [Back to Buddy](../README.md)

### Personal vocabulary

Open **Settings → Memory → Personal vocabulary**. Enter a spelling and optionally how Buddy should say it, select English or Ukrainian and save. Select an existing word to correct it. A project name activates just that project's terms plus general terms. Clear the project name to return to general vocabulary. The active project resets on quit. Choose the project explicitly when switching work.

The editor records the source, last entry or observation time and the number of recent corrections. Pin a short or ambiguous term to include it among general recognition hints. Disable a misleading hint or forget it. Reset asks before clearing every project. Pronunciations are for speech only. The written answer stays intact.

Optional learning starts off. When enabled in a named project, mixed-case identifiers such as MyLibrary from two separate short typed requests can become local hints. Voice transcripts, assistant responses, files and attached selections never train this list. Disable learning to suppress inferred entries. Unconfirmed candidates are limited to 200 and expire after 30 days. Confirmed words remain until removed. The dictionary is stored under Personal/vocabulary.json outside shareable characters. Private conversations and screen sharing suppress personal hints and pronunciation substitutions.

Whisper gets up to 12 names, with a conservative 64 UTF-8 byte ceiling including punctuation. Cyrillic uses more bytes per letter. Apple wake detection retains its own small context so an open microphone session cannot retain a forgotten project hint.
