# What it does on its own

What Buddy does and says without being asked: alerts, watches, follows, the news it keeps for you, and the morning briefing. How to talk to it is in [features.md](features.md); its body and pastimes are in [characters.md](characters.md); every setting named here is in [configuration.md](configuration.md).

## In short

Between conversations it:

- takes a look around now and then (see [characters.md](characters.md#looking-around-by-itself)), drifts among its pastimes and may dress for holidays in your selected calendars;
- tells you news and your own things at its own pace. A small thing may only be shown in its cloud, not spoken: it stays until you click Buddy or talk to it, and counts as told only then;
- mentions a meeting before it starts;
- gives the morning briefing after your first words of the day;
- comes back at its own wake-ups;
- now and then draws itself a new scene.

Two limits hold all of it:

- **Nothing unasked in quiet hours, a call, focus or while the screen is shared.** What it held back is mentioned with your next request. Timers and alarms you set still ring, and with **Appear if urgent** on, what you asked to be told still shows under a "!". The code calls this border "the gate".
- **The day's allowance:** a budget of tokens a day for what it does by itself (1,000,000 by default; in Settings, under Behaviour). It is released hour by hour outside quiet hours, so the morning can't use up the evening. What you ask for is never counted.

## Learning and quiet drawing

At its usual looks Buddy considers its learned notes, recent activities and reactions, including which gestures it keeps wanting but lacks. A play count says how often a gesture was shown. Buddy retiring a gesture no longer counts as you rejecting it. Explicit corrections take precedence over guesses. With the quick judge enabled, the first eligible follow-up within a minute of a sketchbook performance can also give Buddy a hint that you liked or disliked that gesture. A hint alone does not delete a scene.

Buddy can choose to draw, wait or do nothing. A drawing from a quiet look goes through the usual writer and critic and stays in the sketchbook for later. No new timer wakes Buddy. A direct request can take the foreground while a drawing is under review. Editing the learned notes while a look is being decided invalidates its proposed drawing or retirement.

Per character, Buddy can keep one new autonomous scene every seven days. It may try twice in a rolling week, at least a day apart, subject to the usual allowance. A failed review leaves room for a fresh decision later. No retry runs automatically. A restart keeps the attempt dates. Requests you make yourself are separate.

## Repeated activities

Buddy chooses its own activities. Each look can see the last five starts, approximate play time for the four most played activities in the past two hours, and how often it chose the same set over what span. A quick burst of looks can repeat a choice without adding play time. These facts stay with each character’s fatigue record and help it decide whether to continue, change activities or rest.

A tired activity finishes its round. If the whole set is too tired, Buddy asks once for a new choice. It can also wait. The next look sees which scenes need more rest and an estimate in minutes. Reordering the same scenes does not trigger another request. There is no rotation schedule.

## Alerts

- **Meetings:** when a meeting is an hour away or less, its look around chooses when to say it (0 to 60 minutes before the start), learned from how soon you clicked the last ones; 5 minutes before when no look around can be had. The app says it with its title.
- **Reminders** with a time are said when due.
- **A slow answer** stays until seen, and **a card waiting** is mentioned once (see [features.md](features.md#what-to-expect-when-you-talk)).
- It waits while it is listening, working, talking or playing.
- **Its own wake-ups:** moments Claude sets itself, to ask how something went or to check on something.
  - The app keeps them across restarts: up to 20, at most every half hour, up to 60 days ahead. One missed while the Mac was off comes once.
  - What you ask to be reminded of goes to Reminders, the calendar or a timer, never to a wake-up.

## Watches

- "Tell me when the download finishes": a watch on Downloads. It tells once and stops; a file watch ends after a day (a week at most). A file arriving in another folder takes a click to watch.
- Up to 10 watches, each surviving a restart. A web page is followed instead ([Follows](#follows)).
- "What are you watching?" lists them; "stop watching the download" (or the folder's name) ends one, "stop watching" ends all. **Settings → Features** lists them, each with **Stop watching**.

## Follows

Ask it to follow something; a card shows the address (or the connector and what to watch for). Each follow stays until you stop it, in **Settings → Follows** or by asking, except a page, which ends at its date. Feeds have no limit: stop a noisy one by asking or in Settings. Pages, topics and follows through a connector share a limit of 200 (topics and connectors also have their own, below).

| Kind | How it is checked | Pace |
|---|---|---|
| A feed (a channel, a blog, a newsletter, a releases page) | The app finds the feed that page names (on the page's own site, public https only) and reads it itself, with no tokens. What is new (titles, dates and links) is marked as other people's words | Hourly unless you asked otherwise |
| A topic with no feed (a launch date) | A small background session on Haiku that can only search the web and read public https pages, asked for neutral news (no politics, religion or sports unless the topic is about them). Up to 10 topics, never while you are talking to it. What it found before is not told again | Daily unless you asked otherwise; every 6 hours at most often |
| Something through a connector you added (an X account, a GitHub repository's releases, mail from a given sender) | A small background session that may use only that connector's tools that read (by the connector's own claim), no other tools or connectors, up to 5 things a connector. Mail is listed, never opened or marked | Daily unless you asked otherwise; hourly at most often |
| A web page itself ("tell me when tickets go on sale", "watch the status page") | The app fetches it at the pace you asked for, without cookies, and tells Claude when it changes or when given words appear or disappear. That shows under "!" even in quiet hours, a call or focus, like anything you asked to be told. A clock ticking on the page is not a change. Words that came or went end it; so do its end date (a week unless you asked, 30 days at most) and five failed fetches in a row, each said | Hourly unless you asked otherwise, every 15 minutes at most often |

Follows start with five topics, given once: AI news, cinema and shows, science and space, prizes and awards, records and curiosities. They are ordinary topics: stop any of them, and they are not given again.

## What waits to be told, and its pace

One queue in the data folder holds news and your own things, in this order:

| Priority | What | Worth telling for |
|---|---|---|
| 1 (a look at once) | A new task through a connector you follow; an event added to or changed in your calendar (its day and time only, never its title or place) | A day; a calendar change until the event starts |
| 2 | A sticker due today or overdue (each day it holds); that new mail arrived through a connector (nothing of who or what); anything else through a connector | A day |
| 3 | A feed's news | Two days |
| 4 | A topic's news; every other sticker, with its numbers only (state, dates, how long untouched, importance), once a day and again when it changes | Three days; a day |

- A look sees up to five waiting items. When newer feed entries or repeated due stickers would crowd out the oldest waiting feed entry, Buddy shows that entry in place of one of them. The queue keeps its original order. Music can be a good time for a brief mention. Buddy decides whether to speak.
- A sticker resolved, put off or moved on, or an event gone, waits no more. A quiet day and **Stickers go to Claude** off hold the stickers.
- **The weather:** with it on, its looks around also get the next hours' forecast, and a change in what is coming is told as it comes, for it to judge whether it is worth a word. While you are away at night (quiet hours, or midnight to 05:00 when none are set), a new sky or forecast wakes no look around; the next one sees it.
- **Its pace:** how often it speaks up when something waits.
  - To start with, a look around comes about 15 minutes after it last spoke: while you are at the Mac with nothing of yours open, outside quiet hours, a call, focus and a shared screen, and not before the day's morning briefing.
  - Each look around sees its last remarks and what you did after each (stroked, shook, answered, opened the link, or nothing) and how much waits, and changes the pace as it sees fit: once a minute at most often, once a day at least.
  - "Remind me less", "every two hours" or "more often today" reach its looks around as your words, and it sets its pace by them.
  - While a sticker due today or overdue is not started, a look around comes at least once an hour, however slow the pace; that too can be changed in words.
  - Settings shows the pace, with **Reset**.
- Buddy can combine related feed or topic entries from one look into a short update, such as two parts of a tutorial. The first entry supplies the link under the message. Individual links remain in the queue. A reminder stays separate.
- Whether now is a good moment, which one to tell and in what words is its judgement at a look around. A told item's link shows as a button under the words, and those words stay after being spoken until you click or something else comes.
- "What else is on your list?", "any news?" or "what was that news?" goes down all that waits, then what was told lately. Looking at the list leaves it intact. A successful reply identifies the entries it covered. They leave the active queue after playback completes or you acknowledge the displayed answer. If it omits an item number, that item stays in the queue and Buddy might mention it again.
- After Buddy tells you about a due sticker or task, it leaves the queue for an hour. Buddy can choose a shorter wait down to five minutes when urgency rises. A changed due sticker can come back immediately. A resolved sticker drops out. Returning reminders follow unheard items. The wait sets eligibility and never forces speech.

### Adapting to interruptions

Buddy remembers up to 24 voluntary updates for six hours or until quit. A click to stop speech, a click acknowledging a message and opening a link are different signals. Only actions within two minutes count. At its usual looks Buddy sees counts for the current sound conditions and can choose to wait, show a message silently or change its pace. A stop alone says little about why you clicked. Your stated wishes take priority. Reset beside the pace clears these signals along with the pace.

With the quick judge on, the first eligible short follow-up can clarify whether you explicitly asked for more or fewer interruptions. This uses the same request as the initial face. When the judge is off or unsure, Claude still handles your request, can save a pace wish and sees local counts at the next look.

### Inspecting the queue

In **Settings → Follows → News queue**, expand a group to see what is waiting, when a postponed reminder becomes eligible again, or which items Buddy marked as delivered. Waiting items appear in queue order. Reading this view never acknowledges anything. **Expired** shows up to 20 unheard items by number, category and expiry time. **Recent looks** shows the last 12 background decisions or failures. A reply can be held before it reaches you, and a silent decision is a successful look.

**Speaking** means playback is pending or active. **Spoken** means the audio finished. It cannot confirm you heard it. **Displayed** means the answer is waiting for your acknowledgment. Dismissing the message with a click, opening its link or addressing Buddy again acknowledges it. An automatic replacement, a stopped voice or an audio failure leaves the update waiting. If Buddy was interrupted halfway through a group, you may hear the whole group again. Opening Settings does not acknowledge a message.

When background looks fail, Buddy holds subsequent changes and sends them together at the next eligible opportunity. The initial delay is one minute for network problems, timeouts and other errors, two minutes for overload, five minutes for a rate limit and fifteen minutes for sign-in trouble. Consecutive failures double the delay up to 30 minutes. A successful look clears the wait. A new macOS warning may bypass it. This adds no polling or scheduled model requests. The displayed time is the earliest ordinary look, not a promise to speak then. A sign-in problem may require you to sign back in to Claude Code.

## Morning briefing

Once a day, after your **first words to Buddy that day** (spoken, typed or a click), at whatever hour, it tells the day.

- The briefing is gathered as soon as your day starts and you are at the Mac, so your first words are answered and the briefing follows in the same answer, with one greeting. If it is not ready yet, it comes in a turn of its own as soon as it is, without a second greeting.
- Until the briefing is told, Buddy says nothing of its own (a macOS warning still comes).
- Your day starts the first time you are at the Mac after the night: your quiet hours, or 00:00–05:00 if you have none. Calls, focus and a shared screen hold it.

It comes in parts, one topic per spoken message, each said after the one before. A usual order, which the assistant may change:

1. Good morning, the date, and one of the day's observances.
2. One event from history on that date, with how long ago it was.
3. The weather.
4. Stickers, reminders and meetings.
5. Mail and your own topics.

What you asked comes first, as a message of its own. Anything you say stops the rest. On a quiet day there are fewer parts; with nothing at all to tell, there is no briefing. Ask and it looks up the details ("which meetings?").

| Topic (default order) | What the app gathers |
|---|---|
| This day | The date, the day's observances and events from that date, from Wikipedia's "on this day", in Ukrainian or English as the app speaks. Only the date is sent |
| Stickers | Open, overdue, due today and resolved, as counts. Left out when **Stickers go to Claude** is off or you said "quiet today" |
| Meetings | How many are left today, and when the first starts |
| Reminders | Due today or overdue (a count) |
| Birthdays | From the Birthdays calendar (a count, never names) |
| Weather | Today's lowest and highest temperature, and when rain or snow comes, for the city it last looked up. The same switch enables weather updates for scenes |
| Your own topics | Up to 8: see below |

**Your own topics:**

- "Add my GitHub pull requests to the briefing": a short name and a line of what to look at, and through which connector, with a click each time. It looks every morning with its tools and brings only the count or the one thing that matters.
- It walks you through adding a missing connector.
- A topic can be a number counted through a connector ("add my unread mail", through Gmail): a small background session with only that connector's reading tools counts it, and only the number reaches the conversation ("Mail: 12").
- "What's in my briefing" lists them; it removes one when you ask.

Once a week, when resolved stickers have faded, it offers at the briefing to take them off; nothing is removed without your yes.

Back to the [README](../README.md).
