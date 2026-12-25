# Characters

The creature on your screen: its life, the Scenes tab, and making or sharing one. How it is drawn and the folder format, for making a character by hand, are in [character-format.md](character-format.md). How it talks and what it does for you is in [features.md](features.md); the words used are in [glossary.md](glossary.md).

Buddy ships with two characters: the octopus (the default) and the alpaca. You can make your own, or add one a friend shares with you.

## Try a character

Watch the [octopus](demo-octopus.gif) or [alpaca](demo-alpaca.gif) in a longer demo, or see [Buddy with bubbles](buddy-bubbles.gif). To try a scene yourself, ask “Can you blow bubbles?” The character can choose how to perform it.

Choose the [English and Ukrainian voices](configuration.md#voice-голос) separately. In a Ukrainian reply you might see “Компанія Anthropic випустила Claude Opus” and hear “Компанія Антропік випустила Клод Опус”. If the selected voice cannot play, the words stay on screen and Buddy stays silent.

## The character and its life

### Name and personality

- **Its name:** every character is called Buddy (Жучок) to begin with. Give it your own name in Settings, in each language.
  - The wake phrase and its instructions follow the name.
  - A name given in one language is used in the other until you give one there.
  - Each character keeps its own name and voices.
- **What its body can do:** asked for a new scene that takes parts it doesn't have, such as two hands to play a guitar, a character says so instead of drawing it. Buddy judges this from the `body` line in `character.md`, so name there what it holds things with. There is no list of forbidden scenes.
- **Changing characters** starts a new conversation, so the new one doesn't take the last one's words for its own. What Buddy remembers about you, your instructions, stickers, timers and waiting news are shared by all of them. The conversation that ends is first read once more for what it taught Buddy about you ([notes about you](privacy.md#notes-about-you)); one in which something private was read isn't.
- **Personality.** Under **Settings → Character → Personality**, describe how your character speaks and behaves in up to 500 characters. **Reset personality** keeps its name and voice. The shared instructions and outfit descriptions stay outside the editor.
- **The octopus** is dry-witted, warm underneath, now and then put out (shaken, the same question three times, 3 a.m., a flat battery), and grumbles in one aside and helps anyway. He or she follows the chosen voice.
- **Its own lines:** what the app says by itself (a timer ending, catch me, an update) is the app's plain line; everything in the character's own words comes from the conversation or a look around.

### Its body

- **It directs its own body:** each reply starts with a hidden line, the stage line, that names one of its scenes (or a new one to draw) and its face. Every scene it has is in its instructions, with what it shows and when it fits.
- **Wordless replies.** Claude can decide that a nod, a wink or another expression is enough. You can also ask for a gesture without words. The reply uses a character scene or face that Buddy can show immediately. If movement is disabled or the scene is unavailable, the bubble shows Claude’s short text alternative without speaking. Click Buddy to dismiss a gesture. Words meant for somebody else still get no response.
- **Faces:** eyes (happy, wide, a wink, sad, squinting and more), a mouth, and a small sign above its head. None for sad or serious things; listening, asking and errors keep their own expression.
- **Idle:** between conversations it drifts among the scenes its last look around chose (with none chosen, it stands still). The look gives each scene how long it goes on; a scene goes round until that is over, then rests as long as the look chose and another comes. A scene may have an entry and an exit (sitting down, getting up), played once however long it goes on. Its last choice is kept across restarts.
- **Pastimes:** every scene of the character the app doesn't call by name; the script says what it shows, how long it is and when it fits.
  - The octopus ships with chasing a butterfly, sitting, exercising, coffee, tea with a biscuit, juggling, fishing, a paper plane, reading a book, blowing bubbles, knitting, a block tower, drawing, a kite, a yo-yo, jumping rope and gardening.
  - Some fit a time or the weather: stargazing at night, a snowman when it is cold, a sand castle when it is hot, puddles in the rain, polishing its sunglasses when it wears them.
  - For a warning it marks urgent, it jumps and waves under a flashing "!".
- **Stroked and shaken:** stroke it with the pointer and it is pleased; shake it while dragging and it gets dizzy. Either is told to the conversation, which answers or stays silent, and to its next look around.

### Looking around by itself

A look around is a short glance its own session takes at what is going on, and its choice of what to do next.

- **What brings one:** every change around the Mac. Sound starting, stopping or coming from another app, a call, your focus timer, another Claude Code session finishing, quiet hours, the charger, the weather, a holiday, macOS's battery, heat and memory warnings, low power mode, you speaking, stroking or shaking it, the screen unlocked, waking, a meeting within the hour, a card waiting, and the time its last look chose.
- **Who looks:** a session of its own (Sonnet at low effort, no tools, nothing on disk, never in the conversation).
- **What it is told:** what changed and what is around, as facts and numbers; how often such things usually come for you; and its last few exchanges with you (from a conversation in which nothing private was read).
- **What it chooses:** a gesture; how its body carries on until its next look (up to eight scenes that fit the moment, played in a random order, how long each goes on, and the rest between them); its face; what to wear; when to look again; and, rarely, words to say.
- **When it holds back:** in quiet hours, a call or focus no words or gestures come. Words never cover what you have open: they wait, and reach the conversation with your next request.
- **What it learns:** how you take it, in its own sentences: what you welcome it does more, what you don't, less or never. **Settings → Memory** shows it.
- **Why it did something:** what its looks around did, and why, goes to the conversation with your next request, so "why did you dance?" has an answer.

### What it wears

- **Your choice.** Ask Buddy to put something on or take it off. Claude interprets your request in the conversation. The app checks that the quoted request came from your current turn. A requested outfit survives restarts and takes priority over Buddy's own choices for a holiday or the weather. Taking everything off keeps it off for the rest of the day.
- **Holidays.** Buddy may dress itself for a holiday listed today on a calendar you selected under **Holidays**. Holiday clothing expires when the day ends or Buddy can no longer verify the holiday.
- **The weather.** With the weather switched on, Buddy may take its umbrella, hat or sunglasses, and takes them off when the weather changes. It decides at its looks around, from what it already has. It has nothing new made for the weather.
- **New costumes.** The cloud writer draws a body colour and one small piece, and the critic reviews it. Automatic generation uses the daily allowance. A late result can stay in **Settings → Character** without being worn. **Remove** takes an item off and deletes it. Upgrading keeps your saved items, but Buddy cannot restore an old outfit whose source was never recorded.

### Moving about the desktop

- It goes to a window, a screen or a sticker, hides behind a window's or the screen's edge, or peeks out more, walking there in a second at most.
- It knows the screens, which apps' windows are open and roughly where, and where its own things are; never window titles or contents, and an app under **Apps it never sees or hears** is not named.
- While it hides its cloud is away and only its voice is heard. Esc or calling it brings it out.
- Once it has looked at the desktop or moved by a window, the conversation counts as [private](privacy.md#private-conversation).

## New scenes, and how it learns

Buddy can use up to two examples from its library, including older scenes that match your request. A script that fails, or a hand that misses what it holds, goes back at most twice with its misses through the whole scene (up to three grips). When the critic spots a problem, the artist gets the rejected animation frames and feedback for one repair. These images come from the animation renderer. They contain no desktop capture. The repaired scene must pass review before playback.

The critic gets up to six frames and, for a single animation, up to four comparisons of visible patches of colour. This helps it see a small shift beside a much larger movement. The comparisons are clues. Two patches can share a colour and size yet belong to different objects. Buddy still chooses its own gestures, style and staging. Costume checks across different activities skip the comparisons.

Try “Do the previous one again.” For two minutes, Buddy can include the names of up to two recent performances in follow-up requests for that character. Private and overheard turns omit this hint. Starting a new conversation clears it.

When learning from removals, Buddy considers up to 24 verdicts and includes up to three scripts. If you assigned a scene to an occasion and it has played, it can occupy one of those three slots as a working example. Playback frequency alone does not count as approval.

When preparing a scene, Buddy can find examples by name, description or the occasions the creator associated with them. For example, a confetti animation might be useful for a successful deployment. The model decides whether to use the example. Optional background work waits while a requested scene is pending, the Mac is seriously overheating, memory pressure is critical or the battery reaches its final warning.

- **Asked to act something out** ("juggle", "play a guitar", «зроби сальто»): it picks a scene that fits, or asks for a new one.
  - A separate session with no tools (the builder's model) writes the scene. Nothing waits for it: the reply is spoken at once.
  - Try “Do the rope jump again, this time with a blue rope.” Buddy can replay a saved scene, adapt it or start fresh. For a variation the writer can use a complete saved script from this character (up to 6,000 UTF-16 code units). If unavailable, it writes from the description. A variation goes through rendering and visual review and gets its own entry. It leaves the source in place, even when making room in a full book.
  - Buddy can choose a face or a brief built-in gesture while the writer works. It can also wait quietly. The gesture uses no extra model call. A scene you asked to see plays when ready. A new scene the reply chose by itself plays only if ready while it still answers, else it is kept for another time.
  - Cloud only; it counts towards your usage. What needs scenery, vehicles or other characters it declines in one witty sentence.
- **A critic before you see it:** Opus checks six frames for the requested action, including whether Buddy actually holds and uses the prop. Buddy tries to include distinct poses and sudden changes. A brief problem between samples can still slip through. The critic can also flag a missing or cropped mascot, a frozen image, unwanted clothing or a violation of your limits. A stopped scene goes back to the writer once. It can fix just the affected part, rewrite the whole scene or decline. Buddy renders and checks the complete result again before showing it. If review fails or exceeds 25 seconds, Buddy holds up to four drafts in memory for review on a matching request. Costume reviews include moving poses.
- **Replaying saved scenes.** Buddy checks the character, outfit, script, inputs, finished frames, style limits and critic settings against a previous approval. A match skips the model call. Older scenes and changed versions can take an extra cloud review, including on first use after the upgrade. If review is unavailable or fails, the scene stays saved and the film stays hidden. A background request must fit the daily allowance.
- **Taking one out:** every scene it makes stays. Say you don't like it (or let it judge from how you react) and the conversation takes it out with its reason. It then rewrites its drawing notes ("when an action needs my eye, the tool goes at my eye"), which the writer reads before the next scene.
- **Your style and limits:** a file of style notes in the data folder (up to 3,000 characters; Settings has no box for it; its name is in [configuration.md](configuration.md#where-things-are-kept)): how scenes should look and what they must never show ("pastel colours; no food; nothing with text"). A rule said aloud ("no scenes with food") is added there after a click on a card that shows the wording.
- **New scenes by itself:** it draws a new scene only for a reason (something it keeps lacking a scene for, or a moment worth marking), never at random, and never announces it. It keeps 60 made scenes; when full, a new one lets one of its own go (one no moment uses).
- **Moments:** a scene it made can be given to a goodbye, a celebration or a timer ending ("use the ski run for goodbyes"). One in use can't be taken out. "What can you do?" lists its activities and scenes.
- **Every character** nods "yes" and shakes its head "no" (required scenes, never removable). The alpaca has no arms (it nods, bows its neck, carries things in its mouth), wears its own hat, sunglasses, umbrella and signs, and has no pastimes.

<a id="the-scenes-tab"></a>
## Scenes and clothes

Three folded lists in **Settings → Character**:

| Section | What it shows |
|---|---|
| Built-in scenes | Every scene of the chosen character that its moods don't need (its pastimes), with what it shows and when it fits. **Remove** stops it playing it and keeps it off the list the conversation and its looks around pick from; **Put back** undoes that. The urgent-warning scene, which the app shows by name, can't be removed. Scenes its moods need aren't listed |
| Scenes it made | Each scene it made up itself (kept in its sketchbook) with what it shows, when it fits and which moment uses it; **Forget** removes one no moment uses |
| Clothes it made | Each costume made for the chosen character; **Remove** takes it off and deletes it |

## Making a character

On Builder’s design page, **Try your own sketch** accepts a cropped PNG or JPEG up to 8 MB. Use a transparent background if you can. Compare the pixel draft on light and dark backgrounds. The page processes your image locally. Copy the blocks into your Builder request to share the draft. Tell Builder which details to restore before animating it.

A new one is made with the builder ("make a character: a snake"), in six sittings with you:

1. Your own design, or a page of 20 proposed designs to choose from.
2. A couple of rounds of small changes.
3. Every scene it must have playing as GIFs on one page to agree.
4. A couple of rounds on those.
5. A talk about who it is (names, temper, what it wears), written as its character text for you to approve.
6. It is checked and installed into the data folder, appears in **Settings → Character**, and you choose it there.

To make or check one by hand, see [character-format.md](character-format.md).

## Sharing and adding a character

- **To share one**, choose it in **Settings → Character** and click **Share character…**. Save the ZIP. Finder selects the file for you to send yourself. Buddy never uploads it.
- The ZIP contains the pack ID, a fresh manifest, artwork and scene scripts, built-in outfits and pack licenses. The original scripts, filenames and licenses are visible to recipients, so check anything personal you wrote directly in them. A built-in character gets a new ID so it can sit alongside the original.
- For the original personality, check **Include the original names, body and personality** in the save dialog. This includes the creator’s description, including companions and clothing. Review it if you wrote personal details in the pack itself. Leave the box clear to share just the art and animations with Buddy’s default personality.
- Notes, settings, voice selections, personal changes to temperament, personal costumes and your generated scene library stay behind. **Keep profile backups private.** They are for recovery and contain personal data.
- **If you received a ZIP**, double-click it in Finder to get the `.buddy` folder.
- **To add one shared with you:** drop its folder on the mascot. A card shows what it is (every scene is drawn first in the shut-away player), and it is copied in only when you click **Add**. **Attach as files** on that card gives it to the conversation as a plain folder instead.
- Only share a character you have the right to share.

[All guides](README.md) · [Back to Buddy](../README.md)
