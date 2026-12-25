# Development

How it works, versions and checks. Rules for coding agents, and where each thing is in the code, are in [AGENTS.md](../AGENTS.md). How to contribute is in [CONTRIBUTING.md](../CONTRIBUTING.md); how to report a security problem is in [SECURITY.md](../SECURITY.md).

## How it works

### The parts

| Part | What it does |
|---|---|
| The app (Swift, `app/<area>/*.swift`) | The mascot, the speech cloud, the microphone, speech, timers, games, what it senses around the Mac, Settings |
| The helper (Node, `bridge/`) | Runs Claude through the Claude Agent SDK, applies the security policy, provides the assistant's tools (an in-process MCP server named `mac`), runs the player |
| The speech helper (Node, `tts/`) | Local voices: Kokoro (English), Supertonic and HolosTTS (Ukrainian) |
| The assistant (`assistant/`) | What it is told (`prompts/`: `CONVERSATION.md`, `BODY.md` for the stage line, `LOOK.md` for its looks around, `COMPACT.md` for compaction), its skills (`plugins/conversation`: briefing, remind-well, hide-and-seek; `plugins/obsidian`: Obsidian Markdown, Bases, Canvas, the Obsidian command line, LLM wikis), the builder's skill (`plugins/builder`: make-character), its configuration (`config/config.json`), the shared lists (`config/lists.json`: faces, tags, sticker colours, Mac controls), the characters that ship (`characters/`) and the drawing contract (`scripts/`) |

The app and the helper talk in JSON lines (`bridge/PROTOCOL.md`). Each request has a number (`turn`) that the helper sends back; the app drops late messages.

### Hearing

Apple's on-device recogniser shows words as you speak and notices the wake phrase. Whisper, if installed, writes down the final request in English or Ukrainian. A spoken request ends after a 1.2-second pause, or when you let go of the call key. Sound is kept in memory only.

**Starting Whisper early** (`earlyWhisper` in `app/Voice/Ears.swift`) is code without a switch: off in every installed copy and exercised only by its self-test. After six seconds of active capture, two seconds of detected voice and 600 ms of stable text and quiet, Buddy can start one local pass. A noisy tail, battery saver or a held call key prevents that start. The normal endpoint still controls delivery. Reuse requires unchanged Apple text, identical PCM up to the early pass and up to one extra second of near-silence (peak at most 64 in 16-bit audio). A mismatch or failed pass falls back to the full recording. A correction may therefore cost two passes. Very soft speech can be difficult to distinguish from silence.

The offline suite includes `--selftest-incremental` for simulated pauses, corrections and cancellation. With Whisper and both local voices installed, use `--selftest-whisper --synthetic` on the temporary test executable to compare recognition on in-memory fixtures. This measures recognition time separately from synthesis. The test drives the normal capture logic with simulated microphone input. It measures time from the final endpoint to delivery after 600 ms of overlap for a stable ending. Short clips are controls and take the ordinary path. The error counts are word edit distances after removing punctuation and case, so number formatting can contribute errors. No microphone is needed.

### Sessions and models

| Session | Model | Tools |
|---|---|---|
| The conversation | Sonnet at low effort by default; Haiku or Opus in Settings; or a local model | Its own tools, Claude Code's file and web tools, connectors, its skills |
| Looks around | Sonnet at low effort (`around`) | None |
| Scene writer | The builder's model (Sonnet by default) | None |
| Critic | Opus | None |
| A look at the screen | Sonnet or Opus | None beyond the picture |
| Following topics | Haiku | Web search and public https pages only |
| Connector follows and briefing counts | Haiku | Only that connector's reading tools |
| Tidying its notes | Haiku | None |
| Confirmation lines (with the judge on) | Sonnet | None |
| The builder | Sonnet, Opus or Fable | Claude Code's, in its own copy; no Mac tools or connectors |

Every side session runs with no session file and takes its options from `quietOptions` in `bridge/quiet.mjs`. The conversation's session file is Claude Code's own and is removed by Claude Code's clean-up (`cleanupPeriodDays`). The builder's last task keeps its session file while its copy exists, so it can be continued; it is removed once the copy is gone (the next time the builder looks) or when the next task starts.

Compaction: on the cloud engine Claude Code compacts the conversation once its history passes `compactAt` (70,000 tokens), set as a share of its window less the room it keeps for its own output (about 20,000). `assistant/prompts/COMPACT.md` is given by a PreCompact hook, and the summary's `NOTES:` block becomes `notes.md`.

### Personal memory (1.6.6)

[COMPACT.md](../assistant/prompts/COMPACT.md) supplies the summary instructions. Its paragraphs after the first also guide [cleanup](../bridge/tidy.mjs). Keep the distinction between conversation topics and durable personal knowledge. Recommendation constraints belong in the stable notes section. Direct cloud turns with notes keep a short cue to choose privately before speaking. Removing the cue increased premature mentions in synthetic tests. Check `test/test-memory.mjs` for storage and session tests and `test/test-memory-cloud.mjs` for synthetic model probes.

The origin index also records which exact notes came from explicit saves. Deletion rotates a random generation shared with the session state. A mismatch prevents resuming a stale transcript after an interrupted write. Neither the generation nor the pin list contains the removed note. The tool restrictions on the backing files still apply.

### Tools

The conversation's own tools (`bridge/mac-tools.mjs` and its neighbours). Everyday ones are always loaded; the rest sit in groups behind Claude Code's tool search on the cloud engine, which saves about 6,000 tokens per request. The instructions name each group with the query that loads it, and the conversation loads a whole group when a request needs it.

| Group | Tools |
|---|---|
| Always loaded | `follows`, `draw_marks`, `start_task`, `task_folders`, `builder`, `calendar_events`, `calendar_create_event`, `reminders_list`, `reminder_create`, `search_notes`, `take_note`, `remember`, `show_card`, `look_up`, `desktop`, `move`, `mac_control`, `local_weather`, `random_place`, `focus`, `timer`, `board_list`, `board_add`, `board_update`, `board_remove`, `look_at_screen` (when allowed), `listen` (when hearing is on), `clear_marks`, `open_map`, `show_link`, `open_link`, `open_file`, `open_note`, `open_app` |
| watching | `watch_start`, `watch_manage`, `follow`, `wake_up`, `briefing` |
| mac | `system_status`, `quit_process`, `usage_summary`, `plan_usage`, `whats_new` |
| scenes | `repertoire_list`, `repertoire_change`, `remove_scene`, `scene_rule` |
| screen | `find_on_screen`, `screenshot`, `selected_text`, `replace_selection` |
| views | `render_view`, `show_link`, `start_game`, `open_tool` |
| files | `save_document`, `spotlight_search`, `shortcuts_list`, `shortcut_run`, `obsidian_links` (a vault with Obsidian's command-line tool), `move_note`, `delete_own` |
| reminding | `board_reminders` |
| handing | `hand_over` |

With the quick judge on, the judge picks the group a request needs before it goes (one more question in the call it already makes): that group's tools come with the request and run through one always-loaded tool, `use_tool`, which asks as each tool would by itself. Your deny rules and hooks for a tool hold, and a tool your hooks watch goes the direct way. The judge also runs the quick lane (volume, playback, a timer of a common length, the time) and the read lane (calendar, reminders, board, weather, what's new).

Tools that always ask (`alwaysAsk`) and tools that never do (`preApproved`) are listed at the end of `bridge/mac-tools.mjs`. The app checks that `quit_process` quits only the very processes its card showed.

In grouped mode, a Jev call that holds up the conversation gets at most 400 ms for the network response, including the body. A separate approved read or scene preparation can take longer. Once Jev identifies a high-confidence, permitted read, it may overlap the remaining character catalogue preparation. The prompt waits for both results. Writes never use this path. The existing policy and hook checks still apply. On a timeout the conversation proceeds with normal tool discovery. The next eligible request can probe Jev without waiting or asking for a group or advance read. The usual timeout for nonblocking calls is 800 ms.

When resuming interrupted speech, the conversation receives the playback context. Jev receives only eligible new user text and can suggest a face or requested attention and animation feedback. No group selection, advance read or quick action is requested for that turn. Private, local and overheard request restrictions still apply.

### The player and films

The player (`bridge/player.mjs`) runs a script in a separate Node process that can read only its own script, with no network, no environment and 6 seconds, and returns a film: frames of rectangles, ovals and lines (15 a second, at most 12 seconds, at most 400 shapes a frame). The app (`app/Character/Film.swift`) checks every number and colour before it plays a film. The serial helper reader validates frame packets before delivery to the UI. LZFSE preserves the original packets in `~/Library/Caches/Buddy/Films/`. The disk budget is 100 MiB with eviction to 90 MiB. Memory eviction uses an estimated 96 MiB shape and point budget and an 80-film ceiling. Neither limit includes process overhead. The player compares renderer, exact character and scene scripts, costumes and pose before reusing a cached render. Handwritten and generated scenes retain the normal approval path. A scene names the spots it uses itself (`covers`); a costume may set the body's colour (`coat`). The critic sees six frames drawn as one picture (`bridge/frames.mjs`).

The sampler keeps the endpoints and both sides of the largest change. A colour channel that changes once and returns to its original value votes for the midpoint of the interval. The most votes can claim one slot. Remaining slots fill the largest gaps. If an interior drawing exactly repeats another and sits away from adjacent samples, Buddy looks inside the same interval for the pose most different from its nearest visual match at grid resolution. It keeps every distinct drawing and the six-frame budget. The approval receipt changes if the resulting evidence changes. Sampling can still miss a short defect. Costumes use their existing multi-pose samples. The review policy includes the sampler, so an older approval may require a fresh review. A successful review retry can reuse a draft in memory without opening a writer. If the critic rejects the draft, the writer receives the script and feedback for one repair.

Concurrent requests with identical character, script, inputs and outfit share the same sandbox render in the four-entry film cache. A failed render can be retried. Replays of a previously approved in-memory film recheck its full receipt before skipping image preparation. A queued replay checks again before using a concurrent approval.

### Follow-up context and memory

The app reports `pending scenes` with the total and up to two short descriptions, and `playing scene` during playback. Private and overheard turns omit these fields. Drawing status gives a count and up to three recent mark kinds without coordinates or label text. The bridge prioritizes these fields, the held tool and builder status within the existing twenty facts. It sends changes and removals, then restores current facts after compaction.

The conversation deduplicates canonically equivalent Unicode lines after engine filtering. It preserves original spelling and order. Stored notes, explicit saves, deletions and tidy previews keep their existing ownership rules. The synthetic memory check exercises consolidation, an expired plan, a future plan, personal recall and deletion.

### Idle audit

In the temporary test build, `--selftest-idle-cost` exercises the native 250 ms heartbeat with external services disconnected. It reports process CPU, resident memory, physical footprint, interrupt wakeups and model requests. The helper activity test opens a simulated SDK twice, waits five seconds and checks it kept one session with zero prompts. These checks enforce behavior. Timings and memory vary with the host. See the [measurements](focused-checks.md#follow-ups-and-background-work).

### Scene timing

Run `node tools/scene-benchmark.mjs --selftest` for the offline schedule check. Use `node tools/scene-benchmark.mjs --coverage` to compare sampled images offline across the shipped characters. The optional `--cloud` run uses paid Claude calls for nine fresh attempts plus visual review and any repairs. Without the arm's own setting a writer there runs at the model's ordinary effort, not the low one the app uses. It rotates the order of the three writer settings across three synthetic requests. Each uses the regular guide, shipped characters and the same Opus critic. Inspect the printed timings and the two contact sheets per approved attempt in the temporary directory. The longer sheet is for human review. The smaller one reconstructs the critic sample. Compare contact, timing and legibility alongside latency and failures. See the [initial results](focused-checks.md#scene-writing-and-review-trial).

The conversation chooses replay, variation or invention. A direct `scene="new"` may carry `from` for a saved script and `during` for one immediate built-in gesture. The app resolves the source from the active character’s kept scenes. Variations use an isolated writer and allow edits on the first turn as well as a full script or a decline. A repair receives the composed draft. All paths require normal rendering and review.

An ordinary first scene request uses the regular creative guide. On the one correction turn, the writer may return a full script, decline, or supply up to 12 literal replacements in the form `{"edits":[["exact original text","replacement"]]}`. Each nonblank search string must occur exactly once in the original draft, and the spans must be disjoint. All edits apply together in memory. A missing, ambiguous, overlapping or oversized patch releases nothing. The normal player and visual critic check the complete reconstructed script. A review outage holds that corrected draft for a matching retry. Costumes and existing library scenes use their usual paths.


The player checks the character source on each manual lookup. It keeps one successful immutable manual in memory and uses it only for identical source. Scene rendering and approval have their own independent checks.

The writer can continue when the next direct request adds exactly its own first approved script to the two most recent examples. That script is already in the conversation. The extension lasts one request. An example edit, a changed manual, style, model, costume, lessons or a switch to background work starts a fresh session. Requests with identical guide and examples retain the existing call and idle limits. Each new scene still gets an independent visual review.

When the SDK sends its initial session event, `writer_init_ms` measures the interval from submitting the first message to observing that event. It overlaps writing time and excludes preparation before submission. It does not measure time to first token.

When generation runs, `writer_reused` is 1 for an existing session and 0 for a new one. If the model reports usage, `writer_cached` counts cache reads and `writer_output` counts generated tokens across writing and repair, excluding critic usage. Both are already included in the writer's token total. Session reuse does not guarantee cache reuse.

With debug logging enabled, look for a `performance` event of kind `timing`. The numeric fields are `queue_ms` before the job starts, `write_ms` for first generation including writer setup, `render_ms` for all player calls, `review_ms` for all visual checks including image preparation, `repair_ms` for corrective writing and `repairs` for the attempt count. Timings are rounded to milliseconds. Zero can indicate skipped work or a sub-millisecond operation. Missing timing data is possible on timeouts and errors. The existing total and critic durations overlap these measurements. No request, script or response text is included in the timing record.

Each completed scene job also reports `review_pass`, `review_reject` and `review_unseen`. A rejected draft followed by a successful correction contributes one rejection and one pass. An unavailable critic or an unreadable reply counts as unseen. For a rejection rate per completed visual decision, divide rejections by passes plus rejections. Report unseen reviews separately. A repair can also fix a script that failed to render. The repair count alone cannot identify critic rejections. Older logs may have no verdict counts.

### Some implementation details

- **Street View:** the search runs out of sight: Google's own page is loaded in hidden windows inside the app (a few at once), first at the place, then on the nearest paths and roads (from Apple's walking directions), then in rings round it. Google's own photo nearest the place wins over someone's photosphere, and only that view opens, once, turned toward the place. The conversation is told how far the view is and which kind it is. A view found (or none) is remembered for a month: positions and view ids only. If Google's page doesn't answer out of sight, the tries open in the browser one by one. Chrome's tab is reused through a fixed script (`app/Places/StreetView.swift`).
- **Drawing on the screen:** labels up to 40 characters, free-hand paths up to 64 points; up to 60 marks per call and 200 across displays. At capacity Buddy declines additional marks and asks the user to make room. Where the mascot can't go (hiding, a game, a drag, Reduce motion), marks show at once. Drawing anew over a cleared screen, the old marks go as the new ones begin (`app/Screen/Whiteboard.swift`).
- **Hand-over:** Terminal starts `claude` in the folder with the brief as its first message; the brief waits in `handover/` in the data folder only until Terminal reads it (an unread one goes after 10 minutes). The Claude app takes no first message, so one short headless turn starts the session with the brief (no tools, your user settings only, no project hooks or servers), and `claude --resume <id> --desktop` opens it there; if that fails, the started session is erased.
- **Builder sandbox:** a sandboxed command runs without a click unless `sandbox.autoAllowBashIfSandboxed` is false in the user's Claude Code settings; a project whose own settings allow anything is refused. From the sandbox it can't write the copy's git link, `.claude` or `.mcp.json`, or the repository's git folder.
- **Desktops:** which way you switched desktops, and naming the board's desktop, use undocumented macOS calls. If they stop working, the mascot plays its arrival where it stands and the board goes to the desktop showing when it is first drawn.
- **Companion:** its hooks' events go to `companion/` in the data folder, which the app reads. A card for a session that merely finished goes after 15 seconds; one waiting for you stays.

### Build and runtime copy

`build.sh` compiles every `.swift` file under `app/` into `Buddy.app` (bundle id `local.buddy`), signs it with the "Buddy Signing" certificate, and copies the helpers (`bridge/`, `assistant/`, `tts/`; the voice models stay in the data folder's `voices/`) to `runtime/<time>/` in the data folder. The app runs from that copy, so editing this folder or switching branches doesn't change the running assistant until the next `sh build.sh`. The three newest copies are kept. The build checks the helpers' packages against their lock files.

### Following a briefing or update

Start in `app/Conversation/Model+Briefing.swift` for the saved order and opening. Trace app messages through the [protocol](../bridge/PROTOCOL.md#briefings-and-waiting-items) before changing delivery logic. Test an interruption, a grouped delivery, a disabled quick judge and a follow-up that changes the subject. The [user guide](on-its-own.md#morning-briefing) describes what should be observable.

## Versions

`VERSION` holds the version (`MAJOR.MINOR.PATCH`: minor for new features or changed behaviour, patch for fixes only). `build.sh` writes it into the app with the commit count as the build number and the commit; Settings → Advanced shows it, and the assistant knows it. `CHANGELOG.md` says what changed, in plain words: work in progress goes under "Unreleased", and the release commit gives it its number, bumps `VERSION`, `bridge/package.json` and `tts/package.json`, and is tagged `v<version>`. `check.sh` fails if they disagree.

## Checks

In the session tests, the simulated previous reply belongs to the fixture context. Only the captured words go into the microphone transcript. Scene scores recognise the shipped `nodding` name. A separate tally applies the original categories to the same outputs. Compare those tallies within a run because the old fixtures used a different transcript.

For timers use `node test/test-sets.mjs timers` from `bridge/` with a cloud test profile. The full cloud run includes these cases. Check `TIMER_ACTIONS` for list reads, sets and their order. One read followed by one set creates one countdown. The repeat fixtures cover an existing match, an explicit second countdown and no running timer, in both languages. The rhythm vocabulary check remains a separate measure.

For a quick offline pass during development, run `sh check.sh --iteration`. It runs the graders on fixtures, previews the exact 13 case IDs in [focus.json](../bridge/test/focus.json) and replays background session changes with an in-memory stand-in. It skips the app build and live inference. The full local command below includes these same checks. The focus list has no effect on `--cloud`, which runs the complete comparison.

To investigate slow audio locally, run `node tools/latency.mjs YYYY-MM-DD` for a local calendar day with debug logging enabled. An optional second argument selects another usage log. The report only prints timing numbers, counts and turn IDs. It pairs the first phrase and playback within a request and flags waits of six seconds or more. Missing samples stay out of the medians. The SDK times start at prompt submission, the app times at request acceptance, and the judge can run concurrently. Do not sum them. Compaction on a slow turn is a correlation. The iteration suite uses synthetic rows only.

For voice turns with debug logging enabled, Buddy uses the quiet tail after the last detected voiced frame to estimate when speech ended. The numeric field `voice_to_request_ms` includes the pause, any remaining transcription and handoff time. The report adds it to playback on the same turn before computing the `voice_to_playback` median. This ends at the playback callback. Noise, audio buffering and device delay can shift what a listener experiences. Typed turns, missing voice detections, redirected requests without an endpoint and old logs are excluded from these voice measurements. No additional audio or transcript is saved.

The debug phases `tool`, `delta`, `phrase` and `playback` share one monotonic clock. `beforeSpeech.measured` counts paired turns with a first text delta at or before the first phrase. `earlierTool` counts those with a foreground tool notification strictly before that delta. Subagent notifications are excluded. `tool_to_delta` includes everything that happened between those events, including further model work. It cannot isolate the tool’s execution time. Logs without these timestamps still support phrase and playback analysis.

The conversation keeps body and tool instructions before the changing inventory. Background looks receive both inventory lists when the session starts and only changed lists afterward. A change to either list can include deletions, so each replacement is complete. Changed instructions and the context size limit still start fresh sessions.

In debug usage logs, a look’s `by` field identifies session start, reuse, size rollover or changed instructions. Reuse describes the helper’s session. Check `cached` to measure provider reads. Subtract `created` from `input` for uncached input, and count `output` separately. Use `spent` for background allowance totals to avoid counting a look twice.

```bash
sh check.sh
```

builds a test copy in a temporary folder (bundle id `local.buddy.test`, its own settings and data folder) and runs every app self-test (`--selftest-<name>`) and helper test that needs no person or cloud model. It must print `0 failed`. The muted `app-speech-delay` test uses the local English voice installed by setup. Its log shows time to playback after warm-up, the number of pieces and the gaps between them. It checks a two-second startup budget and compares the same opening phrase alone and in a long reply. These timings include local speech synthesis and player startup, excluding transcription and the Claude turn. One test asks Wikipedia about a public topic, so it needs the network.

```bash
sh check.sh --cloud
```

also runs the helper tests that call cloud Claude, among them the judgement sets (`bridge/test/test-sets.mjs`), which print how many cases each group got right: the model's answers vary from run to run, so compare them with a run of the same sets on the commit before your change. Needed after any change to `assistant/prompts/*.md`, the tools in `bridge/` or the security policy.

Run both outside any command sandbox: the clipboard, sound, window and temporary-file tests fail inside one. Standalone app self-tests create a fresh temporary folder when `CA_USER_FOLDER` is unset and refuse the live data directory. Tests use made-up data, a simulated clock and their own data folder, and never touch the real microphone, calendar, notes folder or Claude Code settings. Not covered by `check.sh` (they need a file, a recording or a person): `--selftest-layout`, `-whisper`, `-speech`, `-find`, `-view`, `-access`, `-windows`, and `--selftest cloud|local`. `check.sh` fails if a self-test group in the app is neither run nor named there.

The speech helper works on the opening piece before playback and prepares at most two queued pieces while a voice plays. Timeouts start at dispatch. Stop clears the remaining text, cancels dispatched IDs and ignores late replies. An in-flight model call may still finish. The English Kokoro loader limits ONNX inference to six threads on machines reporting more than six available. When updating kokoro-js, check the model and tokenizer options against its factory and retest on local hardware.

In the muted speech-delay test, compare the time to the first buffer with the time from buffer receipt to the playback callback. The former includes local synthesis, transfer and decoding. Neither measures the delay from an audio device to the listener. Check gaps and the opening text together since splitting earlier gives the following clip less time to finish.

New topic searches and connector lookups wait through user requests, voice capture, transcription, playback and assistant turns. Their normal poll resumes work using the original due dates. Already running lookups continue. Feed and page polling, expired lookup recovery and the writer’s existing priority queue keep their own schedules.

The opening speech tests cover both text arrival and playback. `--selftest-opening` feeds English and Ukrainian replies in small chunks, checks the first clause and compares the reassembled words with the original. `--selftest-speech-delay` and `--selftest-uk` time muted playback with a one-second interval between two chunks. Compare `opening wait` (the complete sentence sent after the interval) with `opening stream` (the first chunk available immediately). Both times start at the first chunk. This isolates the opportunity to overlap synthesis with text generation. Live model timing and subjective intonation are outside this test.

To compare speech recognisers on your own voice: `sh tools/voice-compare/run.sh record`, then `... score` (recordings stay in `voice-test/`, ignored by git).

## Where things are

Where each part is in the code is in the "Where things are" section of [AGENTS.md](../AGENTS.md#where-things-are). In short:

| Path | What |
|---|---|
| `app/` | The Swift app, one folder per area (`Core`, `Conversation`, `Voice`, `Character`, `Board`, `Games`, `Places`, `Screen`, `Mac`, `Tests`) |
| `bridge/` | The Node helper: sessions, the security policy, the assistant's tools, the player; its tests in `bridge/test/` |
| `tts/` | The speech helper. Code taken from others (Supertonic's helper, HolosTTS's runtime, the Ukrainian phoneme and stress lookups) and its licences are listed in [THIRD_PARTY.md](../THIRD_PARTY.md); `tts/tools/holos-stress.sh` builds HolosTTS's stress data |
| `assistant/` | The assistant's instructions, configuration, shared lists, skills, characters and drawing contract. A change reaches a live conversation with its next request, or a resumed one as it starts |
| `tools/` | Voice samples, the recognition comparison |

A few files AGENTS.md doesn't name: `app/Core/Settings/` (every option, a file per page), `app/Core/Setup.swift` (the settings file, the data folder, the logs' names, the defaults in `Prefs`), `app/Core/Permissions.swift` (what macOS must allow), `app/Places/HiddenStreet.swift` (the out-of-sight Street View search), `app/Mac/Model+Watch.swift` (folder watches).

## Words used in the code

The [glossary](glossary.md) has the words users meet. These are for people changing the code.

| Term | What it means |
|---|---|
| Stage line | A hidden first line of every reply: the scene to play, the face, whether the conversation is over, and whether a slow answer stays on screen. The model writes it; the app plays it (`assistant/prompts/BODY.md`, `bridge/stage-filter.mjs`) |
| The gate | The one border for anything unasked: quiet hours, a call, focus and a shared screen hold it (`app/Conversation/Unasked.swift`) |
| The day's allowance | The tokens a day for what it does by itself, spread over the waking hours (`bridge/allowance.mjs`) |
| Player, film | The locked-down process that runs a script, and the frames it sends back for the app to play |
| Tool groups | Rarely used tools kept out of each request until a request needs them (see [Tools](#tools)) |

## Regenerating the demos

On macOS with Node, Python 3, Pillow and the system SF Rounded font, run from the repository root.

- `python3 tools/demo-gifs.py --gallery` renders the feature tour with the bundled characters and the example snake.
- `python3 tools/demo-gifs.py --short` renders the README briefing, drawing and hide-and-seek examples.
- `python3 tools/demo-gifs.py` renders the longer [character demos](characters.md#try-a-character).

The renderer uses [the character player](../tools/demo-frames.mjs) with sample text, simulated cards, a drawn window and screen marks. The lookup and longer examples also use `tools/demo-saturn.png`. Check the first frame, the point of contact and the loop before publishing. No desktop recording or live model response is required.

[All guides](README.md) · [Back to Buddy](../README.md)

## Usage measurements

The first sentence of a streamed reply may start after 200 ms without new text if it ends with unambiguous punctuation. A new fragment, a tool flush, or cancellation cancels that pending check. The grouped Jev path can prepare a cold SDK session during classification. The user prompt still waits for routing. Quick actions can finish without a model turn.

The `compacted` diagnostic distinguishes foreground work from idle work and records the requested precomputation setting. Its `ok` flag describes privacy carryover. Count only incremental `cost` fields in usage totals. The raw `sdk_total` may span many requests.

Buddy reads the local debug log on demand, off the UI thread. The sheet uses the current day and up to six preceding local calendar days. Missing days, prior versions and periods with logging off can leave the sample incomplete. Session counts include classified turns only. A continuing bridge session can still miss the prompt cache.

- New input includes writes. Cache share divides reads by reads plus new input. A turn with at least 20,000 new tokens counts as large.
- First text is the app's first recorded words. Judge wait includes any blocking preparation. Neither measures time to audible speech. Unknown timings are omitted from medians.
- Context snapshots and completed turns are separate samples. The Mac tool count measures loaded definitions. Deferred definitions have a separate estimate.
- Summary events can lack duration or size metadata. The app keeps positive token counts as `compact_before` and `compact_after`. The privacy flag on a summary controls clearing of prior read state.
- Background allowance units use the existing charge ledger. The look detail is a subset. Older logs without look charges use diagnostic look entries instead. These units cannot determine subscription usage.

The offline suite runs `--selftest-usage-report` on synthetic events and saves a rendered sample in its temporary output folder.

### Checking desktop behavior

In a build with these diagnostics, enable debug logging for the short period you want to study. Run `node tools/latency.mjs YYYY-MM-DD` for the local day. With no date it uses today. The report reads the local usage log. It does not open a microphone, capture the screen or contact a model. Empty sections mean there were no observations, including on older builds.

- **Movement.** Draw a stroke near both edges, then move a sticker across the display. Compare left and right travel with the direction supplied to the running animation. Each contact report summarizes one operation. It records the worst gap in screen points, misaligned samples and, for strokes, changes of drawing pose. A stroke misses when the gap exceeds one point. Sticker panels use the board’s rounding rule because macOS rounds the two coordinates independently. A full point of drift on either axis counts as a miss. A short stationary stroke may have no changes. The check compares the model's pencil position with the stroke path, or the panel's actual position with the intended grip. It cannot detect incorrectly painted pixels or a dropped display frame.
- **Voice.** Try one sentence in each language and an alert. The helper returns the chosen engine and voice over its local pipe. Only a match result, engine family, language and timing reach the debug log. For the Ukrainian system voice, the check compares the system route and locale. Queue-to-playback times start at the speech request and end at the first piece's player start or system speech callback. They include waiting behind earlier speech. They cannot confirm what a listener heard.
- **Briefing.** The numbered slots cover the gathered topics in order, including custom topics. An opening records a handoff, without claiming audible delivery. Compare each planned slot with a spoken, acknowledged, skipped or expired result. An interrupted topic may start again under the same number. A new plan starts at slot one. No topic names or text are needed.
- **Notifications.** Use a disposable followed item. Lock the screen, wake during a call and start sharing before ending the call. Check that the hold remains while sharing, including the short recovery interval. After sharing ends, the item can be reconsidered. The model chooses whether to speak. The boundary list shows sleep or lock, call and sharing transitions. Pending counts refer to the current delivery batch. Delivery totals count batches, including user-requested ones. They do not identify individual items.

The automated tests use simulated desktop states and synthetic topics. A real call, physical sleep and another viewer's screen still need an attended check. Switch debug logging back off when finished if it was previously off.

### Interpreting the focused evaluations

The following commands run from `bridge/` with a cloud test profile. They use live models, synthetic questions and simulated app tools. Run `node test/test-outcomes.mjs` for the offline checks of the scoring code.

- `node test/test-sets.mjs rhythm` prints `REPEAT_RESULT` for repeated requests. Inspect answers and timer changes separately from the historical mention score. The clock check verifies an answer with no timer change. It cannot verify the time expressed in prose. The ambiguous timer fixture has an empty list and no prior inventory. Compare it with the six explicit controls in `node test/test-sets.mjs timers`.
- `node test/test-sets.mjs speed` needs a configured Jev test key. `PAIRED_SPEED` compares the same case and repetition with Jev on and off. Positive median savings mean Jev finished sooner. Incomplete pairs are counted separately. Check accuracy alongside timings.
- `node test/test-sets.mjs cache-pairs` compares a fresh conversation with a retained one. Exclude seeds. In each `STUDY` row, `input` includes cache writes (`created`). Add `cached` for total input processed. A missing figure is unknown.
- `node test/test-looks.mjs` scores responses to synthetic situations. The `incomplete` count tracks missing or failed decisions. An incomplete response receives no credit, including for staying quiet.
- `node test/test-writer.mjs cloud` generates and reviews a sample scene. `SCENE_TIMING` includes the review counts described in [scene timing](#scene-timing).
