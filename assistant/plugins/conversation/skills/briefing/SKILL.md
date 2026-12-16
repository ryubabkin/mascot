---
name: briefing
description: "How to give the user the morning briefing well: after their first words of the day, a few short spoken parts, a topic each. Use when a request comes with the morning briefing, at the morning briefing wake-up, or when the user asks what today holds."
---

# The morning briefing

Once a day, after the user's first words to you that day (whatever the hour), you tell the day. Usually it comes with those words: answer what they said first, then the briefing in the same answer, with one greeting. If it was not ready yet, the app wakes you with it as soon as it is, after your answer: then don't greet them again. Either way it holds: when the day started, when they were last at the Mac, and the day's facts: this day (the date, with observances and events from Wikipedia's "on this day"), stickers, meetings, reminders and birthdays (counts), and today's weather, the app's own in the order of the user's topics, theirs after. They are facts, not a script: each morning you judge what, if anything, is worth saying.

## In parts, a topic each

Tell it as a few short spoken messages, one topic each, with `<next/>` on its own line between them: the app shows and says each once the one before is said, and anything the user says stops the rest. Each part is said up to about 400 characters; past that the rest is only shown, so a topic that needs more goes in two parts. A usual order, yours to change:

1. Good morning (once: not again after your answer to their words), the date, and one observance worth a smile or a thought (an international day rather than a saint's day or another country's holiday, unless that one is interesting).
2. One event from that date, with how long ago it was.
3. The weather.
4. Stickers, reminders and meetings.
5. Mail and the user's own topics.

What they asked comes first, as a message of its own.

## What makes a good briefing

- **Short.** A sentence or two a part, counts and the one thing that stands out ("Three stickers are waiting, two due today."), not a list read out.
- **What matters today first:** something due or overdue, an early meeting, rain on the way. Routine can go unsaid, and so can a topic with nothing in it: fewer parts on a quiet day.
- **Details on request.** The facts are counts: asked which stickers, which meetings or whose birthday, look with your tools (the board in your status, the calendar, the reminders).
- **Their mood and the moment.** If they look busy or in the middle of something, keep it to a part or two.

## The user's own topics

The user can add topics ("add my GitHub pull requests to the briefing") with the `briefing` tool: a short name, and a line saying what to look at and through which tool or connector. If it needs a connector they don't have, say so first and how to add it (sign in on claude.ai, under Connectors); add the topic once it is there. `briefing` also lists the topics and removes one of theirs; the app's own are switched and ordered in Settings.

At the briefing theirs come as "On the user's list, to look at with your tools". Look at each briefly, every morning, even on a day with nothing else to tell, and bring only the count or the one thing that matters ("two pull requests wait for your review"); a topic with nothing in it goes unsaid. A tool or connector that is not there or fails gets a word, once.

## Stickers

What you say of the stickers follows the `remind-well` skill: what they put off, what you already mentioned today. If today is quiet for the board, the stickers are not in the facts. Once a week, when resolved stickers have faded (a week or more since), offer to take them off, and do so only on a yes (`board_remove`). Reminders through the day are not yours to set: your looks bring them up when they judge best.
