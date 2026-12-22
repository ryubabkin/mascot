# The sticker board and your notes

Your open items as paper stickers on the desktop, and the notes folder they are kept in. How to talk to Buddy is in [features.md](features.md); how it reminds you of stickers is in [on-its-own.md](on-its-own.md#what-waits-to-be-told-and-its-pace); every setting named here is in [configuration.md](configuration.md).

## The sticker board

Your open items as paper notes on the desktop, behind every window, placed a little at random like a real board. Say "add a sticker: call the bank, due Friday", "make the bank one active", "the report is resolved", "add to the bank one: ask for the limit", "remove it". Adding, changing and removing stickers take no click.

- **Look:** plain pale yellow paper, or a colour for a project or activity (pink, blue, green, orange, purple, grey). A new sticker gets the colour of others from the same project, and it says so. One in progress is pinned up; a resolved one is crossed out with a pen; an overdue date is red. On each: the title, a small comment and the due date, in handwriting.
- **Placing:** a new sticker lands on the left, one in progress in the middle, a resolved one on the right; drag any anywhere. Its place is kept on this Mac.
- **Importance:** important stickers sit in the top third, unimportant ones in the bottom third ("make the bank one important"). Drag one into another third and its importance changes with it. In the note it shows as a `#high` or `#low` tag.
- **Acted out:** when the assistant adds, changes, moves or takes off a sticker, the mascot does it with the sticker itself.
  - It brings a new one blank and writes it, writes a change over the old words, carries a moved one to its new column, and carries one taken off to the screen's edge, where it fades. The assistant picks only which scene plays there.
  - While it hides, in a game, while you drag it, or with Reduce motion on, the change just shows.
  - A change you make in Obsidian is not acted out.
- **Where it is kept:** a note called Board in the notes folder, in the format of Obsidian's Kanban plugin, with three lanes: New, In progress, Resolved.
  - The note is changed line by line, so the plugin's settings and other lines stay. Cards you add in Obsidian appear on the desktop.
  - The last 10 versions, and one a day for 30 days, are kept in the data folder.
- **Obsidian's Kanban view** can save its own copy over changes the assistant made meanwhile: close that view while you use the assistant on the board.
- **One desktop:** the board lives on one desktop (Space), remembered across restarts and never put in a full-screen app's space. Right-click Buddy and choose **Bring stickers to this desktop**, or use **Bring them here** in **Settings → Features**.
- **When the app is closed** the stickers leave the desktop; the board stays in the notes folder.

### Reminders about stickers

**Morning.** Buddy reports counts. “Three open, one due today” means the due item is already included in the three. Ask “Which one?” to have Buddy check the current board. You can then say “Move ‘Send the invoice’ into progress” and “Continue the briefing.”

**Daytime.** Buddy can identify a particular sticker by title. A due item normally leaves the queue for an hour after delivery. If it becomes more urgent, Buddy can bring it back sooner. [How the news queue works](on-its-own.md#what-waits-to-be-told-and-its-pace).

**Privacy.** Turn off **Settings → Features → Let Claude see sticker titles** to exclude the board from automatic context, the morning count and daytime sticker reminders. A quiet day also suppresses reminders.

- Say "not now" or "later" about a sticker, "snooze the bank one until Monday", "no reminders today" ("quiet today"), or "remind me less" or "more".

## The notes folder and Obsidian

The notes folder is any folder of Markdown files (`~/Buddy` by default), or an Obsidian vault. It holds the board, daily notes and the documents it saves.

- **Its own folder** (called Assistant by default) is its own: it makes, changes, moves and deletes there with no card (a deleted file goes to the Trash). Hidden files, `CLAUDE.md`/`AGENTS.md`, links out of it and anything that looks like a secret still ask.
- **The rest of the notes folder** is read-only to it, except daily notes, the board and moving a note. Places you close in the [settings file](configuration.md#the-settings-file) are left out.
- **With an Obsidian vault** and Obsidian running, it can search notes, read them, write daily notes and its own documents, and ask Obsidian for backlinks, links, orphans, dead ends, unresolved links and Bases. Its skills cover Obsidian Markdown, Bases, Canvas, the Obsidian command line and LLM wikis.
- **With a plain folder,** notes, memory and the board are Markdown files and the Obsidian-only tools and skills stay off.

[All guides](README.md) · [Back to Buddy](../README.md)
