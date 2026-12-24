# What it does on its own

Buddy can [brief you in the morning](#morning-briefing), [watch a page](#watches), [follow a source](#follows) and [tell you about changes](#what-waits-to-be-told-and-its-pace). You can also ask for an update at any time.

## In short

- **In the morning**, Buddy answers your first request, then gives a topic at a time. Expect counts for tasks and stickers. You can interrupt, ask for details and continue.
- **During the day**, Buddy can mention a particular task, sticker or calendar change by name. It can also group related news. It chooses when to speak or leave a message on screen.
- **When you want quiet**, use a focus session, quiet hours or “Remind me less.” Calls and detected sharing hold ordinary unsolicited speech. [Alerts](#alerts) such as timers and urgent cards have their own rules.
- **To see what you missed**, open **Settings → Notifications → Waiting to be told**. Opening this view leaves the items waiting.
- **Between conversations**, Buddy can [choose an activity or make a scene](characters.md#new-scenes-and-how-it-learns). Its background work has a daily allowance. [Settings](configuration.md) explains what counts toward it.

## Learning and quiet drawing

At its usual looks Buddy considers its learned notes, recent activities and reactions, including which gestures it keeps wanting but lacks. A play count says how often a gesture was shown. Buddy retiring a gesture no longer counts as you rejecting it. Explicit corrections take precedence over guesses. With the quick judge enabled, the first eligible follow-up within a minute of a sketchbook performance can also give Buddy a hint that you liked or disliked that gesture. A hint alone does not delete a scene.

Buddy can choose to draw, wait or do nothing. A drawing from a quiet look goes through the usual writer and critic and stays in the sketchbook for later. No new timer wakes Buddy. A direct request can take the foreground while a drawing is under review. Editing the learned notes while a look is being decided invalidates its proposed drawing or retirement.

Per character, Buddy can keep one new autonomous scene every seven days. It may try twice in a rolling week, at least a day apart, subject to the usual allowance. A failed review leaves room for a fresh decision later. No retry runs automatically. A restart keeps the attempt dates. Requests you make yourself are separate.

### Do these scenes get used?

Run `node tools/reflection.mjs` from the project folder for a local count across characters. It reads the sketchbooks only when invoked. It prints counts without names, scripts or feedback. Only scenes saved by quiet reflection since tracking began have an origin marker. Older scenes stay unclassified.

The report separates unseen scenes, those shown once, those shown repeatedly and those rejected. Event assignments can overlap the playback counts. Removed entries disappear from the totals. A replay means Buddy used the scene again. It tells you nothing on its own about whether you liked it. These counts never trigger a drawing or a deletion.

## Repeated activities

Buddy chooses its own activities. Each look can see the last five starts, approximate play time for the four most played activities in the past two hours, and how often it chose the same set over what span. A quick burst of looks can repeat a choice without adding play time. These facts stay with each character’s fatigue record and help it decide whether to continue, change activities or rest.

Something passing, such as a walk to another desktop, a stroke, a remark or a card, only pauses an activity: Buddy goes on with it for the time it had left, unless its look has chosen a set without it. A shake ends it. A tired activity finishes its round. If the whole set is too tired, Buddy asks once for a new choice. It can also wait. The next look sees which scenes need more rest and an estimate in minutes. Reordering the same scenes does not trigger another request. There is no rotation schedule.

## Alerts

- **Meetings:** when a meeting is an hour away or less, its look around chooses whether and when to say it (0 to 60 minutes before the start), from its notes about you and how soon you clicked the last ones; 5 minutes before when it made no choice. The app says it with its title.
- **Reminders** with a time are said when due.
- **A slow answer** stays until seen, and **a card waiting** is mentioned once (see [features.md](features.md#what-to-expect-when-you-talk)).
- It waits while it is listening, working, talking or playing.
- **Its own wake-ups:** moments Claude sets itself, to ask how something went or to check on something.
  - The app keeps them across restarts: up to 20, at most every half hour, up to 60 days ahead. One missed while the Mac was off comes once.
  - What you ask to be reminded of goes to Reminders, the calendar or a timer, never to a wake-up.

## Watches

- "Tell me when the download finishes": a watch on Downloads. It tells once and stops; a file watch ends after a day (a week at most). A file arriving in another folder takes a click to watch.
- Up to 10 watches, each surviving a restart. A web page is followed instead ([Follows](#follows)).
- "What are you watching?" lists them; "stop watching the download" (or the folder's name) ends one, "stop watching" ends all. **Settings → Notifications → Following** lists them, each with **Remove**.

## Follows

Ask it to follow something; a page needs no click unless you [switched that off](privacy.md#without-a-click); for anything else a card shows the address, the topic, or the connector and what to watch for. You can also add one yourself: **Settings → Notifications → Following → Add…** takes a channel or site, [all your YouTube subscriptions](install.md#youtube-subscriptions), a topic, something in a connector, or a folder. Paste any address: with no name given, it takes the channel's own. Your click there is the approval, so no card asks again. Each follow stays until you stop it, in **Settings → Notifications** or by asking, except a page, which ends at its date. Feeds have no limit: stop a noisy one by asking or in Settings. Pages, topics and follows through a connector share a limit of 200 (topics and connectors also have their own, below).

| Kind | How it is checked | Pace |
|---|---|---|
| A feed (a channel, a blog, a newsletter, a releases page) | The app finds the feed that page names (on the page's own site, public https only) and reads it itself, with no tokens. What is new (titles, dates and links) is marked as other people's words | Hourly unless you asked otherwise |
| A public Telegram channel (`t.me/name`) | The app reads the channel's public page itself, with no tokens or account. Private chats and invitation links don't work | Hourly unless you asked otherwise |
| A topic with no feed (a launch date) | A small background session on Haiku that can only search the web and read public https pages, asked for neutral news (no politics, religion or sports unless the topic is about them). Up to 10 topics, never while you are talking to it. What it found before is not told again | Daily unless you asked otherwise; every 6 hours at most often |
| Something through a connector you added (an X account, a GitHub repository's releases, mail from a given sender) | A small background session that may use only that connector's tools that read (by the connector's own claim), no other tools or connectors, up to 5 things a connector. Mail is listed, never opened or marked | Daily unless you asked otherwise; hourly at most often |
| A web page itself ("tell me when tickets go on sale", "watch the status page") | The app fetches it at the pace you asked for, without cookies, and tells Claude when it changes or when given words appear or disappear. That shows under "!" even in quiet hours, a call or focus, like anything you asked to be told. A clock ticking on the page is not a change. Words that came or went end it; so do its end date (a week unless you asked, 30 days at most) and five failed fetches in a row, each said | Hourly unless you asked otherwise, every 15 minutes at most often |

Reddit no longer serves feeds to apps, and X has no free one: for X use a connector, for Reddit a topic.

Follows start with five topics, given once: AI news, cinema and shows, science and space, prizes and awards, records and curiosities. They are ordinary topics: stop any of them, and they are not given again.

**During sleep or screen lock**, Buddy holds voluntary updates and new topic searches. An in-flight search keeps its remaining time. A lost search gets one early retry after a minute. A late result cannot replace a newer one. An interrupted announcement stays available.

## What waits to be told, and its pace

The briefing and daytime updates share a list of waiting items. A newly discovered item can trigger a background decision, which the app calls a *look*. This is a chance to speak. It does not take a screenshot.

| Order for new items | What can be mentioned | How long an item stays eligible |
|---|---|---|
| 1 | A new task from a connected service, or a calendar addition or change | Unheard tasks until covered. Calendar changes until the event starts, up to 14 days |
| 2 | A due or overdue sticker, new mail, or another connector update | Mail and connector items until covered. Due stickers are checked again each day |
| 3 | A feed entry, such as a video or release | Until covered |
| 4 | A followed topic or another open sticker | Topics until covered. Stickers for up to a day, refreshed on change |

**What gets picked.** Buddy considers up to five items at a time. Calendar changes that wait together count as one item, told in one go with their number, the first and the last date. Urgent tasks and calendar changes keep priority. When there’s room, a returning due sticker and a new sticker can take turns alongside the oldest followed update. Items that have waited out of view rotate in, with earlier expirations breaking ties. Buddy can group related news and sees how many items arrived, were delivered or expired in the recent history. The optional [quick judge](privacy.md#to-typesafe-only-with-the-quick-judge-on) can suggest an item for the next check.

**When you hear it.** Buddy starts with a pace of about 15 minutes between confirmed queue updates. Replying to you leaves that clock alone. Buddy can change the pace from one minute to a day. After a silent check, Buddy can choose a separate time to reconsider. Without a choice, a scheduled check that ends in silence gets another opportunity in half the usual interval, between one and 30 minutes. Each check can still end in silence. The usual privacy, quiet hours, presence and attention limits apply. Only preferences you actually express appear as your wishes. Shake Buddy to pause unsolicited updates for 15 minutes or through the end of an active busy calendar event, whichever is later. You can still summon Buddy.

**What Buddy says.** A daytime reminder might say “Your sticker ‘Send the invoice’ is due today.” Calendar titles are added on the Mac when permitted. A mail notice only says that mail arrived. Ask for the sender or subject if you want details. Related feed entries can share one announcement, with a link to the first item.

**Daytime topics.** Buddy can choose several topics in one response, with separate playback and delivery receipts. Interrupting leaves unfinished topics waiting. Ask Buddy to defer specific items or the daytime inbox, resume, or archive particular feed stories. Buddy interprets your request in context. When speech is enabled, an update uses the chosen voice or stays pending. With speech off a card waits for acknowledgment.

**Related reports.** Buddy sees source counts and a few titles, with more available in pages of ten. During the day Buddy can credit only the specific items it reviewed. A compact overview shows the number of sources and the size of the busiest ones. The optional headline comparison in Advanced asks Jev about similar reports across sources. Buddy saves comparison results with local inbox items so it can reuse them after a restart. It is off by default, runs in the background and has no power to dismiss news.

**What happens next.** Completed playback or acknowledgment takes a delivered item out of the waiting list. A recurring task or due sticker normally waits an hour before returning. Buddy can shorten this to as little as five minutes as urgency increases. Snoozing, resolving or removing a sticker changes its eligibility. Interrupted playback leaves the item available.

**How much is kept.** New items join the back of their priority group. Waiting items survive restarts and a busy inbox. Real deadlines still apply. Unheard news stays pending until Buddy delivers it, you archive it or you unfollow the source. Unfollowing immediately removes pending updates from that source, including postponed items. Delivered items stay in the local inbox history for 48 hours from delivery, even when a single summary covers hundreds of them. The preview and page size limit how much Buddy reads at once. Ask “What else is waiting?” to catch up. Reading the list alone does not mark anything delivered.

For weather updates, type your city in **Settings → Features → Weather**, or ask Buddy to save it, for example “Use Lviv as my default weather city,” and confirm on the card. Turn on **Check it by itself** there, or **Weather** in the morning briefing: it is one switch. The same switch controls weather-aware scenes. Asking “Will it rain in Paris tomorrow?” leaves your default alone. You can still ask for a forecast with automatic weather off. Forecast changes can prompt a look during the day.

### Adapting to interruptions

When one recording alternates between music and speech, Buddy can defer repeat changes of a familiar sound until its next look. The first sustained appearance of a new leading sound and the end of playback can still bring a look.

Buddy remembers up to 24 voluntary updates for six hours or until quit. A click to stop speech, a click acknowledging a message and opening a link are different signals. Only actions within two minutes count. At its usual looks Buddy sees counts for the current sound conditions and can choose to wait or change its pace. A silent reaction to the desktop remains possible. With speech enabled, queued updates use the selected voice. A stop alone says little about why you clicked. Your stated wishes take priority. **Clear recent reactions** in Settings → Memory clears these signals. The pace stays.

With the quick judge on, the first eligible short follow-up can clarify whether you explicitly asked for more or fewer interruptions. This uses the same request as the initial face. When the judge is off or unsure, Claude still handles your request, can save a pace wish and sees local counts at the next look.

### Inspecting the queue

In **Settings → Notifications → Waiting to be told**, a line says why things wait and when the next chance comes. If Claude couldn’t be reached, it names the reason, and **Try now** ends the wait. **Tell me now** asks for what is waiting, like any request of yours. Expand a group to see what is waiting, when a postponed reminder becomes eligible again, or which items Buddy marked as delivered. Waiting items appear in queue order. Reading this view never acknowledges anything. **Expired** shows up to 20 unheard items by number, category and expiry time. **Recent background checks**, in **Settings → Advanced**, shows the last 12 background decisions or failures. A reply can be held before it reaches you, and a silent decision is a successful look.

**Speaking** means playback is pending or active. **Spoken** means the audio finished. It cannot confirm you heard it. **Displayed** means the answer is waiting for your acknowledgment. Dismissing the message with a click, opening its link or addressing Buddy again acknowledges it. An automatic replacement, a stopped voice or an audio failure leaves the update waiting. If Buddy was interrupted halfway through a group, you may hear the whole group again. Opening Settings does not acknowledge a message.

When background looks fail, Buddy holds subsequent changes and sends them together at the next eligible opportunity. The initial delay is one minute for network problems, timeouts and other errors, two minutes for overload, five minutes for a rate limit and fifteen minutes for sign-in trouble. Consecutive failures double the delay up to 30 minutes. A successful look clears the wait. A new macOS warning may bypass it. This adds no polling or scheduled model requests. The displayed time is the earliest ordinary look, not a promise to speak then. A sign-in problem may require you to sign back in to Claude Code.

## Morning briefing

Open **Settings → Notifications**. Turn on **Morning briefing**, switch off anything you want to skip and drag topics into your preferred order. This is a once-a-day conversation on the cloud engine. You do not need to arrive at a fixed hour.

Buddy gathers the slower information while you are at the Mac. If you press Fn or speak before the full queue is ready, Buddy keeps preparing it. Ask for the briefing during that time and Buddy tells you it is still preparing. Once ready it asks whether to start and waits for your answer. If everything is ready before your first interaction, the opening can accompany your first reply. Say “continue” to resume an interrupted briefing. Playback needs no separate approval card. If a call, quiet hours, focus or sharing intervenes, the briefing can wait.

### What you can include

| Topic | What you hear |
|---|---|
| This day | The date and an observance, followed separately by a historical event when available. Wikipedia supplies the material. |
| Stickers | Counts of open, in-progress, overdue, due-today and resolved stickers. You can ask for their names. Quiet days and the sticker privacy switch apply. |
| Meetings | The number remaining today and the first start time. |
| Reminders | How many are overdue or due today. |
| Birthdays | The count from the Birthdays calendar. |
| Weather | The forecast for your saved city. This switch also enables weather-aware activity. |
| Followed news | One spoken overview across channels and topics. Buddy may connect related stories or suggest where to start. Tasks, mail and other connected services get counts only. |
| Your topics | Up to eight additions, including counts from a connected service. Each keeps its position in the list. |

Buddy receives totals and a sample of up to 24 public headlines across all sources for the morning overview. A source summary can cover a whole batch, even if there are more than ten videos. Sources Buddy leaves out stay in the daytime queue. An interrupted overview leaves its items pending.

Buddy skips empty or unavailable topics. Switching off **Followed news** here leaves your daytime follows in place. A count you heard can mark the corresponding items as delivered. Ask for details even after they leave the waiting list.

### Try a follow-up

For up to ten minutes after a topic reaches you, Buddy has a short reference to help interpret questions like “Which ones?” A sticker count points back to the board, meetings to the calendar and reminders to the reminder list. For news, the reference identifies the updates the summary covered. Interrupting the next topic leaves the previous reference in place.

> **Buddy** — Three stickers are open. One is due today.
>
> **You** — Which one?
>
> **Buddy** — “Send the invoice.”
>
> **You** — Continue the briefing, but skip weather.

An interruption can pause the remaining topics. An unfinished topic may start again. Ask “Continue the briefing”, “Skip meetings” or “That’s enough for today.” The remaining list is kept in memory during this run of Buddy.

To add a topic, try “Add the number of unread Gmail messages to my briefing.” Buddy can ask you to connect the service and approve the addition. For a connector count, the background check reads through that connector and returns a number. Ask “What’s in my briefing?” to review the list.

[All guides](README.md) · [Back to Buddy](../README.md)
