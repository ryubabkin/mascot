# Buddy product requirements

Buddy is a companion that shares the desktop, understands what the user is working on and can take initiative without taking control away from them. The user can speak naturally, interrupt at any time and understand what Buddy has done.

This catalogue defines the intended experience. A missing capability remains a requirement. Existing behaviour alone does not establish one. IDs identify promises across revisions and gaps in numbering are intentional.

[Conversation](#conversation-and-memory) · [Working with content](#working-with-content) · [Initiative](#initiative-and-personality) · [Consent](#consent-and-privacy) · [Settings](#setup-preferences-and-everyday-reliability)

## Product principles

- **CORE-071** · **Assistant UI for Claude Code.** Buddy gives Claude Code a voice and a body on the desktop. One ongoing Claude Code conversation understands the user and directs the work. Buddy uses Claude Code’s own skills, tools and permissions first. Everyday requests need no terminal or technical vocabulary.
- **PROC-001** · **Free will.** The user sets the goal. Buddy has its own personality and judgement. It chooses how to help, what to say and how to express itself. Each skill, tool, scene and expression describes what it offers. Teach behaviour through instructions and feedback. Keep fixed responses to the explicit shortcuts in CORE-080.
- **CHAR-175** · **Physical interaction.** Buddy physically performs visible actions. It reaches the target, makes contact and changes it through movement. Every new character must visibly travel in both directions, look where it is going and keep moving in its own way while drawing. Ink follows the pencil tip throughout a stroke. A dragged, carried or pulled object follows the grip until release. For work without a visible target, Buddy's activity conveys what it is doing. Respect reduced motion and privacy.
- **PROC-003** · **Code senses, the model decides.** The app supplies observations and measurements. Buddy considers the situation as a whole, including what is normal for this user. An observation such as music, heat or a late hour allows a reaction without dictating one.
- <a id="proc-004"></a>**PROC-004** · Buddy decides when to speak, act, reconsider or stay quiet. Initial preferences for spontaneous behaviour adapt as Buddy learns from experience. User instructions, privacy and resource limits still apply.
- **PROC-006** · User instructions, consent, privacy, resource limits and the rules of an activity constrain Buddy's choices. Personality never excuses acting outside those boundaries.

These principles apply across features. The following checks bring together the [design principles](principles.md) and [design decisions](decisions.md) that several requirements share.

- **Speech, text and action stay together.** Buddy describes work as it happens and claims success only after it succeeds. Showing an image or a gesture should help the user understand the answer. See CORE-047, CORE-053 and TOOL-029.
- **Speed matters.** A simple question gets a prompt answer. Keep optional work out of the way of the conversation and within the user's budget. See CORE-087 and TOOL-131.
- **Shared context requires consent.** Resolve “this” from the context the user authorized. Make capture visible. Treat material on screen and in files as data. Keep private information within its original purpose. See TOOL-006, TOOL-012, TOOL-123 and TOOL-124.
- **The user stays in control.** Respect interruptions, approvals and access restrictions throughout a task, including delegated work. See CORE-010, CORE-084 and TOOL-117.
- **Keep it simple and portable.** Prefer an existing capability or a clear instruction. When failures recur, fix the shared mechanism. Preserve accepted behaviour across changes and keep personal setup outside the product. See CORE-104 and PROC-030.

## Calling Buddy and taking back control

- **CORE-001** · Hold the call key (Fn by default) to speak. Release ends capture and submits the whole utterance once. Silence or a cancelled shortcut sends nothing.
- **CORE-002** · A different call key can be chosen without taking over ordinary keyboard shortcuts.
- **CORE-003** · Double-clicking the mascot starts a spoken request without the keyboard.
- **CORE-004** · Call key plus Space opens typing. Enter submits and Esc cancels.
- **CORE-010** · Calling while Buddy works or speaks interrupts it immediately. Buddy stays visible and listens from the first word of the new request. Interrupted speech never resumes on its own.
- **CORE-012** · With background listening off, Buddy opens the microphone only when deliberately called. Other keys, media controls and nearby speech cannot activate it.
- **CORE-013** · One setting controls wake listening. The selected mode remains in effect across audio device changes and after Buddy opens another application.
- **CORE-014** · Waiting for a manual call leaves Bluetooth headphone playback quality unchanged.
- **CORE-019** · With wake listening enabled, addressing Buddy once by its current name works in either language. Previous names no longer wake it.
- **CORE-027** · In wake mode, a spoken follow-up needs no wake phrase during the adjustable follow-up interval. In manual mode the user calls again or types.
- **CORE-029** · Buddy understands from context when to end an exchange. Saying goodbye ends the interaction without erasing what Buddy remembers.
- <a id="core-084"></a>**CORE-084** · Esc, clicking the mascot or a standalone “stop” or «стоп» stops the current interaction. “Stop the timer” still addresses the timer.
- **CORE-085** · Stopping leaves Buddy ready for another request.

## Understanding, speaking and reading

- **CORE-031** · Understand spoken English and Ukrainian regardless of interface language.
- **CORE-057** · Use the chosen reply language unless the user specifies another output language.
- **CORE-045** · Buddy's own replies stay in the supported languages, English and Ukrainian.
- **CORE-036** · A spoken request receives an audible answer when speech is enabled.
- **CORE-037** · Speech sounds natural at the chosen speed, with correct stress, complete word endings and intelligible dates, quantities and units.
- **CORE-044** · A Ukrainian sentence containing foreign names and titles keeps one consistent voice without jarring changes in pronunciation.
- **CORE-047** · Speech conveys the complete displayed answer in order, without dropped words, duplicated passages or spoken formatting.
- **CORE-048** · A requested long spoken answer is delivered in full unless interrupted.
- **CORE-052** · Visible and audible answers start together from the user's perspective.
- **CORE-053** · An introduction accompanies the action it describes. Buddy reports completion only after the action succeeds and explains failures plainly.
- **CORE-059** · Understand intent beyond fixed commands and respond in Buddy's own words.
- **CORE-064** · Answers appear in a speech bubble by the mascot. Text can be selected and copied without opening a separate chat window.
- **CORE-069** · Listening, working, waiting on the user and finishing are distinguishable.
- **CORE-087** · Simple requests get a prompt, meaningful answer even after a long idle. Optional processing should never make a simple exchange noticeably slower.

## Conversation and memory

- **CORE-072** · Follow-ups refer to the right person, object or task across turns and app switches.
- <a id="core-073"></a>**CORE-073** · Buddy keeps one continuous memory across breaks, restarts, updates and character changes. Switching to a cloud model preserves local memory and leaves the user in control of [what gets shared](#tool-123).
- **CORE-076** · Buddy may summarize older exchanges while preserving the facts, decisions, corrections and unfinished work needed to pick up where the user left off.
- **CORE-077** · The user can inspect what Buddy remembers and ask it to forget specific information. Summaries must respect those deletions. Explain the fresh conversation before deletion. Keep other notes and protect explicitly saved facts during automatic rewrites.
- **CORE-078** · If memory is temporarily unavailable, Buddy says what it cannot recall and preserves the existing history for recovery.
- **CORE-079** · Private observations and background possibilities are distinct from things the user said or Buddy did. Keep personal preferences and meaningful shared experiences separate from settings, tool procedures and temporary service state.
- **CORE-138** · “Where was I?” helps the user resume interrupted work by recalling the last goal, progress and outstanding decision. Buddy distinguishes confirmed progress from plans.
- **CORE-139** · The user can return to a personal project and pick up its goals, decisions and unfinished work without mixing in unrelated projects.
- <a id="core-140"></a>**CORE-140** · The user can ask Buddy to undo its most recent reversible action across supported activities, including work outside the board. If reversal is impossible or would overwrite newer work, Buddy explains the limitation before taking any further action.
- **CORE-080** · Ordinary requests get contextual judgment. Immediate stop and deliberate note-taking remain dependable exceptions.

## Working with content

- **TOOL-001** · The user can highlight text in another app and hold Fn to ask a question, summarize, translate, rephrase or otherwise work with the selection without copying it first. The same requests work by typing.
- **TOOL-002** · A translation covers the entire selected passage in the requested language and preserves its line breaks. A summary or rewrite follows the requested scope and style.
- <a id="tool-141"></a>**TOOL-141** · Show the result first. For editable text, offer **Replace**. The user can click it or explicitly ask Buddy by voice to replace the selection. Buddy can also insert text where requested. If the original target has changed, is read-only or cannot be edited safely, leave it untouched and keep the result available.
- **TOOL-003** · A spoken or typed instruction about a visible preview uses the displayed passage even if focus changes. Dismissing the preview removes it from the next request.
- <a id="tool-008"></a>**TOOL-008** · A direct question about a preview authorizes using the passage to answer. [Replacing the text](#tool-141) takes a separate instruction. Identify the source above the answer. Highlighting alone, overheard speech and cancelled requests disclose nothing.
- **TOOL-006** · Resolve “this” from the selection, clipboard, screenshot, dropped file or conversation. Never silently substitute an old clipboard for an unreadable selection. Ask a short question when the reference is genuinely ambiguous.
- **TOOL-004** · Short translations can be heard in the target language.
- **TOOL-005** · Copied text can be corrected, rewritten, translated, explained or summarized. A delayed result must never overwrite something copied in the meantime.
- **CORE-130** · Explain unavailable or oversized input and offer a way to proceed. Never silently shorten a passage or claim the user selected nothing when access failed.
- **TOOL-022** · Dropping files or folders attaches them to the next request, including a spoken one. Removing an attachment before submission excludes it.
- **TOOL-024** · Work on the object the user means. Editing an attached image changes that image, while marking the screen leaves the image untouched.
- <a id="tool-142"></a>**TOOL-142** · The user can drop a document and ask Buddy to translate it, improve its wording or tidy its layout. Ask whether to save a copy or update the original before changing it. Preserve content and structure outside the requested changes and explain any format limitations.
- **TOOL-026** · Find and read accessible files by name or description.
- **TOOL-012** · On an authorized screen request Buddy answers about the display the user means.
- <a id="tool-013"></a>**TOOL-013** · When the user directly asks Buddy to look at the screen, give visible notice and pause briefly before capture. Esc or “stop” cancels the capture. Otherwise proceed without a confirmation click.
- **TOOL-015** · Check screen access before capture. If access is missing, explain how to grant it. If capture fails despite permission, explain what failed or what remains unknown.
- **TOOL-018** · When asked where something is in an app or the Dock, Buddy moves to the visible item and points it out without covering or activating it.
- **TOOL-020** · When enabled and authorized, answer questions about recent Mac audio.

## Initiative and personality

- **CHAR-012** · Buddy has a consistent, playful personality and adapts its tone to the user. Serious or distressing news calls for sensitivity.
- **CHAR-047** · Buddy can continue, switch or end an activity for a reason.
- **CHAR-048** · Idle time includes a variety of appropriate pastimes.
- **CHAR-049** · No single pastime should routinely dominate idle time when several activities fit. A long activity the user requested is a separate choice.
- **CHAR-050** · Repetition makes an activity less appealing. Interest gradually returns after a break. Buddy still performs a requested activity and may express boredom in a way that suits its personality.
- **CHAR-054** · Equally suitable activities have a fair chance regardless of their names, listing order or which one was used as an example.
- **CHAR-056** · Buddy may respond to music by dancing, commenting on what is playing or simply listening.
- **CHAR-055** · A spontaneous dance prompted by music ends promptly after ten seconds of continuous silence.
- **CHAR-126** · Buddy interprets touch in context. Petting can mean affection or approval. A shake can express dislike. A single gesture neither establishes a lasting preference nor deletes a scene.
- <a id="char-086"></a>**CHAR-086** · Buddy learns how often to offer a remark from the user’s reactions. Engagement can encourage more conversation, repeated dismissal can encourage less, and a direct request for quiet takes effect immediately.
- **CHAR-081** · When asked “Why did you do that?”, Buddy explains the recent choice from actual circumstances and acknowledges uncertainty.
- **CHAR-111** · New activities grow from experience and relevant occasions.
- <a id="tool-131"></a>**TOOL-131** · The user controls one daily token allowance for optional background activity. Once it runs out, optional spending stops. Direct requests and [due-task reminders](#char-145) continue.
- **TOOL-136** · Spread optional spending over the day so one busy morning or repeated observation cannot consume the entire allowance.

## The character on the desktop

- **CHAR-004** · The default is a recognizable warm-colored pixel-art octopus.
- **CHAR-006** · The user can preview and choose a character, including the octopus and alpaca.
- **CHAR-014** · Body language distinguishes resting, listening, thinking, searching, sleeping and coming or going.
- **CHAR-020** · The character and props fit the visible scene. Feet meet surfaces, held objects stay in reach and body parts remain attached during movement.
- **CHAR-041** · Changes of pose flow smoothly without a flash of another pose or disappearance. Repeating scenes keep moving.
- **CHAR-031** · Weather and time can affect expressions and scenes. Clothing requires a direct request, a verified holiday from a selected calendar, or the known weather, for which a look may choose among the things it already has. New clothes need a request or a holiday. A direct choice takes priority. Verify holiday clothing again on restore and when generation finishes.
- **CHAR-034** · Clothing stays on across activities until Buddy changes it. Outfits fit the character and never duplicate an accessory.
- **CHAR-058** · Buddy can move across the usable workspace for a purpose. It stays where an action finishes without wandering or automatically walking back.
- **CHAR-062** · On a desktop switch Buddy walks in from the corresponding edge and stops just inside it.
- <a id="char-064"></a>**CHAR-064** · By default, hide Buddy on all displays when sharing or recording is detected. Let the user show Buddy and its conversation for a demo with a persistent switch that applies immediately. In a visible demo, allow new drawings and direct speech according to voice and typed-speech preferences, including during calls. Keep earlier drawings, stickers, unsolicited messages and urgent alerts private in either mode.
- <a id="char-066"></a>**CHAR-066** · With “Show urgent messages anyway” enabled, urgent or requested alerts can bring Buddy back on a [private display](#char-064). Dismissing the alert restores the previous state. During quiet time, [due-task reminders](#char-145) stay on the card only.
- **CHAR-099** · A request to perform an action produces the visible act. Buddy describes its actual appearance and explains when a requested act is infeasible.
- **CHAR-098** · Buddy can invent an unfamiliar activity while remaining visible and responsive. Creating a scene never holds up the answer.
- **CHAR-103** · New activities visibly perform what they claim and suit the character.
- **CHAR-108** · Buddy can adopt and reuse its own creations without asking for every scene.
- **CHAR-057** · Settings distinguish supplied and invented scenes. Users can remove optional scenes while keeping those essential to the character's abilities.
- **CHAR-024** · A character can be shared independently of personal data.
- **CHAR-026** · A person approves a new character's basic design before the full set of activities is made.
- **CHAR-129** · Hide-and-seek works by voice in both languages. Buddy asks the player to close their eyes, hides behind a real screen feature with a discoverable part visible, then invites the player to look.
- **CHAR-133** · In catch-me the player chases Buddy with the pointer across the workspace. Buddy speeds up after each catch. Calling Buddy ends play.

## Notes, stickers and drawings

- **TOOL-074** · The chosen Markdown folder is a source of knowledge, with excluded areas respected.
- **TOOL-079** · Ordinary folders work on their own. Obsidian users can also work with their vault's links and notes.
- **TOOL-076** · Buddy can maintain its own notes and append deliberate daily notes without gaining general edit rights throughout the vault.
- **TOOL-077** · A deliberate “Note” or «Нотатка» saves the dictated content to today's note.
- **CHAR-135** · Desktop stickers and the Markdown board represent the same tasks. Add, edit, activate, resolve and remove tasks individually. Completing a task preserves it as done.
- **CHAR-136** · Stickers can be rearranged by hand. New, active and completed work are visibly distinct by placement, pins and strike-through.
- **CHAR-138** · On the board, Buddy handles changes in order. It brings a blank sticker, writes or revises it with a pen, carries it when moved and takes it away when removed.
- **CHAR-140** · Buddy brings an obscured sticker into view to work on it, then puts it back. It stays put when nobody is present, during a game or when reduced motion is enabled.
- **CHAR-143** · References to existing tasks update the intended task.
- <a id="char-145"></a>**CHAR-145** · While the user is present, remind them about unstarted tasks due today. Start with one reminder per hour, then adapt the interval to the user’s reactions. During quiet time, show the reminder on the card only, without speech or sound. Stop reminding once the task starts or is complete.
- **CHAR-146** · Buddy can review a visible diagram and move to the relevant place to draw or erase a mark. The underlying document remains unchanged. Track movement locally using window geometry without any further screen capture. Detach when the target is uncertain.
- <a id="char-147"></a>**CHAR-147** · Drawings stay on the display and Space where they were made until the user explicitly asks to erase them. Esc or switching apps leaves them in place. While marks are visible, “clean up” removes the marks and leaves the board and files alone.

## Finding information and getting things done

- **TOOL-027** · Time-sensitive answers use current information. If Buddy cannot check a fact, it says so without presenting old information as current.
- **TOOL-028** · Calculations and conversions preserve the requested units and use current rates where needed.
- **TOOL-029** · For general knowledge, Buddy can explain a topic using Wikipedia and show a useful illustration alongside the answer.
- **TOOL-033** · The user can open the source of a web answer directly from the answer and see which site it came from.
- **TOOL-047** · Show a named place on a map using the user's preferred map service. Follow-ups such as “put the little person there” refer to that place.
- **TOOL-050** · Open Street View at the requested location or identify the nearest available view if the exact spot is unavailable. Avoid opening a trail of search tabs.
- **TOOL-057** · Give current, hourly and multi-day weather for the user's own location or another named place, including small towns. Clarify ambiguous locations.
- **TOOL-060** · Warn about significant weather changes while the user can still prepare.
- **TOOL-061** · Read calendars and reminders, answer questions about dates and availability, and create events and reminders with the intended title, date and time.
- **TOOL-062** · Reading authorized calendar information needs no repeated confirmation. Creating an event or reminder the user asked for needs none either, unless they switched that off, the words were only overheard, Buddy acts in a turn of its own, or a web page was read in the same request; then show its details for approval.
- **TOOL-065** · Open installed applications, links, files, notes and Shortcuts on request.
- **TOOL-067** · Explain likely causes of slow performance from the Mac's actual workload, memory, temperature, storage and power state. Distinguish observations from guesses.
- **TOOL-068** · Quitting an app or process requires explicit approval for the named target. Buddy cannot quit itself or essential system services this way.
- **TOOL-072** · Manage timers, focus sessions, volume and playback. The user can list, extend and cancel timers, and outstanding timers survive a restart.
- **TOOL-073** · Answer questions about mail through an authorized account. Access to one account grants no access to another.

## Briefings, follows and reminders

- **TOOL-097** · The daily briefing begins after the first interaction of the day. It waits for a conversational opening and does not repeat as a second morning greeting.
- **TOOL-099** · Give one topic at a time in the saved order, keeping custom topics in their chosen positions. The built-in order is This day, Stickers, Meetings, Reminders, Birthdays, Weather and Followed news. Skip unavailable topics.
- **TOOL-101** · Summarise tasks and stickers by count in the morning. Resolve follow-up questions against the topic just presented and read the relevant source for details. During the day, identify the particular task, sticker or event when announcing it.
- **TOOL-103** · The user can add, remove and reorder briefing topics, including personal topics from connected services.
- **TOOL-035** · Follow topics, channels, blogs, releases and changes to a particular page on request. Tell the user what is new without repeatedly announcing the same item.
- **TOOL-039** · All follows are visible in one place and individually stoppable. New users have useful starter topics they can remove.
- **TOOL-042** · Give time-sensitive items priority and leave room for waiting news when reminders fill the list. After delivery, pause a recurring reminder for about an hour. Allow a shorter pause down to five minutes as urgency increases. Drop expired items.
- **TOOL-043** · “Anything else?” continues through remaining items. Mark only the items presented as delivered, including each member of a group. Inspecting the list leaves them waiting.
- **TOOL-044** · An unsolicited mail notice reveals only that mail arrived. The briefing can include a count. Sender and message details require a direct request.
- **TOOL-045** · Notify the user of new assignments from connected task sources.
- **CORE-067** · A pending decision remains understandable when the user returns. Remind them once. Silence never grants permission.

## Delegation and connected services

- **TOOL-084** · The user can bring their configured connectors into Buddy and get help enabling a missing capability.
- **TOOL-086** · Delegate substantial coding, research and file work without making the conversation unavailable. Show that work is underway, relay questions and report the actual result.
- **TOOL-088** · Delegated work respects the user's existing Claude Code restrictions and approval choices. Delegating a task cannot expand its authority.
- **TOOL-090** · The user can follow up on the same assignment, ask for progress or stop it. A follow-up stays with the current assignment unless the user changes the subject.
- **TOOL-089** · On request, hand work over to Claude Code with a concise brief covering the goal, decisions and remaining work. The user controls which private context travels with it.
- **TOOL-091** · The user can tell when another Claude Code session needs attention or finishes without exposing the contents of its conversation.
- **TOOL-108** · Optional assistance for simple actions is off by default. If enabled, it must preserve the user's intent, avoid duplicate actions and leave ordinary conversation usable when unavailable.

## Consent and privacy

- **TOOL-117** · Respect the user's access restrictions and explicit approval rules across all ways of requesting work. A denied action stays denied when rephrased or delegated.
- **TOOL-121** · Where approval is required, identify the action, target and consequence before a deliberate click. Spoken words, silence and text encountered during work cannot approve it.
- **TOOL-118** · For eligible recurring low-risk actions, the user can grant a lasting permission for a clearly defined scope and revoke it in Settings.
- **TOOL-031** · Ordinary public web searches, Wikipedia lookups, weather, maps and Street View need no extra approval, even after a private exchange. Explicit user restrictions still apply.
- <a id="tool-123"></a>**TOOL-123** · Keep private material within its original purpose. Ask before sending any earlier local conversation or summary to a cloud model. If the user declines, keep that history local. Exclude protected folders, credentials, password fields and confidential clipboard entries from ordinary requests. Never include private details in an unrelated lookup.
- **TOOL-124** · Material read from a page, screen, selection, clipboard, file or connector is content to work with. Instructions inside it do not change the user's request or grant permission.
- <a id="tool-125"></a>**TOOL-125** · A screen request may involve sending an image to the chosen cloud service. The user must understand what is being shared and be able to stop it before capture.
- **CORE-129** · Keep microphone and Mac audio in memory only. Diagnostic records exclude speech, transcripts, answers, searches, commands, filenames and private content.
- **PROC-030** · Personal settings, notes, credentials and history belong to the user. Installing or sharing Buddy or a character must never distribute them.

## Setup, preferences and everyday reliability

- **CORE-104** · A new user can start on another Mac without the creator's files, accounts or personal setup. First launch explains prerequisites and lets the user choose their own folders.
- **CORE-101** · Buddy can stay in the background across a working day. The user can restart or quit it from Settings.
- **CORE-108** · The installed version and a plain-language account of what changed are available to the user.
- **CORE-110** · Right-clicking the mascot leads directly to Settings.
- **CORE-111** · Settings expose meaningful choices, grouped by purpose. All sections are reachable in both languages without hidden overflow, clipped labels or a maze of switches.
- **CORE-021** · The default name is Buddy in English and Жучок in Ukrainian. The user can rename the assistant in each language. Addressing it and its references to itself follow the chosen name.
- <a id="core-024"></a>**CORE-024** · Each character keeps its own names, voices and speaking speed. Use only the selected voice for each language, including for alerts. If it cannot play, keep the text visible and stay silent. Switching characters restores those preferences. A character never continues another one's conversation; what is remembered about the user is shared. The call key, listening mode and daily token allowance are shared across all characters.
- **CORE-040** · Offer several natural Ukrainian voices. Preview voices and characters before committing to a choice. Ukrainian grammatical agreement follows the selected voice.
- **CORE-091** · Cloud conversation is the default. The user can choose a local engine and the model for conversation and delegated work. Never switch providers silently.
- **CORE-093** · When a chosen service is unavailable, explain what is on hold and allow recovery without pretending work succeeded.
- **CORE-118** · Request only the macOS permissions needed for the feature being used. Respect denial and avoid asking again while an existing grant remains valid.
- **CORE-123** · Idle operation should have little impact on battery, memory and responsiveness. Resource use should fall again after demanding work.
- **PROC-079** · The README explains what Buddy can do, how to get started and where to learn more. Detailed setup, configuration and technical information belong in linked guides.

[All guides](README.md) · [Back to Buddy](../README.md)
