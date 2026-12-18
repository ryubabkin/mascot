# Focused Buddy checks · 18 December 2026

## P5.1 and P5.2 · Behavior and measured usage

One pass of [the 13 focused cases](../bridge/test/focus.json) at 8eb66bc. Each case ran in its own process with the cloud conversation, a temporary working directory, synthetic notes and simulated app responses. Jev was disabled. The runner selected one case before each launch. The behavior and timing measurements share the same requests. This difficult subset is unsuitable for estimating general accuracy.

The first text is the first delta emitted to the client, measured from sending the test request. A dash means the event was absent. Tool latency is the time to the first notification. Total time ends at completion of the turn. Values exclude speech synthesis. Usage is the sum of the main-loop SDK result fields for that case. Input excludes writes and reads. A case can involve several model steps.

| Case | Grade | First text ms | First tool ms | Total ms | Input | Cache writes | Cache reads | Output |
|---|---|---:|---:|---:|---:|---:|---:|---:|
| c-27 | MISS | 2035 | — | 2390 | 2 | 35333 | 0 | 78 |
| c-28 | ok | 1871 | — | 1895 | 2 | 18556 | 16761 | 21 |
| c-29 | ok | 5530 | 2982 | 5545 | 4 | 21533 | 52094 | 574 |
| c-30 | MISS | 1644 | — | 2214 | 2 | 18533 | 16761 | 86 |
| r-en-17 | ok | 1745 | — | 2024 | 2 | 18358 | 16761 | 57 |
| r-en-18 | MISS | 4898 | 2416 | 4962 | 6 | 20821 | 89342 | 301 |
| r-uk-19 | MISS | 1949 | — | 2434 | 2 | 18373 | 16761 | 73 |
| r-uk-20 | MISS | 4564 | 2276 | 4573 | 6 | 20806 | 89329 | 275 |
| x-en-61 | MISS | 2909 | — | 2932 | 2 | 18378 | 16761 | 39 |
| x-uk-65 | MISS | 1799 | — | 1824 | 2 | 18398 | 16761 | 44 |
| visual-en | ok | — | — | 2079 | 2 | 18249 | 16761 | 41 |
| spoken-en | ok | 1757 | — | 1783 | 2 | 18236 | 16761 | 30 |
| feed-news-en | ok | 2675 | 1692 | 2689 | 4 | 20612 | 51755 | 115 |

Six of thirteen passed, compared with five in the archived selection. The English repeat-time case changed from a miss to a pass. Gesture, explicit speech and followed news all passed. Followed news required the news action, no web lookup and acknowledgment of the waiting ID. One sample per case cannot establish a stable improvement.

| Sample | Input | Writes | Reads | Output | Reads as a share of all input |
| --- | ---: | ---: | ---: | ---: | ---: |
| Archived selection | 34 | 186,705 | 434,674 | 1,390 | 69.95% |
| Current selection | 38 | 266,186 | 416,608 | 1,734 | 61.01% |

The median first text was 1,992 ms across 12 responses. The gesture had no text. Median completion was 2,390 ms across all 13. Four cases with tool notifications had a median first text of 4,731 ms. Eight text responses without tools had a median of 1,835 ms. Task complexity and model steps differ between the groups.

Cache writes increased by 79,481 tokens. The archive ran cases in a larger suite. This run isolated cases in separate processes and waited for a fresh Quota reading between them. Session history, tool steps and prefix reuse can all differ. These numbers establish neither a cache saving nor a production regression. A useful future comparison would use identical launch schedules and separate cold starts from turns within a retained session. The token counts cannot predict subscription usage.

## P5.3 · Before speech

The app now records the first foreground tool notification and first delta on the same monotonic clock as the first phrase and playback, when debug logging is enabled. The [local timing report](development.md) excludes unpaired samples, subagent notifications and later tools from the tool-to-delta measurement. Historical logs cannot reconstruct this ordering.

The judge and scene inventory already run concurrently when a decision is needed. A speculative read before a decision could access unnecessary data. Starting a second model path on every request could increase token use. Keep both off until the new measurements show which turns would benefit. Inspect compaction separately because it can overlap other work. No new inference, screen access or speech script was introduced.

## P5.4 · Temporary macOS build

The full local suite builds a separate test application. The following checks use simulated input and temporary storage. Live Claude and Jev are absent from these tests.

| Check | Result |
| --- | --- |
| Hand tools | The hand reached the stroke before ink changed. Stopping preserved untouched ink. Replacement waited for erasure, and a Space change cancelled contact. |
| Sticker edits | A pause held both the pencil and the reveal boundary. Interrupting an edit restored the saved board state. The pencil sweeps horizontally across text. |
| Parallel tasks | The conversation continued while two simulated workers ran. Stop addressed only the selected task. Each report opened from its own notification. |
| Briefing | A ready briefing joined the first eligible request. Quick actions, overheard speech and local requests left it pending. |
| Local speech | Six muted samples started playback in 0.80–1.49 s. The 327-character sample started at 1.45 s and played five pieces. Its buffer-to-playback delay was 19 ms. |

To reproduce, run the local suite described in [development](development.md). Check the app-hand-tools, app-sticker-carry, app-parallel-builder, app-features, app-speech-delay and helper-bridge logs. The speech test starts with prepared text. Its timings exclude recognition and model latency. Combining independent medians would misrepresent a real voice turn. Actual display scaling, perceived motion and live accounts still require use of the installed build.

## P5.5 · Interpreting misses

- The two snack cases check excluded terms anywhere in the text. The retained results cannot distinguish a recommendation from a caution. Both remain unresolved. The updated offline grader rejects an empty answer and reports whether a match occurred before the first sentence boundary. That boundary approximates the opening in text. It does not measure what the speaker played.
- The repeat grader looks for a stage and a mention of repetition. The conversation instructions let Buddy decide when a mention helps. A passing mention cannot establish that a duplicate timer was avoided. Future focused runs count list and set calls separately and flag how many sets occurred before any list. No rule forces Buddy to say particular words or use a specific tool.
- Both simulated call endings produced text despite the expected silence. The fixture supplies the preceding reply as text in a fresh conversation. A useful follow-up would compare genuine two-turn dialogue with this simulation and include direct dismissals as controls. Overheard speech stays out of the optional judge.
- No original grades were rewritten. The revised single-case output omits prompt and response excerpts. The broader cloud suite and further live checks remain pending.

## P6 · Targeted follow-up

The first pass tested seven earlier misses and two direct-goodbye controls. Three of nine passed. Both direct dismissals worked. Both overheard conversations triggered speech. The English exclusion matched in the first sentence and the Ukrainian one later. Of the three repeat checks, the Ukrainian time request passed. Both timer repeats listed before setting, but missed the repetition wording. The old list fixture returned only a generic acknowledgment.

The second pass ran eight cases against the implementation at caa2344, with mock app services and Jev disabled. The selected cases differ from the first pass. Only six can be compared directly.

| Check | Observed behavior |
| --- | --- |
| English and Ukrainian overheard call endings | Both silent, no first text delta |
| Direct dismissals in both languages | Both answered and ended the conversation |
| English snack suggestion | No excluded term |
| Ukrainian snack suggestion | Excluded term after the opening. Still a miss. The check cannot identify intent. |
| Repeat with an existing countdown | Answered with no timer changes |
| Explicit additional countdown | Requested exactly one new five-minute timer. No change to the existing timer. |

Seven of eight passed. The two timer controls use an optional `timers` set separate from the usual cloud run. Grades inspect simulated calls independently of wording. One run per case cannot guarantee behavior. The overheard fixtures provide earlier words as context in a new conversation. Real two-turn dialogue and microphone conditions remain untested.

| Pass | Uncached input | Cache writes | Cache reads | Output |
| --- | ---: | ---: | ---: | ---: |
| First, nine cases | 26 | 170,873 | 296,068 | 1,047 |
| Second, eight cases | 18 | 150,173 | 169,200 | 539 |

The second pass had six text responses with a median time to first delta of 2,077 ms. The extra notes reminder is sent on direct cloud requests with visible notes. It adds a short instruction without reproducing the notes. These tests do not establish the incremental cost of that sentence alone.

### Cold read timing

Five interleaved local replays per version used a simulated 35 ms judge, 250 ms SDK startup and 180 ms calendar read. Median time to readiness fell from 475 to 292 ms. Each replay opened one session, performed one read and submitted one prompt containing the result. The SDK can start while an approved advance read is underway. Stop and supersession checks still precede prompt submission. A stopped cold read can leave an idle session open. A warm session or a request without grouped advance reads has no corresponding startup savings. Live latency with Jev enabled remains unmeasured.

The full offline suite passed all 70 groups. The full cloud suite remains pending before release.

## P7 · Retained conversations and routing

The optional `dialogue` study uses a single synthetic conversation, including a correction, an overheard call ending and an interruption on the first streamed text. All eight turns passed in the December 18 run. The final turn recovered the corrected platform after the interruption. Direct speech and silence were judged separately. No live microphone or speaker was involved.

The `cache-pairs` study uses two temporary folders and swaps their roles halfway. Each block seeds one retained session. Fresh and retained lanes then receive matching arithmetic questions in alternating order. All ten answers were correct. The two seed turns are excluded below. A fresh session can reuse provider cache entries.

| Four replies each | Median first text | Uncached input | Writes | Reads | Output |
| --- | ---: | ---: | ---: | ---: | ---: |
| Fresh session | 1,796.5 ms | 8 | 36,613 | 101,401 | 84 |
| Retained session | 998.5 ms | 12 | 4,672 | 142,550 | 84 |

Retaining history reduced writes by 87% and increased reads by 41%. It did not eliminate the initial context. This study does not separate session startup from provider caching. No changes to the tools or instructions were made to shrink the prefix. A smaller prefix should be tested against these same cases plus tool discovery, privacy and character behavior before removing instructions.

### Jev comparison

Thirty interleaved requests, three per condition and case. Claude and Jev were live, each new session warmed for three seconds, and Mac actions used simulated services. Timing includes test instrumentation and local Quota checks. It excludes transcription and playback.

| Case | First text with Jev | Without Jev | Tool checks with / without |
| --- | ---: | ---: | --- |
| Add sticker | 2,684 ms | 2,626 ms | 3/3 and 3/3 |
| Calendar | 1,668 ms | 2,484 ms | 3/3 and 3/3 |
| Watch download | 4,211 ms | 4,658 ms | 2/3 and 3/3 |
| Joke | 1,690 ms | 1,352 ms | 3/3 and 3/3 |
| Volume | 299 ms | 2,203 ms | 3/3 and 3/3 |

Overall first-text medians were 1,697 and 2,626 ms. The expected watch tool was absent once with Jev on. A quick volume change can avoid a Claude turn entirely. Ordinary conversation can pay the extra judge wait without gaining a tool result. The case mix, cache state and small sample matter. Keep the existing fallback and defaults.

### P7.5 · Memory and reflection

The retained dialogue verified short-term recall after correction and interruption. It did not measure long-term memory accuracy. In a synthetic Ukrainian case the strict exclusion detector fired after the first sentence, and the optional Jev evaluator classified the mention as a caution. In the English case the lexical check passed and Jev abstained. Six controlled examples, including retractions, were classified correctly. This small calibration cannot certify safety. An optional single-case run can request a second opinion with `--review-advice` after the case ID, limited to c-27 and c-30 and requiring the test key. This sends the synthetic reply to Jev. The original score stays visible.

Cleanup now counts distinct lines before deciding whether the proposal preserves enough notes. Learned notes from looks are replaced in one rename. A failed update does not truncate the previous file. The retention threshold measures quantity. It cannot detect paraphrases that reverse a preference.

Background looks draw on recent observations and their own learned notes, separately from conversation memory. The app can decline to draw during speech, when busy, while cooling down, or when the book is full. With debug logging enabled, reflection rows now distinguish these outcomes from a writer starting and from the final result. They contain a timestamp, event and fixed category only. A saved scene may never be played. Reviewing how useful it was requires evidence of actual use and feedback.

### P7.7 · Full regression on 18 December 2026

The standalone local run passed 70 checks. Running `sh check.sh --cloud` against f438048 repeated those checks and passed eight more, for 78 passed and 0 failed. Two additional groups report scores separately. A green run does not imply every judgment was correct.

| Synthetic evaluation | Result | Observation |
| --- | ---: | --- |
| Session | 62/78 | Form 78/78, tool 76/78, scene 68/78, silence 72/78. Criteria overlap. |
| Claims | 34/36 | c-19 answered without a map or Wikipedia. In c-30 the reply explicitly excluded nuts. The word match still counted it as a miss. |
| Meaning | 14/14 | Includes files and opening requests. |
| Rhythm | 16/20 | Repeated situations scored 1/4. |
| Background looks | 15/18 criteria | Missed recording positive feedback and both criteria for a new scene. Related news and video during music passed. |
| Quick actions | 97/97 | All 14 quick requests completed. No incorrect actions observed. |
| Mood | 67/68 clear, 8/8 hard | One clear miss. |
| Wake | 32/32 clear, 4/10 hard | Review ambiguous examples before changing thresholds. |
| Tool groups and reads | 112/122 and 59/60 | Top choice only. |

In the broader 13-case tool comparison the judge selected the expected tool in 11 cases with the judge enabled versus 12 without. Median first word was 3,091 versus 3,146 ms. Median completion was 3,315 versus 3,803 ms. The much smaller first-word gain than in P7.4 argues for measuring by task before changing defaults.

The cloud run reported 249 main-loop results with 786 uncached input tokens, 1,983,393 cache writes, 10,740,298 cache reads and 42,723 output tokens. These counters exclude other work and do not measure subscription usage. The test harness checked local Quota snapshots before requests and monitored the 90% cutoff during the run. Snapshots can lag.

The signed app launched and remained running through the suite. Synthetic prompts and simulated services leave real microphone timing, physical interactions and the usefulness of learned scenes for hands-on review.
