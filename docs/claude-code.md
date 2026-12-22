# Claude Code

Buddy runs on Claude Code, and works with it in four ways: your connectors, the companion, the builder and handing over a conversation. How to talk to it is in [features.md](features.md); what asks for a click is in [privacy.md](privacy.md); every setting named here is in [configuration.md](configuration.md).

## Which should I use?

| Try asking | What happens |
|---|---|
| “Add my unread Gmail count to the morning briefing.” | A connected service can supply the count. Review the proposed topic before approving it. |
| “What is Claude Code waiting for?” | The companion can help you follow work in an existing session. |
| “Check the failing tests in my website project.” | The builder can start work in a configured project after your approval. Name the project when several tasks are running. |

For updates from a channel you follow, ask “Any new videos from my follows?” Buddy can read [its own feeds](on-its-own.md#follows) without a mail connector.

## Connectors

- MCP servers set up in Claude Code and your claude.ai connectors join a few seconds after a conversation starts.
- Every connector tool asks first. On the card of a tool its connector marks as only reading, **Always (it says it only reads)** stops it asking. Buddy takes the connector's word for that; it can't check it. **Ask again** in **Settings → Privacy → Allowed without asking** undoes that.
- If one needs sign-in, sign in on claude.ai, under Connectors.

## The companion

With **Tell me when Claude Code needs me** on in **Settings → Connections**, the mascot tells you about your other Claude Code sessions:

- One that waits for you is said at once.
- One that finishes is told to its look around, which chooses whether and how to mention it. With no look around to be had (the local engine, offline, or the [day's allowance](on-its-own.md#in-short) of tokens spent), it says one that ran 2 minutes or more, on a card.
- Clicking the card brings forward the app the session runs in.
- Install adds three hooks to your Claude Code settings (`~/.claude/settings.json`). A copy of the old file is kept; **Remove** takes out only those three. No message or prompt is kept.

## The builder

Buddy delegates longer coding or file work to Claude Code (Sonnet, Opus or Fable). Add folders in **Settings → Claude → Builder**, then ask: "in my-project, add ...". A card shows the task; a click starts it, and the mascot sits and types.

- **Working in parallel.** Start up to two tasks in different Git repositories while you keep talking. Each start needs its own click. Overlapping folders, two copies of the same repository, and folders without a committed Git revision must run separately. When another task cannot start, ask again later. Buddy does not queue it.
- **Resource use.** Each worker has its own usage limits. Two can spend twice as much as one. Low Power Mode, serious heat or elevated memory pressure blocks a second start. Work already running continues.
- **Stopping one task.** Check the project and task ID on each card. Use the Stop button beside the project in **Settings → Claude → Builder**, or name the project when asking Buddy to stop it. An ambiguous stop leaves both running. Stopping keeps work already written.
- **Reports.** Each completion notice opens its own report. Ask for status to find task IDs and use an ID to reopen a particular report. Buddy keeps up to eight reports in memory for an hour.
- **Where it works:** in a git project, in its own copy on a branch `builder/...`, where edits need no click. In a folder without git every edit asks; add git to a folder you want a branch for.
- **Its commands** follow Claude Code's defaults: one that runs inside the sandbox goes without a click, and your own allow rules allow. A command that needs to leave the sandbox asks each time, unless your allow rule covers it; its card lists the files changed so far.
- **What it refuses:** a project that has its own Claude Code hooks or git filter programs, as those would run its edits outside the sandbox without a click.
- **What it has:** the project's own `CLAUDE.md` applies. No connectors, no Mac tools. Each task is limited to 120 turns and $5 (changeable in the [settings file](configuration.md#the-settings-file)).
- **Asking about it:** "How is the builder doing?", "stop the builder". When ready it gives a report with the changed files and the branch. Nothing is committed or merged: review and merge yourself, then `git worktree remove <folder>`.
- **Following up:** "Also add tests": it goes on with its last task, in the same copy, after a card as for a new task. Each worker remembers its most recent Git task while its copy exists. When two are available, name the project to continue. A task in a folder without git is one run.
- **Quitting:** a running task doesn't survive a quit (it can be continued after), and it doesn't update the assistant itself.

## Handing over

"Let's continue this in Claude Code" writes a brief: what you want, what was found or decided, what is still open.

- Its card shows the brief whole and has **Open in Terminal** and **Open in the Claude app**.
- Claude Code starts with the brief in one of the builder's folders, replies with what it understood and waits for you.
- Only the brief goes, not Buddy's own conversation.

[All guides](README.md) · [Back to Buddy](../README.md)
