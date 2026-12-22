# Buddy

**Claude Code with a voice and a pixel body on your Mac.** Ask a question while you work, hand off a coding task, or ask Buddy to walk over and show you something. Speak or type in English or Ukrainian.

[Install](docs/install.md) · [Build your own](#build-your-own) · [Feature tour](#feature-tour) · [Models and voices](#models-and-voices) · [Principles](#principles) · [All guides](docs/README.md)

| “Draw an XOR gate.” | “Run the tests in Atlas.” |
|---|---|
| ![The octopus walks to the starting point and draws a logic gate with its pencil.](docs/demo-draw.gif) | ![After a click, Buddy runs a project's tests and reports a failing date test.](docs/demo-builder.gif) |

**This tour covers only some of what Buddy can do.** The built-in **Builder** can add features to your projects. The **character creator** lets you design a companion with its own appearance, personality and movements. You can also connect your services, add briefing topics and ask Buddy to invent new scenes.

*The silent GIFs use Buddy’s character renderer with sample requests, simulated cards and shortened timing. They illustrate interactions, including steps that need your approval.*

## Get started

You’ll need **macOS 26**, Apple’s Command Line Tools, Node.js 20 or newer and Claude Code signed in with your Claude subscription. Cloud conversations and background work use your plan.

1. Follow the [installation guide](docs/install.md), including the one-time signing step if you plan to rebuild. Open **Settings → General** and enable the permissions you want.
2. Hold **Fn** (Globe), speak and release. Or double-click Buddy to talk. Press **Fn + Space** to type.
3. Try “What’s on my calendar today?” Then ask “How long do I have before the first meeting?” Or try «Які завдання на сьогодні?» followed by «А які з них прострочені?»

Click Buddy to silence a reply and keep the text. **Esc** stops the current interaction. Drag Buddy to move it, or ask it to go to another display. Right-click for Settings. Calling it by name is optional and **Always listen** starts off.

**Settings → Advanced → Personal folder → Show** opens your local characters, customizations and memory. They stay outside the Git checkout when you update Buddy. Your chosen notes folder or Obsidian vault stays where you put it. Use [Storage and recovery](docs/configuration.md#back-up-or-move-to-another-mac) to back up your profile, move it to a new Mac or restore just one character.

## Build your own

| Add a feature with the Builder | Make a character with the character creator |
|---|---|
| ![The Builder adds weekly Markdown exports to a sample journal project and reports the tests.](docs/demo-feature.gif) | ![Sprig, the example snake, notices you, rises and waves with its tail.](docs/demo-creator.gif) |
| “Add a weekly Markdown export to my journal app. Include tests.” | “Make a little green snake that waves with its tail and gets excited about tea.” |

**Add a feature.** Add a trusted project folder in **Settings → Claude → Builder**. Describe what you want and click to start. In a Git project, Buddy works in a separate copy on a branch. Ask for changes, inspect the report and decide what to merge. To give Buddy a new capability, try “Build a read-only tool that counts open issues in my tracker.” Ask for an MCP server in your project, review it, then [connect it through Claude Code](docs/claude-code.md#connectors). You can now ask Buddy for that count or include it in your briefing. Changing the installed Buddy app itself requires a separate rebuild. [Builder guide](docs/claude-code.md#the-builder)

**Create a companion.** Bring a design or choose from 20 proposals. Refine the look, review the animations as GIFs and choose names, temperament and voices. Every character needs its own way to travel, look where it’s going and move while drawing. A snake can slither. You approve the result and choose it in **Settings → Character**. Use [Share character…](docs/characters.md#sharing-and-adding-a-character) to save a ZIP that leaves your memories, settings and personal scene library behind. Your friend can unzip it and drag the folder onto Buddy. [Creation walkthrough](docs/characters.md#making-a-character)

**Extend Buddy without coding.** Try “Add my unread email count to my morning briefing” with a connected mailbox, “Follow this channel,” or “Make a scene where you skate across a frozen lake.” Review your choices under **Briefing**, **Follows** and **Scenes**.

## Feature tour

### Work with Claude Code

| Follow an existing session | Run two projects in parallel |
|---|---|
| ![The companion alerts you when another Claude Code session needs input.](docs/demo-companion.gif) | ![Buddy reports the Atlas tests while Garden continues checking links.](docs/demo-parallel.gif) |

- **Companion.** Turn it on in **Settings → Connections**. Buddy tells you when another Claude Code session needs input. Click the card to return to the app hosting it.
- **Parallel tasks.** Start up to two Builder tasks in separate Git repositories, each with your approval. Keep talking, check progress, stop one by name or open its report. Each task uses its own budget.
- **Handoff.** Say “Continue this in Claude Code.” Review the brief and open it in Terminal or the Claude app. Only the brief goes with you.
- **Connectors.** Use your Claude Code MCP servers and connected Claude services. Try “What changed in the project since yesterday?” Review the connector and action on the permission card.

[Companion, Builder, connectors and handoff](docs/claude-code.md)

### Plan the day and catch up

| Morning briefing | Daytime updates |
|---|---|
| ![Buddy counts stickers, then names the one due when asked.](docs/demo-briefing.gif) | ![Buddy finds a new astronomy video in followed channels.](docs/demo-follows.gif) |

Choose the topics and order in **Settings → Notifications**. Buddy answers your first request, then takes one topic at a time. Include meetings, reminders, birthdays, weather, stickers, followed news, a bit of history or up to eight topics of your own. Tasks and stickers start with counts. Ask “Which ones?” for names.

During the day, Buddy can name a specific event, task or sticker, group related news and wait for a better moment. Say “Remind me less” or snooze one item. Open **Settings → Notifications** to see what’s waiting without clearing it, or to add something to follow.

| Find a gap between meetings | Check the weather before leaving |
|---|---|
| ![Buddy finds a free half hour between two meetings.](docs/demo-calendar.gif) | ![An hourly forecast suggests when to take a walk.](docs/demo-weather.gif) |

- Create a calendar event or reminder after checking the date and time on its card. Ask about a changed meeting or what’s overdue.
- Follow channels, feeds, release pages, topics and connected services. Ask “Any new videos?” then “Open the second one.”
- For a one-time event, try “Tell me when the download finishes.” Ask “What are you watching?” to review active watches.

[Briefings, alerts, watches and follows](docs/on-its-own.md)

### Organize work and remember decisions

| Move a real desktop sticker | Find a decision in your notes |
|---|---|
| ![Buddy carries a train ticket sticker to the resolved column and lets go.](docs/demo-sticker.gif) | ![Buddy finds the launch decision in a meeting note.](docs/demo-notes.gif) |

Use a plain Markdown folder or an Obsidian vault. Add stickers, set importance and due dates, move work between columns or snooze a reminder. The board stays on one desktop and is saved as a Kanban note. Search your notes, save a summary or say “Note: call the plumber” for a daily note. With Obsidian running, explore links and backlinks too.

| Remember a preference | Protect time to focus |
|---|---|
| ![Buddy recalls a preference for short hikes.](docs/demo-memory.gif) | ![Buddy starts a focus session and suggests a break when it ends.](docs/demo-focus.gif) |

Ask Buddy to remember a preference or shared joke. Review personal notes or set [general response preferences](docs/features.md#response-preferences) in **Settings → Memory**. Deleting one starts a fresh chat. For quiet time, set a timer, start a focus session with a break or choose quiet hours.

[Sticker board and notes](docs/board-and-notes.md) · [Personal memory](docs/privacy.md#notes-about-you) · [Timers and focus](docs/features.md#requests-and-tools)

### Work with what’s in front of you

| Select text and translate | Drop a file on Buddy |
|---|---|
| ![An English sentence translated into Ukrainian.](docs/demo-translate.gif) | ![Buddy extracts two decisions from a sample proposal.](docs/demo-file.gif) |

- **Text and files.** Explain, translate, rewrite, correct grammar or summarize a selection, clipboard preview or attached document. Find a proposal in [approved folders](docs/features.md#search-and-organise-documents), cite a page, compare copies or preview and undo a batch of file moves.
- **Screen and sound.** Ask about a diagram or screenshot. With optional Mac audio enabled, ask “What did they just say?” Buddy can transcribe the last 30 seconds of Mac sound locally.
- **Point and draw.** Ask “Where’s Export?” Buddy can find a named control, walk to it and point by hand. Ask for a circle, arrow, label or sketch. Say “Wipe that” to clear it.
- **Presentations.** Buddy hides during detected screen sharing by default. Turn off **Hide while sharing the screen** in **Settings → Privacy** to demonstrate it. People watching may see your conversation.

[Text, screenshots and sound](docs/features.md#text-files-and-pictures) · [Drawing](docs/features.md#see-buddy-draw) · [Calls and sharing](docs/features.md#during-calls-and-screen-sharing)

### Review, research and present

- **Check a draft locally.** Choose **Fix grammar** on a text preview, review macOS suggestions and select the changes to apply.
- **Follow a clip.** Drop an audio or video file on Buddy and choose **Play with captions**, or ask for captions. Installed Apple translation pairs can translate them.
- **Compare sources.** Ask “Compare these reports for licensing and performance.” Review both questions, source extracts and the cost warning before allowing two Claude workers.
- **Rehearse a talk.** Drop a PDF on Buddy and choose **Show as slides**, or ask to present one. Track time, revisit pages and choose when Buddy speaks a public cue.
- **Review your time.** Ask Buddy to show your time in apps and turn on **Count time in apps** to keep local totals per non-private app. Switch workspaces, pause or delete the history whenever you want.

[Examples, limits and privacy controls](docs/features.md#mac-care-and-personal-time)

### Explore, explain and control your Mac

| Look up a subject | Turn a file into a chart |
|---|---|
| ![Buddy shows Saturn with a photo and a short explanation.](docs/demo-lookup.gif) | ![A sample travel log becomes a bar chart.](docs/demo-chart.gif) |

Ask for a Wikipedia picture, current web results, a page summary, a table or a chart. Open a place in Apple Maps or Google Maps and explore Street View. Run a Shortcut, change the volume, pause music or switch to dark mode.

<details>
<summary>See Buddy investigate a slow Mac</summary>

![Buddy compares memory use and asks about a video export.](docs/demo-health.gif)

Ask “Why is my Mac slow?” Buddy can check memory, swap, CPU load, disk space, temperature and busy apps. Review the card before letting it quit an app. With the debug log enabled, **Settings → Advanced → View usage** shows Buddy’s own usage. Try “What did you use this week?” or “What changed in this version?”

</details>

[Mac health](docs/features.md#why-is-my-mac-slow) · [Maps](docs/features.md#maps-and-street-view) · [Usage and debug logging](docs/privacy.md#debug-mode)

### Give Buddy a personality

| A reply without words | A scene from the octopus’s collection |
|---|---|
| ![The alpaca answers with a nod.](docs/demo-nod.gif) | ![The octopus juggles three colored balls.](docs/demo-scene.gif) |

Start with the **octopus** or **alpaca**. Give each a name in both languages, a temperament, a speaking speed and voices. Buddy can nod, shake its head, wink or answer aloud. Stroke it with the pointer or shake it while dragging.

Ask for a new scene. A writer creates it and a critic reviews rendered frames before it plays. Buddy can repair a rejected scene, learn from feedback and quietly make a scene for a gesture it keeps missing. Browse, replay or remove scenes and assign favorites to moments like a timer ending. Costumes are for your requests or holidays on calendars you choose.

<details>
<summary>Play hide-and-seek or catch me</summary>

![The alpaca hides behind a window until the pointer finds it.](docs/demo-hide.gif)

Find the bit of Buddy peeking out. In catch me, Buddy runs faster after every catch. Press Esc to finish.

</details>

[Characters and scenes](docs/characters.md) · [Games](docs/features.md#games) · [Longer character demos](docs/characters.md#try-a-character)

## Models and voices

| What you’re choosing | Options |
|---|---|
| Conversation | Claude **Haiku**, **Sonnet** (default) or **Opus** through Claude Code. An optional **Opus** or **Fable** advisor can help with a hard question and uses extra tokens. |
| Builder and scene writing | **Sonnet**, **Opus** or **Fable**. Choose separately from the conversation model. |
| Local conversation | An optional model served by **Ollama**. Some features, including cloud scene creation and background decisions, need the cloud. |
| Quick decisions | **TypeSafe Jev** (`jev-latest`), optional and off by default. |
| Hearing you | Apple speech recognition for the chosen language or local **Whisper large-v3-turbo** for both English and Ukrainian. |
| English speech | **Kokoro 82M** (default `af_heart`) or an Apple voice you choose. |
| Ukrainian speech | **Supertonic 3** (default F2), **HolosTTS** (nine optional presets, personal use only) or Apple Lesya. |

Choose voices separately for each character and language. When the chosen voice is unavailable, the answer stays on screen and Buddy stays silent. You can also enable speech for typed requests.

**What does Jev do?** It can recognize a simple request, help choose tools, suggest a first expression or prioritize waiting news. Claude decides whether to speak up. Buddy still works with Jev off or unreachable. Enabling it with a TypeSafe key can send eligible short requests, selection context or limited queue metadata to TypeSafe. [See exactly what goes](docs/privacy.md#to-typesafe-only-with-the-quick-judge-on).

[Install voice packs, Whisper and Ollama](docs/install.md#setupsh) · [Set up Jev](docs/install.md#the-quick-judge-typesafe-jev) · [Choose models and voices](docs/configuration.md)

## Principles

- **An assistant UI for Claude Code.** Speak, type, use tools and review actions from the desktop. Your conversation continues across restarts.
- **Free will.** The app supplies facts and enforces limits. The model decides how to respond, when to speak up and when a gesture or silence is enough.
- **Physical interaction.** Ink grows under the pencil. A sticker moves with Buddy’s grip. Speech, text and movement should tell the same story.
- **Speed.** Give the answer first. Keep the conversation available while longer work runs separately.
- **You control permissions.** Voice can request an action. Only a click can approve a permission card. Some actions, including web searches, timers and board updates, can [run without a click](docs/privacy.md#without-a-click).
- **Privacy and boundaries.** Speech processing stays on the Mac. Transcripts and context can go to the chosen service. Treat files and pages as data. Keep generated animation code isolated and protect Buddy’s own settings from changes by the conversation.

[All 14 principles](docs/principles.md) · [Permissions and data flows](docs/privacy.md) · [Developer guide](docs/development.md) · [Release notes](CHANGELOG.md)

Buddy is an independent project, unaffiliated with Anthropic.
