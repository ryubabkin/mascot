# Changelog

What changed in each version, in plain words, newest first. The version is in `VERSION`;
`MAJOR.MINOR.PATCH`: a new minor version for new features or changed behaviour, a patch for fixes only.
Work not yet released goes under "Unreleased" and gets its number at the release commit, which is
tagged `v<version>`.

## Unreleased

## 1.7.10 — 2026-12-25

- Buddy goes to the stickers it changes again. Standing a point below the edge of the screen, it found no way to any of them and changed them from where it stood. A sticker across the edge of a screen is written with the pencil too, along the part in view.
- Stickers are sharp again on a Retina screen beside an ordinary one. They were drawn for the screen you were working on, not the one they are on.
- Asked for a scene its body plainly can't do, Buddy says so at once in its own words: an alpaca has no hands to hold a guitar and strum it. This is rare: what it can do its own way, such as holding a hammer in its mouth, it still draws.
- Asking for a new scene works again and is faster. Most requests ran out of their 90 seconds, because Claude planned for too long before it drew; it now draws in about half a minute. When a hand misses what it holds, Claude is told where it goes wrong through the whole scene and may mend it twice.

## 1.7.9 — 2026-12-25

- News no longer gets stuck when many calendar changes wait. Buddy can tell anything it was shown while it still waits; before, choosing something from a moment ago lost everything it was about to say.
- Calendar changes that wait are one item, such as "6 events added or changed", with the first and the last date, and are told in one go. Adding a calendar no longer fills the list.
- Asked for all your news, Buddy no longer says there is nothing new while some still waits.
- Changing characters starts a new conversation. The new one used to go on with the last one's and could take itself for it. What Buddy remembers about you stays shared, and it first notes down what it learned in the conversation that ends (one more request to Claude), unless something private was read in it.

## 1.7.8 — 2026-12-24

- Buddy carries on with what it was doing after something passing: walking to another desktop, a stroke, a click, a remark or a card. It goes on for the time it had left. Before, each of these made it pick another activity. A shake still ends it, and its looks may still choose something else.
- Reading goes the reader's way. A character facing you has its left on your right, so its eyes, the page and the hand that turns it now go from your right to your left and back. The guides and the check for new characters say the same; a character beside a book that stands open to you still reads as you would.
- Every scene was looked through. Hands now hold what they work with: the biscuit is dunked by the hand above the cup, blocks are lifted onto the tower, the trowel reaches the hand, the coffee cup reaches the mouth, balls land in the hands, and the skipping rope passes over the head and under the feet. The paper plane flies away instead of vanishing, confetti falls to the ground, the castle and snowman grow, and a finished castle, flower, snowman or catch gets a smile.
- Scenes that go round no longer jerk where they start again. A gesture no longer begins with a blink. The octopus's mouth sits on its body, clear of its legs. Sleeping breathes, and working has a turning cog.
- Buddy tells you what it saw on your screen even when you switch desktops while it looks. Before, only the marks could no longer be drawn, but the whole answer was lost and it said it couldn't see the screen.
- Stickers no longer go missing with two screens: they show whenever their desktop does, whichever screen you work on, and come back after a shared screen. While they are out of sight (a shared screen, another desktop), Buddy knows it and no longer says they are there.
- Switching desktops on one screen no longer stops a drawing on the other.
- An ordinary answer that took a while has no "Got it" button any more. It waits while you're away and goes by itself once you've had time to read it. Only what needs your decision asks for a click.
- Every character rubs a drawing out line by line. One whose pencil couldn't be taken from its hand used to wipe it all at once.
- While it is still drawing, Buddy speaks of the picture as under way, not as if you could already see it.
- He or she always follows the chosen voice, also when you change character in the middle of a conversation.
- The morning briefing comes once a day. One cut short before its last topic used to come again after a restart, even in the evening.

## 1.7.7 — 2026-12-24

- Buddy no longer asks before its own small actions: remembering something, creating a reminder or calendar event, opening a file, moving a note, watching a folder, following a page, choosing a scene for one of its moments. This is on from the start, also after an update. Each has a switch, shown once in **Settings → General** and kept in **Settings → Privacy**. The card still comes when Buddy read a web page in the same request, only overheard you, or acts when you had not asked for anything.
- What you ask Buddy to remember now also counts when it decides on its own whether to speak up.
- Whether to announce a meeting is now Buddy's choice, not only when. With no choice made, it is still announced 5 minutes before.

## 1.7.6 — 2026-12-23

- Buddy dresses for the weather again, by its own choice: an umbrella in the rain, a hat in the cold. What you ask it to wear, or to take off, still comes first.

## 1.7.5 — 2026-12-22

- Fixed: Buddy's eyes did not follow the pointer when it chose to just stand still.

## 1.7.4 — 2026-12-22

- Buddy knows which of its pastimes it has not played for a while, and more of them suit an ordinary day. It still chooses for itself.
- Buddy names up to eight pastimes that fit the moment instead of three, and chance picks which comes next.
- Its eyes also follow the pointer while it exercises, jumps rope or in a puddle, and drinks coffee (between sips). A scene that sets its own eyes for a moment keeps them.
- Fixed: Buddy could not choose the jumping rope or the paper plane as a pastime.
- **How often it speaks up** shows the current pace without a Reset button: ask Buddy to speak up more or less often.
- Adding or removing a holiday calendar in **Settings → Connections** shows at once. The page also lists the calendars Buddy reads for events: turn off the ones it should skip.

## 1.7.3 — 2026-12-22

- Buddy can follow your YouTube subscriptions by itself: once a day it adds the channels you subscribed to and removes the ones you left. Set it up in **Settings → Connections → YouTube**, with public subscriptions and a free Google API key.
- **Add…** is the one place for everything Buddy follows, your YouTube subscriptions included. Paste an address: it says what it recognises, takes the channel's own name, and explains why Reddit and X don't work.
- Buddy can follow public Telegram channels, and tells Mastodon and Bluesky posts by their words.
- Buddy can tell related news of any kind in one sentence, such as two calendar changes. Before, the app dropped such words without telling it, so news waited for hours. If words are dropped now, Buddy hears why and tries again.
- Ask Buddy in your own words to translate or reword selected text, and you get only the new text, with its line breaks kept. Before, it could add "Here is the translation" or join the lines.

## 1.7.2 — 2026-12-22

- Settings has ten pages, each with one subject: General, Character, Voice, Notifications, Features, Connections, Claude, Memory, Privacy and Advanced. Your choices stay as they were.
- Features has a block for each thing Buddy can do: stickers, maps, weather, hide and seek, screenshots, hearing the Mac, slides, captions and time in apps. Your weather city can be typed there.
- Notifications brings together quiet hours, the morning briefing, what Buddy follows and what waits to be told. **Add…** follows a channel or site, a topic, something in a connector, or a folder.
- Connections holds the connectors, TypeSafe, holiday calendars and Claude Code alerts. The TypeSafe key is always shown there once saved, and can be replaced or deleted. Calendars are added and removed as a list.
- Waiting news says why it waits and when the next chance comes. **Tell me now** asks for it at once.
- After Claude couldn't be reached, a successful answer lets Buddy speak up by itself again straight away. Before, it could stay silent for up to half an hour. Settings says what went wrong, and **Try now** ends the wait.
- Right-click Buddy to bring the stickers to the desktop you are on.

## 1.7.1 — 2026-12-22

- Settings has a sidebar with nine pages: General, Character, Voice, Interruptions, News, Memory, Claude, Privacy and Advanced. Each choice is in one place, explained in fewer words, in English and Ukrainian. Your choices stay as they were.
- Slides, captions for a clip and time in apps have windows of their own. Ask for one and approve, or drop a PDF or a clip on Buddy.
- Buddy explains a drawing while it draws, and walks to its place while the drawing is still being written.
- Replies start sooner. A request no longer waits for the quick judge, a long conversation is summarised ahead of time, Whisper is told the language you spoke last, and a look at your screen is made ready while you decide.
- Its looks around use shorter instructions and know what today's looks cost and led to. It may try one new scene of its own a day.
- One switch turns on quick actions with TypeSafe and asks for the key. Looks at the screen use the conversation's model, or Sonnet if that is Haiku. Whisper is always used when installed.
- Resolved stickers are counted and listed only when you ask. Large Obsidian tables are cut to a readable size. A long approval says when it doesn't show everything.
- Fixed: a stopped request could end the next one, a private request could lose its mark when a conversation started again, stickers could move or stay hidden when displays or sharing changed, a changed event could be told twice, searching the screen could hang on an app that stopped answering, and a morning with no network at login could end the briefing for the day.

## 1.7.0 — 2026-12-22

- Preview one Telegram or supported messaging window locally, then confirm before sharing that picture with Claude.
- Recover from a malformed photo lookup without reading tool instructions aloud.
- Check sustained Mac pressure and network changes. Optional work backs off when the Mac is busy.
- Keep optional daily activity totals per non-private app, with pause, retention and deletion controls.
- Review spelling locally, caption selected clips and rehearse a public PDF.
- Review two research questions and their cost before starting independent Claude analyses.
- Choose which folders Buddy may search by name or read for cited passages. Revoke access from Settings.
- Review suggestions and save general or temporary response preferences separately from character and personal notes.
- Compare documents, review a batch of moves and ask Buddy to undo unchanged items.

## 1.6.18 — 2026-12-21

- Buddy keeps every new item in a busy feed. Unheard news stays pending. Delivered history and search hints expire after 48 hours.
- Unfollowing withdraws pending stories. Disabling a connector clears its inbox and prepared announcements while keeping your follows.
- The morning briefing tracks readiness by topic. Ask “Which ones?” after a summary and Buddy can refer back to the items you heard.
- A forecast for another city leaves your usual city alone. Saving a new default needs a click.
- Builder folders now need separate permission for ordinary conversation. If an older chat had access through Builder alone, Buddy starts a fresh chat once and keeps your personal notes.
- Buddy distinguishes a saved sticker edit from a finished gesture and checks uncertain edits before trying again. Generated scenes get a separate visual review after a script repair.

## 1.6.17 — 2026-12-21

- Teach Buddy how to spell and pronounce names in Settings → Memory → Personal vocabulary. Keep terms specific to a project or use them everywhere. Automatic learning is off by default.
- Buddy checks uncertain speech before acting and can ask you to review what it heard.
- Spoken versions and units are easier to follow. Buddy keeps the voice you chose for each language.
- After a change of microphone or audio output, Buddy checks whether it should still listen. Interrupted playback no longer counts as a completed announcement.

## 1.6.16 — 2026-12-21

- Buddy now tells the morning briefing in its own words. It can connect stories across channels and suggest where to start. A busy channel no longer gets a separate announcement for every ten videos.
- Sources left out of the overview stay in the daytime queue. Private tasks, mail and stickers still get counts only in the briefing.
- Daytime checks get a compact overview of the backlog. If you enable headline matching, Buddy remembers Jev’s comparisons locally across restarts.

## 1.6.15 — 2026-12-20

- Shake Buddy to pause interruptions for 15 minutes or through a longer meeting in an authorised calendar.
- Daytime updates can cover consecutive topics with independent playback receipts. Buddy keeps unfinished items, groups news, and can postpone or resume updates on request.
- In Advanced, optionally allow TypeSafe to compare feed headlines for related reports.

## 1.6.14 — 2026-12-20

- Buddy can revisit a quiet moment without resetting its usual pace. Stickers and updates share attention during busy periods. Related stories can appear together, and ordinary conversations leave the delivery clock alone.

## 1.6.13 — 2026-12-20

- Reading follows the screen. Eyes move left to right along each line and follow turning pages back to the left. Character creation and review use the same convention.

- Share a character as a ZIP from Settings → Buddy. Personal notes, settings, generated scenes and personality edits stay on your Mac.
- Personal files have their own folder with verified backups and profile or individual character recovery. The previous layout migrates automatically.
- Animation frames are checked in the background, cached with lossless compression and reused when their sources match. Memory and disk caches are bounded.
- Idle companion checks skip unchanged folders. The installed helper reuses its built-in instructions.

- “Who it is” edits personality alone. Resetting it keeps names and voices.
- Open Buddy’s personal folder from Settings → Setup. Installation and first launch prepare its directories. Test builds use separate storage.

- On the first launch after an update, Buddy knows what changed and decides whether to mention it.

## 1.6.12 — 2026-12-20

- The scene critic can compare small movements using positions measured from the same animation frames it reviews.
- Buddy can refer to its two most recent scenes for short follow-ups. Background preparation pauses while a requested scene is pending or the Mac is under severe resource pressure.
- Character Builder checks that the pencil tip stays visible through drawing steps. A failed installation restores the previous character.
- Cancelled approval cards and expired scene jobs release their resources. A failed helper no longer leaves a scene waiting indefinitely.
- Buddy waits for movement and sticker actions to finish before reporting the result. If interrupted, it distinguishes an updated board from a completed carry.
- Morning briefing sources can load together while topics keep their configured order.
- New scenes can borrow relevant examples from earlier work. When a picture fails review, the artist can see the rejected frames during repair. The critic checks the result again.
- Builder can preview a sketch as pixel art locally. You decide whether to share the draft.
- Improved some Ukrainian questions and pronunciation of English names and technical terms.

## 1.6.11 — 2026-12-20

- Pressing Fn early lets Buddy finish preparing the morning briefing. Buddy asks when it’s ready and continues through the topics after you agree.
- Buddy waits for the old ink to disappear and the new drawing to finish before confirming a replacement.
- Ukrainian voices handle word stress at the beginning of sentences more accurately. Supertonic gives yes-or-no questions a clearer rising tone.
- Sandboxed commands in chat, Builder and character creation run without a click by default. They can change files in writable folders. Stricter permission settings still apply.

## 1.6.10 — 2026-12-19

- Switching characters refreshes Buddy’s identity while keeping the conversation. Characters installed by Builder appear in the picker without restarting.
- Buddy reads from the reader’s perspective, turns pages around the spine and keeps the pencil on the ink when drawing with either grip.
- Character Builder combines checks and desktop-size previews, so you can judge how a design looks at its actual size.
- Buddy can adapt a saved animation and use the previous critic’s feedback when you retry a rejected scene. Each new scene still needs visual approval.
- Debug reports give more detail about scene reviews, hand contact, voice selection, briefing order and delayed notifications.

## 1.6.9 — 2026-12-19

- Buddy holds voluntary updates while your Mac sleeps or the screen is locked. Topic searches keep their remaining time, and interrupted news can come up again after you return.
- During continuous playback, Buddy can defer repeated switches between familiar sounds while still noticing new ones.
- Buddy can start speaking a complete first sentence during a pause in the reply. Long conversations can show a brief progress message while Claude summarizes earlier messages.
- Buddy can prepare Claude while Jev decides how to handle a request. Quick actions still work if that preparation fails.
- Usage reports flag partial cost estimates and leave out uncertain totals when a session resumes or its counter resets.

## 1.6.8 — 2026-12-19

- Buddy looks where it runs, even when carrying a sticker. When Buddy draws or writes on a sticker, its steps follow the distance it travels and the pencil stays on the line. New characters must show both directions and move while drawing.
- The scene critic can see brief changes that a larger movement used to hide. When review resumes after an outage, Buddy can check the saved draft without starting the writer again.
- A follow-up scene can reuse the previous writer when its own approved script is the only change to the examples. Every new scene still gets reviewed.
- The optional debug log separates scene queue time, writing, rendering, review and repairs. It also shows writer reuse, cache reads and generated tokens.

## 1.6.7 — 2026-12-19

- Screen-sharing demos show new drawings and allow direct voice replies even in a call. Earlier drawings and alerts stay private. Typed requests still follow the speech setting.
- Short replies and simple lists close after reading time. Interactive cards and unread results stay available.
- Scene creation and review check how the character touches an object and what happens after letting go.
- When a debug log exists, **Settings → Advanced → Health → View usage** shows local activity for today or the last seven days. Subscription limits are tracked separately.
- Buddy starts a fresh background session sooner, carrying forward its recent observations and learned notes. This leaves the conversation and the timing of looks alone.

## 1.6.6 — 2026-12-19

- Buddy can acknowledge a dismissal with a gesture and stop listening for a follow-up. It has clearer guidance for distinguishing praise, a goodbye and words meant for someone else.
- On a repeated request Buddy can check the original timer duration and time left. Ask for “another timer” when you want a second countdown.
- Buddy can use a subtle expression on a factual answer when a larger movement would add little.
- Buddy learns personal preferences and favourite shared moments. It tries to leave out tool instructions, old errors and settings. New “remember this” requests are protected during cleanup.
- Deleting a personal note starts a new conversation to keep earlier summaries from bringing it back. Other notes remain available. Existing Claude Code transcripts stay on disk under Claude Code’s retention settings.
- Buddy remembers inviting you to ask about the update when you reply. The next question can refer to the release without repeating the version number.

## 1.6.5 — 2026-12-19

- Morning briefings use separate topics in Settings order, including followed news. Sticker and task summaries use counts. Paused briefings can resume, skip a topic or end. Daytime updates name the sticker, task or event. Calendar titles stay on the Mac. A title in another language keeps the selected announcement voice. Both queues share delivery history.
- Buddy waits for ten seconds of output from one app before reacting. Idle scenes tied to sound stop after ten seconds of quiet.

- Buddy uses the selected voice for each language. Unavailable voices and failed speech stay silent. English names within Ukrainian speech use Ukrainian pronunciation, including Anthropic and Claude Opus.

- Buddy checks that a pending suggestion about selected text still belongs to the same app and respects changes to judge and selection permissions.
- Feedback can close a conversation with a gesture. Background reflection can connect repeated reactions to a missing scene. The quick judge has clearer descriptions for downloads and laptop performance.
- With debug logging enabled, local timing reports now include the estimated delay from the end of a spoken request to playback.

- Buddy gets a clearer distinction between a direct request and speech heard after answering. Repeated requests keep the latest timer information in view.
- When the quick judge selects an eligible read, Buddy can start a new Claude session while the Mac prepares the result.
- Notes cleanup counts distinct lines. Debug mode shows whether a background drawing was deferred, saved, interrupted or rejected without recording the drawing description.

- Buddy points by hand after checking that the control is still there. Ask for a circle and Buddy uses its pencil to draw a temporary mark.

- Buddy can learn from reactions to a performance and quietly keep reviewed scenes for later. Failed drawings no longer use up the whole week by themselves. Retiring a scene no longer teaches Buddy that you disliked it.

- Buddy can adapt the timing and voice of updates to recent interruptions and link opens. The optional quick judge can clarify explicit feedback in its existing call. Reset beside the speaking pace clears the session’s reactions.

- Buddy can summarize related stories in one update. Completed playback or acknowledgment of a displayed message clears the covered items. Interrupted updates stay in the queue. Settings shows delivery status and individual source links.

- Inspect waiting news, returning reminders, delivered items, expirations and recent look outcomes in **Settings → Follows → News queue**. Failed background looks now wait longer between attempts without delaying your requests.

- A due sticker or task takes a break after Buddy mentions it. Buddy can shorten the usual hour for urgent items. Returning reminders go behind unheard news. Asking about a channel no longer clears unrelated items.

- Buddy checks your follows first for news from your channels. A look can see an older video even when several stickers are due. Failed looks now record a short error category in both logs without copying the error message.

- Turn off **Hide Buddy while screen sharing** in **Settings → your character’s name → Behaviour** to show Buddy and the conversation in a demo or recording. Hiding is on by default. Stickers, drawings and alerts remain private during detected capture.

- An optional Whisper experiment can start local transcription during a pause in a long request. Buddy still waits for you to finish. The switch is off by default.

- Buddy can answer with a gesture, a facial expression or both. When movement is unavailable, it shows a short text alternative without reading it aloud.

- Buddy can start speaking an English or Ukrainian reply at a natural pause while the rest of the sentence is still arriving. A brief opening like “Yes,” no longer hides the next pause.

- Interrupt Buddy and ask “continue” or “explain that.” The next direct request can tell the conversation where speech stopped, even when the full answer was already on screen.

- Buddy checks drawing and sticker routes before moving. It lifts the pencil when a target moves and resumes at the same point on the stroke. Reduce Motion keeps changes immediate.
- Saved custom scenes reuse a matching visual review. Changes to the character, outfit, script, inputs, rendered frames or review rules require another check before playback.

- Buddy can run two independent Claude Code tasks while you keep talking. Approve each task separately, check progress or stop one in Settings → Advanced → Builder. Each completion opens its own report.

- Annotations follow window moves using geometry alone. Switching desktops leaves drawings on their original desktop.
- Buddy changes clothes on request or for holidays in your selected calendars. A requested outfit takes priority. Old outfits without a recorded source stay in the wardrobe.

- **Tidy now** in Settings → Memory: the daily tidy of your cloud notes on demand. You see the result, with what was merged or dropped, and it is saved only when you press Save.

## 1.6.4 — 2026-12-17

- The debug log keeps 90 days. Each older day is summarised into one line of numbers in `Buddy-usage-days.jsonl`, so trends stay; before, the log dropped its older half at 5 MB.

- Feeds (a YouTube channel, a blog) have no limit: they cost no tokens. Other follows share a limit of 200 instead of 20.

## 1.6.3 — 2026-12-17

- Drawings on the screen are drawn by Buddy: the ink grows under its pencil, stroke by stroke. An interrupted drawing waits, and Buddy finishes it when it can move again.
- Gestures and faces can come with the words they belong to, starting as those words are spoken.
- The first words are heard sooner when a reply has several parts: each piece of audio reaches the app before the next one is made.
- Scene review: costume checks include moving poses, and a scene the critic couldn't check in time waits for a matching request instead of showing.
- Compaction is timed in the usage log; two optional experiments (`cloud.parallelJudge`, `cloud.precomputeCompaction`) are in the configuration.
- `check.sh` now times first speech and fails above two seconds.

## 1.6.2 — 2026-12-17

- Sharing or recording the screen hides Buddy, its stickers and its drawings on every display at once, and nothing it says or does by itself comes until the capture ends, two seconds after. Calling it doesn't bring it back meanwhile, and the "Hide while the screen is shared" setting is gone. Its own short looks at the screen don't count as sharing.
- Drawings on the screen stay, on each display they were drawn on, until Buddy wipes them; Esc or another app in front no longer takes them away. A full screen of marks (200) takes no more until some are wiped, and Buddy is told so. A circle round a thing it found for you ("where is…") is a pointer and fades after 10 seconds.
- Notes are kept apart by the model that wrote them: the local model's notes never go to Claude in the cloud, and cloud conversations and their tidying see only cloud notes. Notes from before this version count as cloud, as they already went there. A full notes file still takes new notes: the oldest older lines make room.
- Settings → Memory → **Ask with saved notes**: ask one question with the notes you tick, once, without adding them to the conversation; **Switch to local and ask** sends it to the local model instead.
- The notes files are closed to the assistant's own file tools: it is given its notes, it can't read or edit the files. The Memory tab hides its notes while the screen is shared.
- Replace: after translating or rewriting selected text, Buddy can put the result in its place, with a Replace button or when you ask. Only where the same text is still selected and the app allows it; never through the clipboard.
- Selected text in Electron apps (Obsidian, Slack, VS Code): Buddy asks the app to turn on its accessibility and reads the selection, without touching the clipboard. A selection that is too long is now said instead of silently dropped.
- Settings has a Restart button next to Quit.
- A failed look says what really failed: only macOS's refusal is reported as missing Screen Recording access, other errors are named and logged. Whether the screen can be seen is told with every request, so an old failure, or a summary of one, is no longer repeated as if it lasted.
- Settings → Health shows Jev (off, no key, not asked yet, answering, or not answering) on the Programs line, next to Node and Claude Code.
- Ask Buddy about your usage ("how much of my limit is left?", "/usage"): it tells the 5-hour and weekly limits of your Claude plan and when they reset, as Claude Code's /usage shows them.
- English words in Ukrainian speech are spelled in Ukrainian letters by how they sound («клод коуд», «ґіт хаб») and said by the Ukrainian voice, instead of switching to its English accent mid-sentence.
- Fixed: its eyes sometimes stayed looking the old way after the pointer moved. A new direction is now drawn at once, not when the idle picture next changes.
- Its eyes also follow the pointer in calm scenes whose eyes are free (sitting), never while it is busy with something. A scene says so itself (`looksAround`, in the scene guide), made-up scenes too.
- Ukrainian replies sound smoother: names are written as Ukrainians say them, in Cyrillic, unless their exact spelling matters, and where English words remain, the pieces the voice reads in each language fade into each other instead of being butted together. A Ukrainian clause full of English names is no longer said by the English voice: the voice is chosen by counting words, not letters.
- Web search, maps and Wikipedia look-ups never ask, as web search in Claude Code doesn't: they no longer take a click once anything private was read, which in one long conversation meant nearly every search. A search's words can now carry private text to the search provider without a click. Your own ask or deny rule for web search still holds.
- Reading the selection never freezes Buddy behind a hung app: each Accessibility call waits half a second at most, and none follows one that went unanswered. While another app has secure keyboard entry on, it says so instead of "the app did not report selected text".
- Translating with Fn now also works with editors that give Buddy a selected range and can return the text for that range. Buddy drops stale selections, reports missing Accessibility access and asks for a shorter passage instead of silently cutting off a long selection.

- Buddy can see how often it has chosen the same activities, how long it has actually played them recently and how long tired scenes need to rest. Reordering the same tired set no longer wakes it again.
- An invalid list of activities keeps the current plan. An empty list still means rest.
- A stuck look times out after 30 seconds so newer changes can be considered. A look checks for edits to learned preferences before saving its answer.

- The morning briefing is said whole: the spoken length is counted for each part, not across the briefing, so a later topic is no longer cut to "the rest is on screen". The briefing skill tells it each part's border.
- An answer too long to say whole stays on screen to be read, instead of leaving 1.5 seconds after the voice stops.
- Faster answers: Claude Code compacted the conversation before almost every request (about 10 seconds each), because the compaction point, set as a share of its window, fell below what a compaction leaves. It now compacts at 70,000 tokens as meant.
- It tires of a scene: boredom grows while a scene plays and fades over hours once it stops, and each look sees how tired it is of each. A scene tired out stops at the end of its round and the next of its set follows at once; when the whole set is tired out, a fresh look chooses. Kept across restarts, for each character.
- A look can tie a scene to something the app senses (dancing while sound plays, sleeping while you are away): it tires four times slower while that holds.
- It learns from your strokes and shakes: each is told with the scene that played and what it came after, counted by scene and fading day by day; once a day, how fast it tires and how long it takes to recover are tuned from what your shakes came after, within limits.
- Its looks draw a new scene at most once a week.
- A look session now holds 64,000 tokens before it starts afresh (was 12,000, about one look).
- Every scene says when it suits, in plain, fair words: the descriptions of the shipped characters were reviewed so that no scene is favoured by broad wording. A new scene without what it shows and when it suits is sent back to be mended, and a character with one doesn't pass its check.
- A dance ends sooner when the music stops: sound counts as stopped after 10 seconds of quiet, not 20. A longer gap between songs ends the dance; the next song brings a fresh look.
- Music it first took for speech now reaches it: a change in what the sound its last look was made in sounds like always brings a fresh look, as the sound's stop does.
- Music that starts while it ignores sound now reaches it too. Each look chooses how long a new sound must play before it wakes it (10 seconds unless it says otherwise): short clips end before that, music that goes on gets a fresh look. Ignoring sound now covers only the sound it has already heard.
- A fresh look session is no longer shown which scenes its earlier looks chose or what they ignored: given those, it chose the same again, so one scene filled most evenings and sound was ignored before any played.

## 1.6.1 — 2026-12-15

- A scene chosen while sound played (dancing to music) no longer goes on after the sound stops: the stop now always brings a fresh look, even when that look chose to skip other sound changes.
- It no longer knits most of the time: the look's instructions gave "knitting" as their example of what to choose, and the model copied it. The example now names no scene.
- The principles explain what "the assistant can't change itself" means.
- Each look now knows how long each scene has played today, so "tire of it after a while" has something to go on.

## 1.6.0 — 2026-12-15

- First public release.

- Two characters ship now, the octopus and the alpaca; Claude and Pooh and Piglet are no longer in the repository (shared separately as character folders).

## 1.5.8 — 2026-12-15

- One conversation that lives on, as in Claude Code: no new conversation after 30 quiet minutes, and a restart or an update goes on with it. Claude Code compacts it by itself once it passes 50,000 tokens (no more compaction after a quiet while); its notes about you are written then. Its session file is kept as Claude Code keeps it.
- If a conversation can't be taken up again, it says once that it lost the thread.
- The morning briefing, reminders about stickers and hide and seek now work with a notes folder that isn't an Obsidian vault. The Obsidian skills moved to their own plugin (`vaultPlugins` in the settings file), loaded only in a vault.
- New notes and documents start with no properties unless the settings file names them (`properties`), and moves are kept inside folders only where it names them (`areas`). Of `assistant/config.local.json` only the closed places are still read: everything else belongs in the data folder's `config.json`.
- The helper tests run by hand use folders of their own, as under `check.sh`.
- Notes work the same in any folder of Markdown files: `search_notes` (was `vault_search`) and `move_note` (was `obsidian_move`). In a plain folder, or without Obsidian's command-line tool, a move is a plain rename that says how many notes mention the old name; in a vault with it, Obsidian moves the note and updates its links. `obsidian_links` comes only with the command-line tool.
- A character is one folder (`character.json`, `character.js`, `character.md`, `scenes/`, `worn/`), the same wherever it is: those that ship in `assistant/characters/`, your own folders (`charactersPath`), and the data folder's `characters/`. `node bridge/sketch.mjs install <folder>` copies one in whole after checking it, `export <id> <folder>` writes `<id>.buddy/` to share. The app knows no character by heart: the list comes from the helper. Your changes from Settings moved to `character-overrides/`, costumes to `made-worn/`.
- Drop a character's folder on the mascot to add it: a card says what it is (each scene is tried first, shut away) and nothing is copied until you click Add.
- Shorter instructions: a look around is no longer given the parts about meetings, cards waiting and macOS's warnings until one comes; a change of name or character tells the conversation only what changed; the builder's folders are named only when they change.
- Settings → Scenes: the two lists are now called "Default scenes" (those it came with) and "Invented scenes" (those it made up itself).
- The octopus's thinking and listening dots are a coral of its own.
- Renamed: bundle id `local.buddy`, data folder `~/Library/Application Support/Buddy`, logs `~/Library/Logs/Buddy-*`, signing certificate "Buddy Signing". macOS asks for its permissions again once.
- `setup.sh` checks Node 20 or newer, npm and Claude Code's sign-in, names a Node or Claude Code found only on the shell's PATH in your settings so the app finds the same one, and sets up a local model through Ollama (`--local`). Voice models live in the data folder (`voices/`), so the project folder can be moved or deleted.
- The code that moved Buddy Next's data and the old lessons and memory is gone: those moves are done.
- A first launch opens Settings at Setup, now right after the language. The default notes folder is `~/Buddy` (outside the folders macOS asks about), made ready to use: `Assistant/Documents/` and `Notes/`.
- Inside, for whoever reads the code: the helper's security policy is in `bridge/policy.mjs`; the app's `Model` is in `Model.swift` and `Model+Requests.swift`; Settings is one file per tab; the screen features are in `app/Screen/`; `assistant/` is split into `prompts/` (the conversation's instructions are `CONVERSATION.md`), `config/` and `plugins/`; every test is under a `test/` folder.
- A block in your settings file (`cloud`, `builder`, `around`…) can change one value and keep the rest of what ships; before, it replaced the whole block.
- The README is one page; the reference is in `docs/`, with why things are as they are in `docs/decisions.md`. The project has a licence (MIT), a third-party list, and pages on contributing and reporting security problems.
- Shorter instructions for writing a scene: two example scenes instead of four (its newest own one first), and the rule for working out dates said once. A wake-up or other event now gives the date too, not only the weekday.
- A new sticker's colour: board_add says where the stickers' colours are (its status, else board_list), and board_list says it shows them.
- Settings → macOS must allow also lists Speech Recognition once it has been refused, so it can be allowed again from there.
- `setup.sh`: Enter now means yes for the English voice, and a failed download says so; `--holos` looks for Python 3.10 or newer and, if it can't build the stress data, says what to install and still builds the app; `--whisper` offers its model only once whisper.cpp is there; `--check` no longer opens Apple's installer on a Mac without the tools.

## 1.5.7 — 2026-12-15

- It learns from how you take its scenes: what you do after a scene or gesture it chose is kept, as for its words, and its looks see how often each of its own scenes has played. What you welcome it does more; what you don't, less, or it lets that scene go.
- New scenes come for a reason (something it keeps lacking a scene for, or a moment worth marking), not at random, and it doesn't announce them. One its look wants while another scene plays is now drawn and kept for later instead of dropped.
- What its looks learned about you can be up to 1,500 characters (was 600), and a look is told when it wrote more.
- The log now gives the critic's reason when a scene is stopped.
- The morning briefing comes in the answer to your first words, with one "Good morning", instead of a second turn after it; it is gathered before you speak and kept fresh.
- Its notes about you speak of it as "the assistant", never by its name, so its own name is no longer taken for yours.

## 1.5.6 — 2026-12-14

- Fixed: a request said while the selected or copied text is shown is about that text, as typing there or its buttons are ("translate" said under a selection didn't see it).

## 1.5.5 — 2026-12-14

- Fixed: Buddy always goes to what it changes (a sticker, a drawing or pointer on the screen) and does it with its own hands; the assistant can no longer choose to stay put, only which scene plays there. A scene playing gives way, it goes also when you are not at the keys, and drawings begin once it gets there. Cleaning up its drawing, it goes there and wipes it off.

- Fixed (tests only): the very-first-start film check no longer fails now and then; its made-up films had empty frames.

## 1.5.4 — 2026-12-14

- Fixed (tests only): the typing-window check no longer fails when you type while the checks run.

## 1.5.3 — 2026-12-14

- Fixed: with a hat on, the thinking dots, a sign and an umbrella sit over the hat instead of on it; a sign over its head now takes the thinking dots' place.

## 1.5.2 — 2026-12-14

- Added: every character nods "yes" and shakes its head "no"; both are required scenes, so a character you make has them too, and they can't be removed.
- Added: while it stands by, its eyes look towards the pointer (Settings → its name → Eyes follow the pointer).
- Added: at its looks Buddy may show a small remark in its cloud without speaking it; it stays until you click Buddy or talk to it, and only then counts as told.
- Changed: while a new scene you asked to see is being drawn, the mascot shows its thinking scene; a new scene it chose by itself never keeps you waiting, and if it comes after the answer it is kept for another time.

## 1.5.1 — 2026-12-14

- Added: the Scenes tab in Settings lists every scene of the chosen character that its moods don't need; each can be removed and put back, except one the app shows by name.

## 1.5.0 — 2026-12-14

- Fixed: in hide-and-seek the piece that peeks out is cut from the character's own head, feet or side, not from a box made for the octopus.
- Fixed: at the very first start the mascot shows at once: the app now ships each character's idle and arrival films.
- Changed: the card's "Always (reads only)" is now "Always (it says it only reads)", with a tooltip: that a tool only reads is the connector's own word, which Buddy can't check.
- New: ten pastimes for Pooh and Piglet: the balloon, a jumping rope, honey, a bee, swinging feet, soap bubbles, a kite, snowflakes (in snow), a puddle (in rain) and stargazing (at night). They now sit on the ground, also when sleeping and at the laptop.
- Changed: the morning briefing's slow parts (Wikipedia, the weather, counts through connectors) are fetched when your day starts at the Mac, so after your first words it comes in seconds, not a minute. If it is still being gathered when you speak, Buddy shows its thinking scene.
- Fixed: a Ukrainian answer that named an English meeting or file in quotes could be read partly by the English voice. What stands in quotes no longer decides the voice.
- Fixed: a new scene you asked for that took over a minute was dropped, and one the critic stopped vanished without a word. A late one now plays when it comes, Buddy knows which scenes are being drawn, and it hears what became of each, also after you asked something else meanwhile.
- New: "let's continue this in Claude Code". It writes a brief, and its card opens Claude Code with it in one of the builder's folders, in Terminal or the Claude app. Only the brief goes, shown whole on the card.
- New: an **Advisor** setting for the builder (Opus by default) and the conversation (off by default): Claude Code's advisor, a stronger model it may consult when it chooses. Only models at or above its own are offered.
- New: the builder takes follow-ups. "Also add tests" goes on with its last task in the same copy, after a card that names it. The task's Claude Code session is kept while its copy exists and removed with it, or when a new task starts.
- Changed: a card to follow a web page has an **Always** button of its own; following a topic or through a connector still asks every time. If you had chosen Always for page watches, it carries over.
- Changed: a web page you want watched ("tell me when tickets go on sale") is now a follow, listed in Settings → Follows with the rest and sharing their 20. It still tells at once, even in quiet hours under "!", and ends at its date (a week unless you asked). Page watches you had move over by themselves; folder watches stay as they were.
- Changed: sticker reminders come from its looks, like news: every open sticker waits in the queue with its numbers only, a due one first, and its looks choose when and which to bring up. The Off/Light/Normal/Persistent setting, the day's reminder wake-ups and the Friday wake-up are gone; Settings has **Stickers go to Claude** (on/off) instead.
- New: "remind me less", "every two hours" and the like reach its looks as your words, and they set their pace by them. While a sticker due today or overdue is not started, a look comes at least once an hour.
- Changed: "what else is on your list?" or "any news?" goes down everything that waits; news told this way waits no more.
- Changed: the offer to take faded resolved stickers off comes at the morning briefing.
- Changed: the voice speed in Settings is kept for each character, as its voice is.
- Changed: making your own character with the builder goes in six sittings: your design or a page of 20 proposed ones, rounds of small changes, every scene playing as GIFs on one page to agree (`sketch.mjs page`), rounds on those, who it is, then install and choose it.
- Changed: during a focus timer its body does what its look chooses, quietly; writing and reading every 45 seconds is only for when no look has chosen. A focus timer starting, breaking or ending brings a look.
- Changed: another Claude Code session finishing is told to its looks, which choose whether to mention it (with no look, the app still says one that ran 2 minutes or more).
- Changed: it celebrates only when its reply chooses to, not after every job that used a tool and took 8 seconds.
- Changed: a shake after a new scene no longer means "take it out" by rule; the conversation judges what you meant.
- A fourth character to choose in Settings → Buddy → Character: Pooh and Piglet, in the old book look. Pooh is the one who speaks, often for the two of them (Пух in Ukrainian); Piglet (Паць), small and pink in a green jumper, holds his paw, joins in every mood and helps: held up on Pooh's arm he writes the stickers, he carries the magnifying glass, he hides his eyes when something goes wrong. In winter Pooh has a red hat and Piglet a blue scarf; in rain Pooh holds the umbrella over Piglet.
- Changed: its look now chooses how long each idle scene goes on ("reading 20, knitting 3"); the decider that was asked at the end of every round is gone, so idle scenes cost no calls between looks.

## 1.4.8 — 2026-12-13

- Fixed: a sticker changed, added or removed behind another window changed by itself; the character now always walks there, lifts it above the windows to write, carry or remove it, and puts it back on the desktop.
## 1.4.7 — 2026-12-13

- With debug logging on, the log now says why the character stayed instead of walking to a changed sticker (it chose to stay, or the request was over).

## 1.4.6 — 2026-12-13

- Attached pictures go with the request itself, so it sees them at once (it no longer has to open them first); other files stay paths it reads when needed.
- It understands a request in its context first: with a picture attached, "draw on it" is about that picture, not the screen. When what you mean is unclear it asks one short question, or, when the act is quick to undo, does it and says what it assumed; it no longer says it has no tool for something it can do.
- Drawing over the screen and the builder are always at hand, with no loading step; changing a file or an image is the builder's work.
- With the quick judge on, a request with files no longer waits for it; its words alone (never the files) give the first face.
- The builder asks far less: like Claude Code itself, its commands that run inside the sandbox go without a click, and your allow rules allow; a command that leaves the sandbox still asks.

## 1.4.5 — 2026-12-13

- Fewer tokens: a conversation whose history has grown large is compacted after 4 quiet minutes, not only after 15 minutes.
- Fewer tokens: each request tells the conversation only what changed in the status since the last one (the stickers' list only when it changed); in full again after a compaction.
- Fewer tokens: the rarely used tools (finding things on the screen, the newest screenshot, the selected text, custom pictures in the bubble, games) are loaded only when a request needs them, and the conversation no longer carries Claude Code's Grep and Glob.
- Fewer tokens: while you are away at night, a change in the weather no longer wakes a look; the next look sees the weather as it is.
- One morning routine instead of two: the looks around no longer greet you with the weather and stickers when you come back; until the morning briefing is told, Buddy says nothing of its own (macOS warnings still come), and the answer to your first words knows the briefing follows it.
- The Supertonic Ukrainian voices no longer swallow sounds and words at a faster Speed: the voice speaks at its own pace and the player speeds it up, keeping the pitch.

## 1.4.4 — 2026-12-12

- The README is rewritten: golden rules, concepts, install, how to interact, every feature and every setting explained.
- The Briefing and Follows explanations in Settings match how they work: the briefing comes after your first words of the day, in parts; feeds are read hourly.

## 1.4.3 — 2026-12-12

- Words said before a tool (such as "Let me look where your tree is") are spoken when the tool starts, not saved up and spoken together with the answer after it.

- Watched web pages are kept in files of their own, so the watch list is no longer rewritten with every page (up to 2 MB each) at each look; older lists move over by themselves.
- Settings reads its files less often while open (the settings file, notes, the character's text and things to wear).
- Clean-up: the app's handling of tools and approvals is in a file of its own; repeated wording in the sticker tools is shorter.

## 1.4.2 — 2026-12-12

- Drawing on the screen can paint: free-hand lines of up to 64 points, boxes, circles and closed shapes filled with a colour, and up to 200 marks on the screen instead of 24 (Buddy is told when the oldest go). It may draw a picture when you ask for one, not only diagrams.
- A Google Maps address no longer goes through "open link", whose card asks every time; places and maps go through the map, whose Always you already gave.
- A request with a file that loses the connection is no longer sent again later without its file: Buddy says it couldn't reach Claude, and you ask again once online.
- Stickers left on a display that is no longer connected show again on the screen at hand.
- A look that names the same worn things in another order no longer counts as changing clothes (no false "chose to wear" and no redrawn films).
- Buddy's own short line (such as after an update) that can't show because an answer waits unread now reaches the next conversation instead of being lost.
- After the speech model downloads, the message names your call key and comes in Ukrainian too; the character tooltip in Ukrainian matches the English one.
- A follow through a connector no longer loses its result when a topic before it is empty, nor stops using the connector when it was not ready at the first look.
- Scenes and things to wear whose script holds a "$" are written as they are; a scene or a thing to wear that fails no longer leaves the app waiting.
- Clean-up from a code review: one shared web session for feeds and watched pages, fewer repeated reads and checks, unused code removed.

## 1.4.1 — 2026-12-12

- The morning briefing comes in short spoken messages, a topic each: good morning with the date and the day, a moment from history, the weather, stickers and meetings, then mail and your own topics. Each shows and is said once the one before is done; speaking to it stops the rest. It no longer asks whether you want a standup first.
- Fixed: the morning briefing is gathered after your first words to Buddy that day and told as soon as it is ready (after the reply, if you are still talking); before, it could miss your first words and wait for the next ones. Its facts are no longer cut to 400 characters, which had dropped the Wikipedia part. "This day" reads only the parts of Wikipedia's day it uses (about 185 KB instead of 780 KB).
## 1.4.0 — 2026-12-11

- The morning hello waits until you first speak, type or click to Buddy that day, not when you open the Mac; it answers you first, then greets.
- The morning hello opens with the date, one of today's observances and an event from that date, from Wikipedia's "on this day" (Ukrainian or English, as the app speaks; only the date goes there). "This day" is a briefing topic in Settings, first in the list.
- A name typed in Settings is kept without pressing Return, always for the character it was typed for: each character keeps its own name and voices, and they come back when you pick it again. A name given in one language is used in the other too until you give one there (Мурка is Murka in English). The character list follows the language chosen ("Alpaca", not «Альпака», in English).
- A third character to choose in Settings → Buddy → Character: a white alpaca, in flat blocks like the others with a hair-thin grey contour so it shows on a white screen, and a hood of wool round a tan face. It has no arms: it nods, stretches and bows its neck, pricks or flattens its ears, lifts its tail, carries things in its mouth and lies down to rest, and it faces the way it trots. It plays every mood the app shows by name, and wears its own hat, sunglasses, umbrella (standing in the ground beside it) and signs. Its ears and tail move a little by themselves, and some of its moods face left; it has no pastimes of its own yet.
- Follows start with five topics, given once: AI news, cinema and shows, science and space, prizes and awards, records and curiosities; stop any you don't want. Topics are looked up for neutral news (no politics, religion or sports unless a topic is about them), and up to ten can be followed.
- New scenes are drawn only at a look with nothing to say, inspired by what it has been telling lately; a remark comes with a scene it already has, so its words never wait. With 60 made, a new one lets one of its own go.
- Your own things wait to be told too: a sticker due today or overdue (and one left untouched for a week), an event added to or changed in your calendar (by its day and time only, never its title or place), and, through a connector you follow, a new task (told at once) or that new mail arrived (nothing of who or what). Put-off stickers, a quiet day and board reminders off still hold. With the weather on, a change coming in the next hours is told as it comes, for it to judge whether it is worth a word.
- It speaks up at its own pace when something waits: about every 15 minutes to begin with, and more or less often as it sees how you take its remarks (stroking, shaking, answering, opening the link, or nothing) and how much waits. Settings shows its pace, with Reset.
- News from what you follow no longer goes to the conversation as an event. It waits in one queue, your order first (something through a connector, then a feed, then a topic), and old news goes by itself after a day to three. Its looks around choose a good moment and tell one in their own words, with the link as a button under them; words with a link now stay after being spoken, until you click or something else comes. "What was that news?" lists what waits and what was told lately. Feeds are now checked hourly by default.
- No more limit of 12 unasked things a day. Instead, Settings has "Tokens a day for what it does by itself" (1,000,000 to begin with): its looks around, the lookups for your follows, the checks through your connectors and the scenes it draws by itself are all paid from it. It is spread evenly over the hours outside quiet hours, so a busy morning can't use up the evening. With the debug log on, what each part spent is logged.
- Its looks around are no longer thrown away when a newer one goes out while they are answered: their tokens were spent, so they are used.
- Street View is found out of sight: Google's own page is loaded in hidden windows inside the app, several spots at once, and only the view found opens, once, turned toward the place; no more tabs flashing through the tries. Google's own photos win over someone's photosphere; the conversation is told how far the view is from the place and which kind it is. Views found are remembered for a month, so asking again is instant. If Google's page doesn't answer out of sight, the visible search runs as before.
- Fixed: during a call, a scene you asked for ("show your tongue", "jump on one leg") didn't play: only the words came. It now plays; what it does by itself still keeps still in a call.

## 1.3.0 — 2026-12-10

- New: follows. Ask it to follow a channel, a blog, a newsletter or a releases page; with a click, the app reads that page's feed every few hours by itself (no tokens) and tells the conversation what is new, which decides whether to mention it. Topics with no feed are looked up at its wake-ups as before. Settings → Follows lists them, with Stop following. Old "Follows:" lines in its notes move there.
- Topics you follow (with no feed) are looked up on their own, daily unless you asked otherwise, all due ones in one lookup, and what is new comes with the page it was found on; before, they were looked up only at its own wake-ups, so with no daily wake-up never.
- New: when an answer is about a web page (something new in what you follow, a search result), a small button with the site's name under it opens the page. Nothing opens until you click.
- New: costumes. On a holiday (or whenever its taste says so) a look can have something made to wear that it doesn't have: a colour for its body and one small piece, such as a red coat with a Santa hat. It is drawn once, checked by the critic, kept, and put on when ready. Settings → Scenes lists the things it made; Remove takes one off and deletes it. It costs a writer and a critic on the cloud, and counts as one of the day's unasked things.
- New: follow things through a connector you added (an X account, a GitHub repository's releases, mail from someone): with one click that names the connector, a small background session checks it daily (or as often as you asked, hourly at most) with only that connector's reading tools, and what is new comes like a feed's news. Mail is listed, never opened.
- New: a morning briefing topic can be a number counted through a connector ("add my unread mail to the briefing"): counted before the briefing, and only the number reaches the conversation.
- Fixed: Street View of a place away from a road (in a park, on a square, by a river) often found nothing though there were views nearby, and it kept trying again. It now looks on the nearest paths and roads first, and when there is none it opens the map and tells the assistant that trying again finds the same.
- Fixed: telling it how its scenes should look ("no food in your scenes") often got only a "Deal!" and nothing saved. Now it offers to add the rule to your style notes, with a click.
- Fixed: in Ukrainian, the Settings tabs were hidden behind "»" ("Navigation Tab Bar"): a tab name as long as "Налаштування" hides the whole bar, however wide the window. The first tab is "Основне" in Ukrainian.
- Fixed: English words in a Ukrainian answer (a meeting's title from the calendar) were read with Ukrainian letters. With Supertonic they are now read in English, in the same voice.
- The weather tool gives the forecast up to a week ahead, so "what about tomorrow?" no longer goes to a web search (which asked for a click). A village with its region ("a village, Kyiv oblast") is found by Apple's map search, where Open-Meteo found nothing or the wrong place.
- The morning briefing has no fixed hour: it comes when your day starts, the first time you are at the Mac after the night (your quiet hours, or 00:00–05:00), so starting at 8 or opening the Mac at 10 both work. It greets you and offers a quick standup first, and briefs you only on a yes.
- Fixed: in Settings, switching to another tab after folding sections left the window short; it now fits each tab.
- Settings is wider; "What it knows" is now "Memory".
- New: the morning briefing. The morning look at the board now comes even with no stickers, with the day's facts as counts: stickers, meetings to come and when the first is, reminders due today or overdue, birthdays, and (with the weather for its looks on) today's forecast. A new "briefing" skill teaches it to say a short word, or nothing. Settings → Briefing.
- New: topics of your own in the morning briefing. Ask "add my GitHub pull requests to the briefing" and, with a click, it keeps a line of what to look at (and through which connector), looked at with its tools every morning.
- New: a Briefing tab in Settings: when the morning briefing comes, and its topics in order, each with a switch, dragged by its handle to an earlier or later place; your own topics have Remove. The weather switch there is also the weather it dresses for.
- New: holidays. Tick the public holiday calendars in Settings → Holidays; on a holiday its looks hear the day's name and it likes to dress up for the whole day, by its own taste. Its looks also know since when it wears each thing and what it took off today (and whether a shake brought that), so it decides itself when to take it off.

## 1.2.2 — 2026-12-09

- Fixed: stickers changed in a reply that began with a scene of its own (working, say) were not acted out: the mascot "was performing", and they just vanished. The reply's own scene now gives way to its sticker acts, drawings and moves; a scene from anywhere else still keeps it where it is.

## 1.2.1 — 2026-12-09

- Fixed: when several stickers were changed in one answer, the mascot acted out only one and the rest changed by themselves. It now sees to each in turn, and each shows as it was until it gets there.

## 1.2.0 — 2026-12-09

- New: the mascot handles the stickers itself. It brings a new sticker blank in its hands, puts it in its place and writes it; it writes a change over the old words; it carries a sticker moved to another column; and it carries one taken off the board to the screen's edge, where it fades.
- Changed: what the mascot wears is its own choice, made as it looks around, from the date, the time and the weather, instead of fixed rules (a hat below 5 °C and the like). It wears it in every scene, pastimes such as sitting too, except where a scene has something of its own there: building a snowman in its own cap, it doesn't put the hat on over it.
- Fixed: its body never tired of a scene: the decider said "go on" at every round, so a scene ran until the next look, once an hour. It now keeps at a scene for some minutes and then turns to another, or rests.
- Fixed: in hide and seek it set off while still saying "close your eyes" (the last words before the hide were held back until later), and it could sink into the floor where it stood, come back up and only then run to its place. It now sets off two seconds after its words end, and walks there before it sinks.
- Fixed: after a desktop switch while a conversation was open and waiting for your next words, it popped up with a wave instead of walking in from the edge.

## 1.1.1 — 2026-12-09

- Fixed: a scene its body chose by itself right after a look had played it once as a gesture froze after its first round (the snowman, snow and all), and another idle scene could be drawn as that gesture's scene.

## 1.1.0 — 2026-12-09

- Hide and seek "by a line" also finds soft edges in the desktop picture, such as a horizon or the side of a building, and places the piece exactly on a hard edge.
- Its scenes between conversations go round for as long as fits: at the end of each round the quick judge (Jev), or with Jev off the looks' model, decides whether it goes on, changes to another scene or rests; the looks' model may say several rounds at once, so it is asked less often. Its looks no longer choose how many times in a row. Sitting, reading a book, knitting and stargazing sit down once and get up once, however long they last, instead of standing up and sitting down again at every round; a change waits for the end of a round.
- With the quick judge (Jev) on, it picks the group of rarely used tools a request needs before it goes, so their tools come with the request and need no loading step; a simple action (sound, playback, a timer, the time) is done with no conversation turn at all; and when you plainly ask to be told your calendar (today, tomorrow, this week), reminders, board, today's weather or what's new, it is looked up while the judge answers, so the answer comes a turn sooner. A request waits for the judge (about 0.3 s). Debug mode logs the group, how sure, how long it waited and what was looked up.
- Every request carries less: its rarely used tools (drawing on the screen, watches and wake-ups, the builder, the Mac's health, its scenes, files and Shortcuts) are loaded only when a request needs them, by group. About 5,700 fewer tokens per request; the first use of such a tool in a conversation takes one more short step.
- Hide and seek: it tells you to close your eyes first and sets off only once it has said so, so you don't see where it goes.
- Fixed: when a reply changed language (Ukrainian, then an English name or title), the two voices could speak at once.
- Fixed: hide and seek. Every hide was answered "the app is not up yet" while it walked and hid anyway, so it told you it couldn't and tried again. It is now also told whether hiding by a line on the screen is allowed, so it can choose it.
- Fixed: pressing Fn while it was talking opened the microphone only 0.6 s after its voice stopped, and a short request could be lost. Cut off by you, it now listens at once.
- Fixed: when it walked somewhere (an act, hiding, a desktop switch) its running scene had no way to look, so its eyes were missing and it seemed to run with its back to you. It now runs looking the way it goes, as in catch me.
- Debug mode logs each desktop switch: whether it walked in, or why it only appeared.
- Fixed: between two rounds of a scene, or two scenes with no rest, it showed its standing pose for a moment (up to a quarter of a second); the next one now follows at once.
- After you switch desktops, it walks in from the side of the desktop it left and stays just inside the edge, instead of appearing and waving (it still appears where it stands when it can't tell which way you went, or with Reduce motion on).
- Its looks choose how many times in a row a scene plays (reading five times over, say), and a new look can end the run at once to do something else, as when a song starts.
- Debug mode logs again every scene it plays between conversations, and what holds it still or makes it rest, with the reason (once when it begins).
- Its own folder in the vault (`ASSISTANT/`) is its own: it makes, changes, moves and deletes there with no card (deleting puts things in the Trash). Hidden files, `CLAUDE.md`/`AGENTS.md` and anything that looks like a secret still ask. The rest of the vault is read-only to it, except daily notes, the board and moving a note (with a card).
- While it works on something for you (a request, a scene you asked for), it shows its own thinking scene, whatever tool it uses: no more dots beside its head, and no separate looks for reading, searching or writing.
- Fixed: holding Fn while it worked stopped it, but the microphone opened only once the helper had confirmed the stop, so words said before then were lost. The request now ends at once and it listens while the key is down. Debug mode logs what became of words it heard but didn't send.
- Fixed: a request made right after a quick answer (the time, the volume…) could end at once as "stopped", or get no answer at all when the quick action was slow.
- Fixed: the app could quit by itself right after the microphone opened, when a Bluetooth headset changed its sound format (going into call mode). The microphone is now started afresh in the new format instead.
- Settings is lighter. The window is as tall as what is open, and a click anywhere on a section's title opens or closes it, as on the long lists inside (Who it is, Read without asking, Connectors, Builder). The kept scenes and what it has learned have tabs of their own (**Scenes**, **What it knows**).
- At the first start Settings opens on **macOS must allow**: what is still missing of Microphone, Accessibility, Screen Recording and Calendar and Reminders, each with an **Allow** button. The list stays at the top of Settings while anything is missing.
- Always on, with their switches gone: speaking replies, acting things out, meetings and reminders when due (with titles), keeping slow answers, the reminder when a card waits, the selected text when you say "this", a look at the screen when you ask, stickers on the desktop, and your Claude Code rules (a settings file that can't be read is left out, and you are told once). The call key keeps its choice of key. The "Style and limits of new scenes" box and the city field are gone: for the weather it uses the city it knows from its notes, or asks you once.
- A newly chosen voice or character says "Hi, I'm Buddy. Let's have some fun together!" (in Ukrainian «Привіт, я Жучок. Давай розважатися разом!»).
- After tidying its notes about you it no longer shows "Noted: …"; the lines are in Settings → What it knows.
- Fixed: approval and question cards were 300 points tall however short their text; they now fit it.
- Fixed: language mix-ups. Words it says by itself (after a look, a timer, a dropped file) are told to be in your language, and a sentence in the other language is read by that language's voice instead of your language's.
- Fixed: with two screens, switching desktops on the other screen made the mascot play its "appear" scene; it now follows only its own screen's desktop.
- Fixed: after switching characters, a scene the old character had been playing could carry on.
- Fixed: after a restart the mascot stood still until its next look, and stayed still all day once the day's tokens for looks were spent. It now carries on as its last look chose.
- Looks around last longer: a re-read from the cache counts a tenth of the day's 600,000 tokens (its real weight), about five times more looks for the same spend, and starting the app begins the day's count afresh.
- The hide and seek option moved from the character's settings to **Features → Games**.
- Fixed: the app spent about a third of its main thread re-reading the characters' scene list; it now takes a fraction of that, so it uses less CPU and battery.
- Learned instead of fixed: when to say a meeting (its looks choose, up to an hour before, from how soon you clicked the last ones; 5 minutes when no look can be had), whether a slow answer waits on screen until you've seen it (the reply marks it), and whether and when to remind you of a card waiting for your answer (its looks choose, within quiet hours and the day's limit). Looks learn only when a meeting starts and whether it is online, never its title or place.

## 1.0.0 — 2026-12-08

The redesign: the assistant is taught, not programmed. Code keeps the borders; what it says, does and shows is its own choice. It replaces the prototype (0.17).

- Every request goes to Claude, on Sonnet at low effort by default (`cloud` in `config.json`; in a test of 67 requests it got 66 right). The phrases the app answered by itself are gone, with the "Instant commands" switch; tools cover what they did. Two shortcuts stay: "stop" (or «стоп») on its own ends listening, and "Note: …" / «Нотатка: …» goes straight to today's note.
- It directs its own body: each reply begins with a hidden stage line that names one of its scenes (or a new one to be drawn), its face, and whether the conversation is over. Goodbyes are understood, not looked up in a list, and words not meant for it (someone else, the television) get silence.
- Between conversations it looks around by itself: a change around the Mac (sound, a call, the charger, a macOS warning, you stroking or shaking it, waking) brings a look, taught by `assistant/LOOK.md`, that chooses a gesture, how it carries on, when to look again or what to skip until then, and, rarely, words. Looks spend at most 600,000 tokens a day (`around` in `config.json`). The coded dancing, yawning and drooping, and the "Live in your world" switch, are gone.
- It learns how you take it and your usual pace. What your strokes, shakes and answers teach it, it writes in its own sentences (`looks.md`); your pace is counts only (`rhythm.json`), never what you asked. Both are in Settings → Buddy → What it has learned, with **Delete** and **Forget**. Ask "why did you dance?" and it can tell you.
- It sees the lie of the desktop and moves about it: the screens, which apps' windows are open and roughly where (never titles or contents; private apps unnamed). It walks to a window, a screen or a sticker, hides behind an edge, and has no home corner. Hide and seek is played by the assistant itself, from a skill.
- **Look at the screen when I ask** (off) takes no card: it looks for half a second, and Esc or "stop" calls it off. **Hear what the Mac plays** (off) answers "what did he just say?" from the last 30 seconds, kept in memory only and written down by Whisper on this Mac. A look is also told what kind of sound plays, by macOS's on-device sound classifier. Apps under "Never pictured or heard" are left out of both.
- Unasked things keep to the borders you set (Settings → Buddy): quiet hours, a number a day (12), a call, focus and a shared screen hold them, and what was held is mentioned when you next speak. With **Hide while the screen is shared** (on) the mascot and stickers hide while the screen is shared or recorded. **Appear if urgent** (on) lets what you asked to be told, and a macOS warning it finds urgent, show under a big "!" within those borders, not spoken.
- It can come back by itself: wake-ups it sets (kept across restarts), topics it follows, web pages it watches (each watch takes a click; local pages can't be watched) and a morning look at the board (Settings → Features → Stickers, from 09:00). Sticker reminders are its own judgement, by its "remind well" skill; the fixed schedule of cards is gone.
- Acting out: when it adds, changes or takes off a sticker, draws on the screen or points at something, the change shows at once (drawings no longer grow behind its pencil), and it runs there and plays that act's scene; another scene, how long, or staying put is its own choice. A board change you make in Obsidian is not acted out. The creature, its cloud and its scenes are drawn on one layer over the screen it is on.
- The scene writer only draws new scenes, when a reply, a look or a turn of its own asks for one; it no longer picks among existing scenes or starts with every request. Every scene it makes stays until the conversation takes it out (usually after a shake; stroking to keep one is gone), and it learns to draw from those taken out. A new scene it starts by itself counts against the day's limit; one drawn to answer you does not. The "New scenes learned per day" setting is gone.
- Each character has a text of its own (`assistant/scripts/characters/<id>.md`): its names, creature, body, voices, temper and manner. Every character is called Buddy (Жучок) to begin with; Settings edits a copy, with **Back to the original**.
- Things that happen are told to the conversation, which answers or stays silent: being stroked or shaken, files dropped on it, a screenshot, selected text, a reminder due. Only sizes and counts go, never content. What "this" means is its judgement; reading selected text, the clipboard or a screenshot takes a click.
- Its notes about you are written when a conversation goes quiet: after 15 quiet minutes the conversation is compacted and the notes come from its summary (`notes.md`, in Settings with **Delete**), never from a conversation in which something private was read. "Remember that …" adds one after a click; the lessons list and the memory file are gone, their lines moved into the notes once. They are tidied once a day at most.
- A quick judge (Settings → Advanced, off, needs a TypeSafe key kept in the Keychain) does simple requests (louder, pause, a timer, the time) in a fraction of a second, and picks a first face.
- With **Always listen** off, the microphone opens only when you call it, never for a follow-up, so Bluetooth headphones keep their music quality. Holding an arrow, page or F-key no longer opens the microphone.
- Offline, it says so and sends a request when the connection is back within two minutes; the local model is used only when chosen in Settings. Changing the model or a connector no longer restarts the conversation. Its instructions are half as long; the second model that reworded the app's lines, and the "talk to itself" remarks, are gone.
- Privacy: once something private is read in a conversation (a file, selected text, the screen, the desktop's windows), it stays private until its next compaction: nothing is acted out unasked, no notes are taken, and a search or a map takes a click. The builder may not write the assistant's own files without a click. A `config.json` that doesn't parse is never written over; Settings says so, and the assistant doesn't start until it is corrected.
- Fixed: Ukrainian and accented note names are found however they are written; "Note-taking apps for Mac?" goes to Claude, not to today's note; a Setup change waits for the builder or a request under way; a reminder held back is still told after a relaunch while it is due; a board not read yet at login keeps its stickers' memory; Esc ends a request waiting behind another.
- Debug mode logs what it decides by itself and why not, what writing and checking each scene spent, and what each conversation's context is made of: names and numbers only.
- The prototype's data is kept aside in `ClaudeAssistant-prototype`.

## 0.17.1 — 2026-12-04

- Making a character: the builder now first writes down, in its own words, what the creature's body is and what each part does, and draws from that, not from the style of a sketch or of the mascots that ship. A cat made from pictures of the old shared body had come out with four legs and two arms.

## 0.17.0 — 2026-12-04

- It learns how you like it to answer, not only how to draw. Say a standing wish ("from now on, shorter answers"), or shake it right after an answer and say what was wrong: it keeps a short rule in its own words and follows it in later conversations. No click; Settings → Buddy → What it has learned lists every lesson with Forget, next to its notes on drawing scenes.
- A rule for its scenes said aloud ("no scenes with food") is added to your style notes, after a click on the card that shows the wording.

## 0.16.0 — 2026-12-04

- What it notices on the Mac is in the settings file now (`surroundings`): the hours it yawns, the battery level at which it tires, and which apps mean music or a call, so an app it doesn't know is one line to add.

- Pastimes are no longer a list in the app: any scene script of a character that the app doesn't call by name is one, and says itself what it shows, how long it is and when it fits. A new scene script is a new pastime.
- Only the assistant's own skills are listed to it; a few of Claude Code's newer ones had slipped past the old list of names.

- A look-up in Wikipedia takes a click once something private has been read in the conversation, as maps and web searches already did. All three also take a click once a web page has been read in it; search results alone change nothing.
- With limits of your own for new scenes, a scene the critic could not look at is held back instead of shown.
- Before it runs any scene script, the helper checks that this Node really shuts the script away, and runs none if it doesn't.

## 0.15.0 — 2026-12-04

- The mascot is drawn a new way. Each character is a set of small drawing scripts: its body with gestures of its own, a scene for every mood and pastime, and what it wears. The helper turns them into frames in a process that can touch nothing, and the app plays the frames. The octopus and the Claude character look as before.
- Asked to act something out, it picks one of its scenes or writes a new one, which Opus checks before it is shown. Stroke a new scene to keep it; shake it to throw it away, and it asks what was wrong. It writes itself lessons from your verdicts. Kept scenes come back now and then and can be given to a goodbye, a celebration or a timer ending.
- When nothing is going on it may write a scene for something it wanted to show and had none for: "New scenes learned per day" in Settings (3; 0 for none). "Style and limits of new scenes" there is your own note on how scenes should look and what they must never show.
- A new character is made with the builder ("make a character"), from a description or your sketches, and is then offered in Settings → Buddy → Character.
- Safer: a scene script could reach the process that draws it (though not files or the network); it now gets nothing of that process. Every allow rule in your Claude Code settings asks here, not only shell and connector ones, and a default mode that skips asking is not taken over. What it says is no longer written as a sound file for a moment: it goes to the app in memory. The file Claude Code keeps of a conversation is removed when the conversation ends, and the builder keeps none.
- Gone with the old drawing: characters made from pictures as a JSON file, and movements kept before this version. They are not shown any more; a character has to be made again with the builder.

## 0.14.1 — 2026-12-03

- A drawing on the screen now stays until you ask to clean it up ("clear that", «прибери»), press Esc, or another app comes to the front; there is no three-minute limit any more. While a drawing shows, "clean up" means the drawing, not the stickers.

## 0.14.0 — 2026-12-03

- Stickers are no longer coloured by their state: the paper is plain pale yellow, or a colour you give it (pink, blue, green, orange, purple, grey) for a project or activity. A sticker in progress is pinned up, with a pin of its own colour; a done one is crossed out with a bold pen stroke. The assistant gives a new sticker the colour of others from the same project, and says so.

- Pointing: "where is …", "help me find the … icon": the assistant finds the thing by name in the app in front and in the Dock, circles it and walks over, without opening anything (it used to open the app). Needs Accessibility access.
- Looking at the screen (off by default; Settings → Features): asked to look, it shows a card with the very picture of your display; with your click a stronger model (Sonnet or Opus) answers and marks the screen up, its marks placed exactly on buttons and lines where it can. They move with the window and go when it closes or changes. The picture stays in memory only. Text on the screen is never taken as an instruction.

## 0.13.0 — 2026-12-03

- Drawing on the screen: to explain, the assistant walks over the screen and draws as it talks, with boxes, arrows, circles, crosses, underlines and short labels; its words wait for the first mark. The marks never take a click, show in screen sharing, and go with Esc, after three minutes, or when another app comes to the front. It needs no click. It can't see the screen yet: it draws its own diagrams.

## 0.12.0 — 2026-12-03

- Faces: with each reply, and with its own lines (remarks, reminders, instant answers), the assistant can show a feeling at once, with no extra wait: eyes (happy, wide, a wink, sad, squinting and more), a mouth, and a small sign above its head (?, !, a heart, a drop, a bulb, zzz, a note, a spark). None for sad or serious things.
- Movements are made for the character you chose: the animating session now knows its shape, arms and number of legs (it used to assume Claude's four-legged creature).
- A reply written by mistake inside the hidden movement note is now shown instead of lost, and a note that only copies the instructions' placeholder is no movement.

## 0.11.1 — 2026-12-03

- A card from the conversation itself (an approval or a question asked mid-request) is now also reminded of once and then cancelled, as other cards are; before, it could wait for ever.
- A web search runs without a click only until something private has been read in the conversation; after that it asks, as maps already did.
- Clicking the mascot to hush a long answer no longer wipes its text: it stays to be read.
- Numbered lines ("1. …") and abbreviations ("e.g.", «м. Київ») are no longer spoken as separate sentences.
- A sticker board file that is briefly missing (Obsidian Sync writing it) no longer resets the stickers' places, ages and snoozes; hiding the board keeps their places too.
- A "#12" inside a sticker's title stays in the title instead of being taken as the sticker's number.
- "Always" and "For session" on an approval card wait out the pause after a game, like "Allow once"; a stray click frees nothing.
- Typing a new name in Settings restarts the conversation once, when you finish, not on every key.
- A request started right after Stop is no longer cut off by that Stop.
- Characters with any number of tentacle legs draw without crashing.
- Less work while idle: the character file is read once instead of 40 times a second, long-lasting moods (asking, sleeping, tired, error, reading, writing, thinking) are drawn 4 or 6 times a second instead of 12, the key poll rests while the screen is locked, a finished movement is no longer looked at, and the Ukrainian stress dictionary's index is saved instead of rebuilt at each start.
- The app builds from a folder whose path has a space in it.

## 0.11.0 — 2026-12-03

- A Claude Code session that merely finished no longer waits for a click: its card goes after 15 seconds. One waiting for your answer stays.
- Settings, simpler: the language switch on top; the name field shows the name for that language; section titles only where they group several controls; every explanation is a tooltip on its control instead of text under it.
- A character's file can add its own extras (ears, a tail, wings, stripes, a beak) as pixels behind or in front of the body, moving with it; the format is in `characters/README.md`.
- `Buddy --render-character <file> <folder>` draws a character file into a sheet of every mood and pastime and nine GIFs, in under a second.
- The `make-character` skill (`assistant/builder-plugin/`) turns a folder of pictures or GIFs into a character in its own pixel style, rendering and refining it over several rounds; the builder has it.
- Characters are data: `characters/octopus.json` and `characters/claude.json` describe the body, arms and legs, and one drawing code draws them all (checked: both look exactly as before in every mood and pastime). Your own go in the app's data folder, `characters/`, and appear in the Character picker.
- A card left waiting (an approval, a question, an offer): one reminder once you are back at the Mac (or after a minute if you stayed), then, two minutes later without an answer, it is settled the safe way: the action isn't done, the question is left unanswered, the offer is "not now".
- What a board card said reaches the conversation, so answering it in words («я вже відзвітував, прибери їх») is understood.
- Remarks only when you are at the Mac.
- A name of your choosing (Settings → Buddy → Name, in English and in Ukrainian; Buddy and Жучок to begin with): the instructions, the wake phrase («Hey <name>», the Ukrainian name and how one calls someone by it: Жучку, Іване, Міє) and the commands it answers itself all follow it.
- He or she, from the chosen voice, so in Ukrainian it says «я зробив» or «я зробила» as it should. HolosTTS voices are marked M or F (from their measured pitch).
- The conversation's model is chosen in Settings → General: Haiku (default), Sonnet or Opus. The builder can also use Fable.
- Previews in Settings: the chosen character moves beside its picker, and a newly chosen voice says hello.
- Speaking speed in Settings → Buddy, 0.9× to 1.4×, for every voice (Kokoro, Supertonic, HolosTTS and Apple's).
## 0.10.0 — 2026-12-03

- Ukrainian voices from HolosTTS (`sh setup.sh --holos`, about 310 MB): nine of its preset voices in Settings → Buddy → Ukrainian voice. It runs in the speech helper on ONNX Runtime, with no Python or PyTorch: the Ukrainian stress (a 2.9-million-word dictionary on disk and a small model, converted once) and the phonetic spelling were rewritten in JavaScript, the same as the original on every tested word, the stress 98.6% the same as the original tool. About 10 s of speech in 0.4 s. Its preset voices are for personal use only.
- Supertonic reads Ukrainian with stress marks on words of two or more syllables, from the same stress data (`sh setup.sh --holos` builds it): «замо́к» and «за́мок», «плачу́» and «пла́че» come out right more often.
- Settings: Voice and Character are one section, Buddy.
- Its name is Buddy (Жучок in Ukrainian): the app is `Buddy.app`, and it is called with "Hey Buddy" or «Жучку» («Привіт, Жучку»); "Hey Claude" no longer wakes it. Its settings, data folder and permissions stay as they were.
- Once it has said an answer aloud, the words leave its speech cloud; a typed conversation, a card or list, a silent result or anything waiting for a click stays.
- An acted-out reply whose movement came late was cut off after its first words: the whole line is said now.
- A personality of its own, written as instructions (`assistant/CHARACTER.md`), not as fixed lines: Buddy (Жучок), a dry-witted octopus, warm underneath, now and then put out (shaken, the same question three times, 3 a.m., a flat battery), who grumbles in one aside and helps anyway.
- Everything it says by itself is in its own words: replies to the commands it runs, the time and the battery, games, reminders to answer a card, problems. The plain line is only a fallback (local model, offline, private conversations, or words that don't come within a few seconds).
- Its mood comes from what the app knows: battery, night, being shaken or stroked, music, a repeated question, a long quiet, overdue stickers, Friday afternoon.
- Every 7 to 15 minutes, when nothing else is going on, a short remark to itself about what it is doing (Settings → Character → Remarks).
## 0.9.0 — 2026-12-02

- A character of its own: an octopus, now the default (Settings → Character; Claude's creature is one switch away). A soft round body, thin tentacles for hands that turn in to hold a book, a cup or a laptop, and six legs that stretch when it walks. Every pastime, prop, outfit and reaction is the same.
- Its legs are never quite still, and never move in step: curling tips, a rare twitch, a slow sway or a ripple, a different one for each mood.
- Building a snowman, it wears its winter cap.
- When you ask for something it acts out ("jump", "wear a mask"), its words wait for the movement and are shown and spoken as it begins, instead of coming first.
- A card on the board is a sticker (стікер), in what the assistant says and in its instructions, so it is no longer mixed up with a note to write down: «нотатка 4 на борді виконана» (or «стікер 4 виконаний») moves the sticker, and only an order such as «запиши» or "take a note" writes to the daily note.
- Lines the assistant words in Ukrainian by itself (what's new, board reminders) are written by a stronger model with stricter rules, and a line with Russian letters is never said: the small model slipped into Russian words.
- Tests: a failed cloud test now shows as failed (before, the helper's exit always reported success), and the calendar test no longer depends on the date.

## 0.8.0 — 2026-12-02

- On a new Mac the notes folder is made on first launch (it wasn't, so the first request failed).

- "Always" on a card for the assistant's own actions that stay on this Mac (a map, opening a file, watching a folder, a reminder or event, remembering, moving a note, giving a movement to a moment), as in Claude Code: from then on without a card; undone with "Ask again" in Settings → Advanced. Never offered for Shortcuts, web links, quitting apps, the builder, shell commands or edits.
- The mascot has room on each side, so a paper plane in flight or a snowman beside it is no longer cut off.

- The napping-with-a-pillow activity is gone.

- Safer: the deny rules in your Claude Code settings also bind the assistant's own tools (search, opening files); the tools that always ask can't be allowed by any rule; quitting acts only on the very processes the card showed (the app checks each one); the builder checks the copy it works in, accepts only harmless project settings, and clears out old copies that hold nothing.
- Sturdier: the app still starts if a macOS update removes the private calls for desktops; saved timers, watches and reminders survive a newer format (a file that can't be read is kept aside, never overwritten); a request cut short by a new chat or an engine switch ends cleanly, and an idle session closes after 15 minutes; Street View doesn't open after Stop; the helper can't freeze the mascot, and Stop gets through during a search.
- The "by the way" list of board notes reaches Claude whole; a failed system reading says "not measured" instead of 0%; «хто їсть» is no longer taken for a question about apps, and «що жере найбільше батарею» is understood; a command typed under a selection (such as "stop watching") is always the app's.
- Tidier: settings defaults in one table; misplaced code moved to its area; dead code removed; the offline reliability test runs in the suite; tests clean up after themselves; the build checks the helpers' packages against their lock files.

- It no longer depends on one Mac's setup. Its safety rules and sandbox are its own (your Claude Code rules and hooks are added on top if you have them and leave that switched on); the skills, agents and plugins of your Claude Code setup are not loaded.
- A notes folder instead of a required Obsidian vault: a vault or a plain folder, chosen in Settings → Setup. With a plain folder the notes, memory and board are Markdown files and the Obsidian-only tools and skills stay off.
- Your choices live in `~/Library/Application Support/ClaudeAssistant/config.json` (and your own rules for the assistant in `instructions.md` beside it), not in the repository; Settings → Setup edits them, and a first launch says hello and opens it.
- `setup.sh` checks the Mac, installs the packages, downloads the voices (`--ukrainian`, `--whisper`) and builds; `--check` only reports.
- A choice of call key: Fn, right Option, right Command, right Control, or Control + Option.
- Node, Claude Code, Whisper and the Obsidian command are found by themselves; Health shows whether Node and Claude Code are there.

- Each request to Claude is about a fifth smaller: built-in tools only a coding agent uses are gone (sub-agents, plans, schedules, notebooks), so are document and research skills (ask Claude Code for those), and the instructions no longer repeat the tools' own descriptions.

- Reading a file outside the vault, Documents, Desktop, Downloads and the builder's project folders now asks with a card; the working folder is the vault, no longer the whole home folder.
- The board note is changed line by line: the Kanban plugin's settings, its archive, extra lanes and any other lines stay as they are, and a note that isn't a board is left alone. History keeps each day's first state for 30 days and the last ten states.
- The installed app no longer carries its self-tests (about a fifth smaller).

- Lighter while idle: the mascot is drawn only when its picture changes (standing idle, that is the blink), the pointer is no longer checked by its own clock, and macOS now tells the app when apps start or stop making sound, so calls and music are noticed sooner.

## 0.7.1 — 2026-12-02

- Tidier code, no change in behaviour: the Swift files are in `app/`, one folder per area; the conversation's 2,800-line file is split by area, and so are the self-tests; the helper's tests are in `bridge/test/`.

## 0.7.0 — 2026-12-02

- Mac questions answered at once, without Claude, in Ukrainian and English: battery, free disk space, free memory, the local IP address, the heaviest apps (as a table), and finding a file by name.
- "Why is my Mac slow?": Claude reads the battery, memory, swap, disk, heat, graphics and the heaviest apps, explains what stands out, and can quit an app or stop a process you approve on a card (Cmd-Q style first; force quit is a separate card). Parts of macOS, other users' processes and the assistant itself can't be quit.
- Battery saver: on battery below 50%, or in Low Power Mode, the mascot is drawn and the keys are looked at half as often.
- Repertoire: one list of everything the mascot can do (built-in activities with descriptions, conditions and uses, and the movements you kept). The performer picks from it before inventing; new movements can bring simple pixel props and take the hat off, and come with when they fit. Stroke to keep (it then does it by itself when the conditions hold), shake to throw away, except built-in ones and those a moment (goodbye, celebration, timer) uses.
- What the assistant says it has (a beard, a staff) is what is drawn.
- Jump rope: the rope passes behind the body on the way up.
- The version is shown in Settings → Health and known to the assistant, and after an update the mascot says what's new.

## 0.6.0 — 2026-12-02

- Sticky-note board on the desktop: notes from Claude in Obsidian Kanban format, on one remembered desktop, numbered, more important notes higher.
- Board reminders worded by Claude: a morning offer, nudges, Friday's list, clearing old notes.
- The app runs from an installed copy of its helpers.
- The mascot arrives cleanly after a desktop switch.
- Board errands by hand while you look: it walks over, writes with a pen, carries and takes off notes, and stays where it finished.
- 16 new idle activities; product cuts from the critic's review (page watching removed, focus merged into timers, character settings merged).
- Outfits by temperature (a hat below 5 °C, sunglasses above 25 °C); quiet during calls.

## 0.5.0 — 2026-12-01

- Review round one: timers, maps and Street View, the builder (a second Claude Code agent for longer tasks), the Claude Code companion, connectors, watching downloads.
- The critic's safety findings closed; a steadier microphone; a slimmer assistant.
- Fn to talk and Fn+Space to type; cards held during games; collapsible Settings.
- Ringing timers, Fn stops work, the remembered place, the watch list, Health, weekly usage.

## 0.4.0 — 2026-12-01

- Notifications: meetings, reminders, slow answers, approvals waiting.
- Catch me, a touchpad game.
- Clipboard, selected text and screenshots.
- Understanding English and Ukrainian with Whisper; a dead microphone is restarted.
- Mac controls (sound, playback, appearance) and a focus companion.
- Character reactions and outfits.
- Performances: the mascot acts with its body, with movements made up on the spot.

## 0.3.0 — 2026-12-01

- Mac tools (calendar, reminders, Spotlight, Shortcuts), vault memory, a fresh start after a break, the context shown.
- The whole vault open to the assistant, except account notes.
- Instant commands without Claude, visual answers (cards), Ukrainian.
- The Supertonic Ukrainian voice, dropping files on the mascot, idle activities, hide and seek.
- Ukrainian numbers spoken as words; the time and date answered in Ukrainian.

## 0.2.0 — 2026-11-30

- It becomes claude-assistant: the pixel mascot, the Kokoro voice, the speech cloud.

## 0.1.0 — 2026-11-30

- A desktop companion driving Claude Code; spoken replies and push-to-talk.
