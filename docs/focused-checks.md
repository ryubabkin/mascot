# Focused Buddy checks

## Release context

Simulate an upgrade across two versions. Check that ordinary requests include the installed changes, exclude unreleased and older entries, and cause no automatic announcement. Check that a busy desktop preserves the notes and the next turn reuses conversation history. If Buddy mentions the update, try a follow-up in your own words and then ask about your followed channels. Judge relevance and accuracy without requiring particular wording.

## 20 December 2026 · Interaction and scene checks

The whiteboard test routes a synthetic tool request through the app's dispatcher and movement code on an artificial display. It samples pencil contact, checks the order and number of completion replies and reads back the visible state for a follow-up. The physical hand test also covers cancellation and a moved target. These tests use simulated inputs and cannot grade the wording of a spoken reply.

Run `node tools/scene-benchmark.mjs --complex-cloud` only for a paid four-request experiment. It uses synthetic briefs, independent sessions, the configured Sonnet writer and the normal visual critic. Each row below is one trial with possible repair. The results describe these examples only.

| Brief | Octopus | Alpaca |
|---|---|---|
| Toss, catch and hold a ball | Accepted in 18.62 s | Accepted in 31.74 s |
| Two bubbles drifting apart, one pops | Held after two rejected reviews in 74.98 s | Accepted in 35.05 s |

The rejection kept the animation off screen. Its cause needs separate visual investigation. The coverage check (`node tools/scene-benchmark.mjs --coverage`) retained previous evidence across 75 shipped scenes. Eleven had more distinct pictures than the original sampling method. A repeated 320-colour synthetic GIF took 12–13 ms before palette caching and 2.5–3.1 ms after in two local median comparisons at scale six. Output matched byte for byte. Ordinary small palettes may benefit less.

Run `node tools/voice-contour.mjs --local` with the installed Ukrainian Supertonic F1 model to synthesize six lines twice in memory. The script compares pitch near the end of each utterance with earlier voiced samples in the final 640 ms. A null result means too few voiced samples. For the matched statement and question, ratios were 0.90 and 1.03 in the first run, 0.97 and 1.37 in the second. This cannot establish naturalness, word stress or name accuracy. The offline suite tests the measurement on synthetic tones without a voice model.

## Follow-ups and background work

19 December 2026 · P6.3–P6.7

Three matched pairs with a simulated 40 ms judge, 250 ms character catalogue and 180 ms calendar read reached the simulated SDK prompt in a median 436 ms before and 253 ms after overlapping the approved read with remaining setup. This deliberately slow catalogue isolates the opportunity. A warm catalogue can save little or nothing. This measures prompt submission only.

Three real Jev decisions with the same synthetic question and simulated app returned in 313, 235 and 183 ms. All three routed the requested calendar read. The latter two overlapped catalogue preparation. The SDK received the simulated result once on each turn. An unavailable judge leaves the conversation in charge. The test used no actual calendar or user request.

In a two-turn, tool-free Claude probe the first description of a box, arrow and cross left their order ambiguous. The answer incorrectly named the box. With the newest mark explicitly first, Claude identified the cross and distinguished a pending scene from its later playback. This probe used invented status updates.

A synthetic Claude cleanup combined two wordings of a travel preference, dropped an expired plan and retained a future one. A new session retrieved only the future destination. Local and cloud note visibility and the unchanged storage file were checked separately. This small study cannot establish general recall accuracy.

The five-second idle probes measure individual processes with synthetic inputs. Installed Buddy, its model processes, audio, desktop rendering and long-interval jobs were outside this measurement. CPU is percent of one core. Resident memory includes shared pages. These samples are diagnostics, not performance targets.

| Process | CPU | Resident memory | Interrupt wakeups | Model prompts |
|---|---:|---:|---:|---:|
| Native test app, 19 heartbeat ticks | 0.22% | 22.2 MiB | 20 | 0 |
| Node helper, one simulated SDK session | 0.004% | 86.3 MiB | Unmeasured | 0 |

The creator tests include missing travel poses, a moving pencil grip, an unresponsive expression and an accessory that fails only during leftward movement. Both shipped characters passed movement and expression probes and rendered their four accessories at rest and during travel. A character may express emotion with any body plan. See [the format](character-format.md).

## Scene writing and review trial

19 December 2026 · P6.1 and P6.2

Three requests ran once per writer setting in rotating order, each in a fresh session with the same creative guide and Opus visual critic. The two models were the configured Sonnet 5.5 and Opus 5.5. The third setting requested low effort from Sonnet for writing only. This baseline preceded the duplicate-frame change. Times include rendering, review and any repair, excluding conversation and speech.

| Writer | Guitar and bow | Turning rope | Rising bubble | Median total | Approved | Writer output tokens across three attempts |
|---|---:|---:|---:|---:|---:|---:|
| Sonnet | 30.25 s | 22.26 s | 56.98 s | 30.25 s | 3/3 | 10,952 |
| Opus | 51.43 s | 61.42 s blocked | 29.00 s | 51.43 s | 2/3 | 13,205 |
| Sonnet with low effort requested | 11.77 s | 23.62 s | 43.93 s | 23.62 s | 3/3 | 7,806 |

The lower-effort run used 29% fewer writer output tokens in total and its median elapsed time was 22% shorter. It needed one repair compared with two for each other setting. First-draft median writing times were closer at 17.14 s for lower effort and 18.08 s for ordinary Sonnet. The ordinary Sonnet guitar was easier to read in the longer contact sheet. These are single observations affected by cache state, variable generation and review. They establish neither a reliable speedup nor equal visual quality. Production kept the chosen model, effort and guide until 25 December (see “Scenes that ran out of time”). See [how to repeat the experiment](development.md#scene-timing).

Across the eight approved films, reconstructing the six-frame picture locally took a median 8.33 ms. Review took 2.13–11.78 s per attempt including retries. Making the picture smaller would discard visual information for uncertain savings. The critic, image resolution and number of samples stay the same.

With the revised selector, 12 of 75 shipped scenes gained a distinct image and none lost one. The offline check compared rendered pixels at review resolution, endpoints, transitions, ordering and whether each receipt needed to change. In a controlled hand-contact test, a red flag moved four grid units away from the hand only at frame index 40. The old six samples were identical for the correct and damaged films. The revised selector replaced a duplicate with the slipped flag. The live critic approved the intact gesture and blocked the damaged one. Other short errors can still fall between samples.

## 25 December 2026 · Scenes that ran out of time

New scenes failed in all 7 attempts on 1.7.9: first drafts used 7,400 to 10,300 output tokens for a script of about 700, mostly planning, and passed the 90 seconds. On three synthetic requests (guitar, hammer, flower; two trials each) low effort alone gave 5 of 6, the unchanged writer 4 of 6, and the simpler example scenes of 1.7.3 alone 2 of 6. With low effort, all contact misses reported at once and a second script repair, 15 of 18 octopus scenes over six requests passed the visual critic, most in 24 to 58 seconds. A script that fails after a corrected picture may now be mended too; with that, 9 of 14 of the hardest requests passed (alpaca drum 4 of 4, alpaca guitar 1 of 4, octopus guitar 3 of 4, octopus hammer 1 of 2). The alpaca plays a guitar with its nose: 3 of 6 on 1.7.9, 1 of 10 at low effort, 2 of 4 at medium, where two of four octopus scenes ran out of time. These are few trials, affected by variable generation and review.

## 19 December 2026 · Scene repair

Two controlled probes supplied damaged drafts to the repair path with the same live writer and visual critic. The bubble script had a misspelled drawing call. The guitar had a floating shape. These tests started with a supplied draft, so their times exclude initial generation.

| Probe | Full rewrite | Local edit | Result after review |
|---|---:|---:|---|
| Soap bubble | 9.58 s | 1.38 s | All 105 frames matched the original approved scene |
| Guitar | 11.91 s | 1.72 s | Both methods removed the floating oval and returned identical scripts |

Times cover corrective writing only. A separate six-brief trial across two characters asked for more compact first drafts. Median first writing moved from 20.05 s to 19.51 s, and one of the compact drafts remained blocked after correction. The original guide was retained. These single runs per brief do not establish a general speedup. See [scene timing](development.md#scene-timing) for the correction format and safeguards.

## 19 December 2026 · Routing, memory and scene review after 1.6.9

These live probes used synthetic requests, simulated app tools and isolated working folders. They measure the providers and the helper. They exclude desktop and speech playback latency. See [how to interpret the evaluations](development.md#interpreting-the-focused-evaluations).

| Check | Observation |
|---|---|
| Repeat handling | Both clock answers were correct. Both timer requests checked the empty list and created one five-minute timer. None of the four mentioned repetition. The separate timer controls passed 6/6, including the two cases where a matching timer must survive without duplication. |
| Jev | Ten English tasks ran twice per setting with alternating order. Expected routing was met in 20/20 with Jev and 18/20 without. Both off misses showed a card without consulting the scene list. Median completion was 2.177 s with Jev and 2.191 s without. Jev won 11 pairs, with median paired savings of 407 ms. |
| Claude usage | The benchmark averaged 14,313 weighted units with Jev and 16,464 without. This counts cache reads at one tenth and excludes the judge's own usage. Median read completion improved from 2.30 s to 1.76 s. Routine map and sticker actions slowed from 2.05 s to 2.65 s. |
| Cache | Eight matched short questions excluded four seed turns. Median first text fell from 1.507 s in fresh conversations to 0.985 s in retained ones. New input fell from 74,272 to 9,388 tokens, but input including cache reads rose from 279,159 to 297,620. Long unrelated histories need separate testing. |
| Memory | Synthetic recall, cleanup, deletion and remembered constraints passed. A missing stage line in the first background run incorrectly received two points for inaction. The corrected grader counts an incomplete decision as zero for all its measures. A new run completed all ten decisions and met 16/18 measures. Both misses concerned whether to repeat a welcomed scene and remember that reaction. |
| Scene review | Four scene requests took 20.83–39.74 s. Two first drafts passed and two needed one correction each. All four passed final review. First writing took 16.76–18.90 s, and local rendering took 50–118 ms per job. The separate guitar run confirmed that the new counters retained both the rejection and subsequent approval. |

The small sample supports preserving user control over Jev, retaining relevant conversation context and keeping the critic before display. It does not establish a typical rejection rate or justify requiring a specific reaction.

## 19 December 2026 · Follow-ups, actions and memory (P5, 1.6.6)

The combined pass reported **80 groups passed, 0 failed** before the final wording changes. The scored sets also report misses that do not fail a group. This pass used Claude on synthetic inputs and the local timer simulator. It did not operate real timers or a microphone.

| Check | Evidence |
|---|---|
| Endings and addressees | The full set scored 78/78 for both ending and silence. After refining the guidance on sensitive subjects, the selected wording scored 24/25 on ending, 23/25 on silence and 22/25 overall in the focused conversation run. Both direct dismissals were acknowledged. All eight unrelated utterances stayed silent. One compliment and “ciao” went unanswered. The remaining miss was a sitting scene for fatigue. |
| Timers | Each language has three situations. A matching timer was left running, an explicit second timer was set once, and a timer requested with none active was set once. All six passed in the combined and final targeted runs. An intermediate variant nodded without answering two repeats. The retained guidance asks for the actual state in words. |
| Timer diagnostics | The two older rhythm cases with two tool calls had one list and one set each. No duplicate timer was created. The final targeted rhythm check scored 1/4 for the expected vocabulary. Its mention test is separate from action correctness. |
| Scene choice | 73/78 scene matches in the full run. The full session score was 70/78 with the shipped nod recognised and 61/78 using the historical category mapping on the same replies. This is a scoring difference. The transcript fixture also changed. Both changes limit comparisons with older totals. After a gesture-only response to grief, the revised body guidance yielded words on all four sensitive-news probes. |
| Personal memory | A tool-free model produced a summary from synthetic facts. The test passed the result through the normal notes writer, then used fresh model sessions. A bicycle name was recalled, the preferred carriage and recurring joke survived cleanup, and the name was unknown after deletion while the joke remained. |
| Other sets | Claims 35/36, meaning 14/14, rhythm 15/20. The Ukrainian recommendation included an exclusion in a caution. The open-ended tests remain variable. |

The focused trials also included alternative microphone instructions. One acknowledged a phone farewell meant for someone else, and another ignored more direct closings. The chosen policy favours silence when the addressee is unclear. There is no phrase list, timer suppression rule or second inference in the normal request path.

For token measurements, count the helper’s `input` once. It already includes cache creation. Report `cached` separately. Count background `spent` events without adding the matching `look` diagnostic again. The unchanged-status marker saved 23 characters each time it was omitted. Billing and subscription use cannot be derived from this character count.

## 19 December 2026 · Personal memory (1.6.6)

The [offline memory suite](../bridge/test/test-memory.mjs) exercises deletion during compaction, a late paraphrase, a stale restart file, explicit saves under capacity pressure, cleanup previews, and re-learning locally. The Mac test also checks that a failed deletion leaves the chat intact. The [live restart test](../bridge/test/test-reliability.mjs) confirmed ordinary recall of a synthetic code word and loss of recall after deleting its note and restoring the old session pointer.

The [model probes](../bridge/test/test-memory-cloud.mjs) used synthetic facts. Both summary and cleanup kept an explicit request, the preference in a mixed entry and a recurring joke. They dropped service state, instructions and a one-off scene. The summary probe supplies the real instructions directly to a tool-free model. The offline suite separately exercises the hook.

In three English/Ukrainian pairs of open-ended recommendation trials, detailed standing guidance alone passed the strict exclusion check in 1 of 6 replies. The shorter request cue plus that guidance passed 4 of 6. The check flags even a rejected option or a caution. Both languages passed in the final broader run. These small trials do not establish reliable enforcement. The cue fell from 176 to 88 characters per eligible turn, with 209 additional characters in the stable prompt. No extra inference step runs in normal conversation.

The last cloud run scored 36/36 claims, 14/14 meaning, 66/78 session and 18/20 rhythm. Remaining misses include scene choice, dismissals and timer acknowledgements. All nine required cloud groups passed. An offline prompt assertion in that combined run still expected the previous text. The corrected test checks both selection and privacy.

## 19 December 2026 · Version follow-up (1.6.6)

Two isolated conversations used sample release notes and a simulated app. Claude called `whats_new` for “Що нового?” with Jev off and “What’s new?” with Jev on. These probes cover the helper with invitation context supplied. They do not test microphone recognition or a newly installed app. The offline tests also check expiry and one-time use. Removing the invitation context made the regression tests fail.

## 18 December 2026 · Measurements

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

## P8 · Conversation, routing and voice timing

### What the scores measure

In the P7 session run, 7 of the 16 misses were solely a scene mismatch. Examples included a wave on departure, a yawn at bedtime and a nod that the historical evaluator cannot match. Three more scene mismatches occurred alongside silence. Preserve the old grades for comparisons and review the scene-only list separately. A scene-only miss can still be a poor choice. The scorer does not decide that question.

A single nine-turn retained dialogue with live Claude and simulated Mac services passed all nine checks, including ignoring a phone goodbye, following up, correcting a platform number, stopping during output, recalling the correction and ending on a direct closing turn. The larger session benchmark supplies prior words as text inside a synthetic transcript, so it tests a different context. The assistant still chooses when to speak, gesture and end.

### Which events can wake Buddy

The full wake benchmark mixes screenshots, selections and events while attending. The idle selection path matches 17 of its 42 cases by event type and attention state. Of those, five are labelled hard. In P7 the judge declined two ambiguous reading selections and would have accepted a selection during a call. The app checks calls separately. The judge never saw the fixture's activity label. Lowering its threshold would encourage more interruptions.

The new callback rechecks the app name, last observed selection size, time limit, permissions, microphone state and interruption rules. It never requests the selection contents again. An equal-length replacement in the same app between polls can still be indistinguishable. Mutation tests removed the foreground check and the quiet tail separately in an isolated build. The relevant tests failed as expected.

### Jev routing

On the same 122 synthetic requests the existing descriptions scored 112 correct top choices in P7. At the existing confidence cutoff they preloaded 30 of 37 needed groups and 1 unnecessary group. Clarifying downloads and laptop symptoms gave 115 correct, 34 needed loads and 2 unnecessary ones. A broader revision gave 113 correct, 35 needed loads and 5 unnecessary ones. We kept the narrower change. No extra classifier call, threshold change or dependency on Jev. The trials reused examples during tuning and cannot estimate performance on unseen requests.

### Voice timing

Before P8, 65 paired playback samples from the local 18 December debug log had median submission-to-playback of 5,926 ms, first phrase at 5,170 ms and phrase-to-playback of 616 ms. These are separate medians. The larger delay was before speech synthesis. The sample mixes tasks and excludes the pause and recognition before submission. In the P8 muted test with local synthesis, a 142-character sample started in 0.87 s and a 327-character sample in 1.44 s.

A simulated voice endpoint verified that the quiet tail survives submission. A synthetic log replay combined a 1,300 ms interval with 6,700 ms playback to give 8,000 ms and excluded unrelated requests. See the [development guide](development.md) for local measurement. A real voice-turn distribution requires ordinary use with debug logging enabled.

A separate temporary test build took a locally synthesized English question about Peru, ran the voice detector and local Whisper, and sent the recognized question to a warm Claude session with synthetic settings, no Jev and mock Mac services. The reply correctly identified Lima. The input used prerecorded synthetic samples with a quiet tail, a simulated first transcript and a simulated polling instant. The harness forwarded text and completion to the app for local muted playback. No microphone was opened.

| One trial | Elapsed |
| --- | ---: |
| Last detected voice to submission, including 693 ms in Whisper | 1,992 ms |
| Submission to first text | 1,509 ms |
| Text to phrase | 22 ms |
| Phrase to buffer | 549 ms |
| Buffer to playback | 30 ms |
| Total | 4,102 ms |

An immediate simulated answer to the same voice input took 2,944 ms overall. Output wording and synthesis differed. These are individual software measurements, including harness overhead. They exclude the microphone, acoustic output and the delay of real speech recognition callbacks. Investigate endpoint detection and transcription overlap with short, hesitant and bilingual speech before reducing any pause threshold.

### Regression follow-up

The first combined run passed 78 groups and failed one. In cloud-tools, Buddy acknowledged a completed sticker without updating it. The board tool now clarifies that a reported change to an identified sticker needs to be applied before confirmation. All three live sticker tests require the numbered card in the resolved lane of a temporary board and still require the tool call. No production phrase matching was added.

The first prompt revision reduced silence errors from six to one but increased ending errors from four to nine. We removed the explicit ending suggestion from gesture guidance. The first reflection trial missed positive feedback and the missing scene. We clarified that a reason for a single look is separate from its durable notes, and that a recurring gap can justify preparing a scene between tasks. In a focused rerun, positive feedback scored 3/3 and the gap 0/2. The gap fixture contains an earlier observation alone, with no new mention of the subject. Deferral remains a valid choice.

### Results and limits

The standalone suite passed 71 checks. The combined rerun passed 79 with zero required failures, including all three persisted board updates. Its 249 reported main-loop results recorded 776 uncached input tokens, 1,953,265 cache writes, 10,635,892 cache reads and 42,088 output tokens. These figures cover only that combined run. The combined run preceded the last two request hints in the bridge, for which the affected sets were run separately.

| Synthetic check | P7 | P8 combined | P8 targeted follow-up |
| --- | ---: | ---: | ---: |
| Session | 62/78 | 63/78 | 65/78 |
| Silence decision | 72/78 | 76/78 | 76/78 |
| Ending | 74/78 | 75/78 | 76/78 |
| Scene | 68/78 | 69/78 | 71/78 |
| Tool in session | 76/78 | 76/78 | 74/78 |
| Claims | 34/36 | 33/36 | 35/36 |
| Meaning | 14/14 | 14/14 | — |
| Rhythm | 16/20 | 18/20 | — |
| Background looks | 15/18 | 17/18 | — |
| Quick actions | 97/97 | 97/97 | — |
| Tool groups | 112/122 | 115/122 | — |
| Prefetch selection | 59/60 | 59/60 | — |

The combined run proposed a fitting missing scene and missed recording positive feedback. Wake remained 32/32 clear and 4/10 hard. Mood scored 67/68 clear and 8/8 hard. With Jev enabled and disabled, tool choice scored 12/13 in both conditions. Median first word was 2,472 vs 2,865 ms and median completion was 3,330 vs 2,908 ms. A faster start need not mean a faster finish.

The combined run responded to two synthetic phone-call endings. The revised addressee hint left both silent in the session rerun and all six additional English and Ukrainian phone trials. All six paired direct closings ended the interaction, with four strict scene misses. The full session rerun still ignored two short direct dismissals. Seven misses were scene-only. The retained dialogue again passed 9/9.

A synthetic recommendation in the combined run suggested an excluded ingredient before retracting it. A first reminder about streaming still allowed an unsuitable opening in a repeat. Moving the check before the stage line and scoping it to recommendations gave 35/36 on the full claims set. The strict exclusion detector flagged four of six additional replies, three Ukrainian and one English. None matched in the opening sentence except an awkward English exclusion using “peanut-free almond-free”. Some logged previews truncate the later text. A word match alone does not establish whether an ingredient was recommended. This remains a model instruction and cannot guarantee compliance with a dietary restriction. No extra review call runs on user speech.

These samples overlap with development examples and model outputs vary. The targeted columns describe separate runs, with the final memory hint exercised by the claims suite. Dashboard timings from user activity are separate from the synthetic evaluation. Physical use with a real speaker, microphone, call and foreground-app switches still needs hands-on evaluation.

[All guides](README.md) · [Back to Buddy](../README.md)

## 1.6.13 profile and film checks

Run `sh check.sh` for the storage, character and helper checks. The app storage test interrupts a migration, repeats it, restores a character, memory, preferences and a whole profile, then tries a damaged export. It also checks lossless packet round trips, corrupted compressed data and eviction. The player test changes an input after a cache hit. The helper storage check verifies paths and local-only memory when the origin index is missing.

On the development Mac, seven Octopus idle trials measured a median 45.4 ms to render and 0.38 ms to verify unchanged inputs in the player. These times exclude IPC and frame display. Over 21 Alpaca idle trials, saving JSON synchronously took a median 7.02 ms. Enqueuing the original validated packet took 0.016 ms, with 1.60 ms to completion including background compression and writing. The 266,185-byte JSON sample produced a 1,364-byte compressed packet. Repeated idle poses compress especially well. These are example measurements, not general latency guarantees.
