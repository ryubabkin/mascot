# Claude Code

Buddy runs on Claude Code, and works with it in four ways: your connectors, the companion, the builder and handing over a conversation. How to talk to it is in [features.md](features.md); what asks for a click is in [privacy.md](privacy.md); every setting named here is in [configuration.md](configuration.md).

## Connectors

- MCP servers set up in Claude Code and your claude.ai connectors join a few seconds after a conversation starts.
- Every connector tool asks first. On the card of a tool its connector marks as only reading, **Always (it says it only reads)** stops it asking. Buddy takes the connector's word for that; it can't check it. **Ask again** in Settings → Advanced → Connectors undoes that.
- If one needs sign-in, sign in on claude.ai, under Connectors.

## The companion

After **Install** in Settings → Advanced → Claude Code companion, the mascot tells you about your other Claude Code sessions:

- One that waits for you is said at once.
- One that finishes is told to its look around, which chooses whether and how to mention it. With no look around to be had (the local engine, offline, or the [day's allowance](on-its-own.md#in-short) of tokens spent), it says one that ran 2 minutes or more, on a card.
- Clicking the card brings forward the app the session runs in.
- Install adds three hooks to your Claude Code settings (`~/.claude/settings.json`). A copy of the old file is kept; **Remove** takes out only those three. No message or prompt is kept.

## The builder

A second Claude Code agent (Sonnet, Opus or Fable) for longer coding or file work. Add folders in Settings → Advanced → Builder, then ask: "in my-project, add ...". A card shows the task; a click starts it, and the mascot sits and types.

- **Where it works:** in a git project, in its own copy on a branch `builder/...`, where edits need no click. In a folder without git every edit asks; add git to a folder you want a branch for.
- **Its commands** follow Claude Code's defaults: one that runs inside the sandbox goes without a click, and your own allow rules allow. A command that needs to leave the sandbox asks each time, unless your allow rule covers it; its card lists the files changed so far.
- **What it refuses:** a project that has its own Claude Code hooks or git filter programs, as those would run its edits outside the sandbox without a click.
- **What it has:** the project's own `CLAUDE.md` applies. No connectors, no Mac tools. Each task is limited to 120 turns and $5 (changeable in the [settings file](configuration.md#the-settings-file)).
- **Asking about it:** "How is the builder doing?", "stop the builder". When ready it gives a report with the changed files and the branch. Nothing is committed or merged: review and merge yourself, then `git worktree remove <folder>`.
- **Following up:** "Also add tests": it goes on with its last task, in the same copy, after a card as for a new task. Only the latest task in a copy can be continued. A task in a folder without git is one run.
- **Quitting:** a running task doesn't survive a quit (it can be continued after), and it doesn't update the assistant itself.

## Handing over

"Let's continue this in Claude Code" writes a brief: what you want, what was found or decided, what is still open.

- Its card shows the brief whole and has **Open in Terminal** and **Open in the Claude app**.
- Claude Code starts with the brief in one of the builder's folders, replies with what it understood and waits for you.
- Only the brief goes, not Buddy's own conversation.

Back to the [README](../README.md).
