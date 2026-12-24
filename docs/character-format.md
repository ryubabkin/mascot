# Character format

For people making or checking a character by hand: how it is drawn, the folder format and the `sketch.mjs` commands. The character's life, the Scenes tab and the guided way to make one are in [characters.md](characters.md).

## How it is drawn

The app has no drawing of the mascot in it. Everything it shows comes from small scripts, run in a locked-down process (the player) that sends back plain frames (a film) for the app to check and play.

| Part | What it is | Where |
|---|---|---|
| Character script | One creature's drawing, with gestures of its own (the octopus has arms that hold; the alpaca carries things in its mouth), a manual for whoever animates it, and named points where things meet it | `character.js` in its folder |
| Character text | Names, body, voices and behaviour | `character.md` in its folder. The local override can supply a single-line `temperament` field that replaces only the `- **Temperament:**` line or adds one to a free-form pack. Earlier body text overrides are retained. |
| Scene script | A small function of time that poses the creature and draws the things around it, and says what it shows, how long it is and when it fits. 47 for the octopus, 26 for the alpaca | `scenes/` in its folder |
| Worn thing | A hat, sunglasses, an umbrella or a sign drawn at one of the creature's points (head, eyes, hand), over every scene; one thing a spot. A costume may also set the body's colour | `worn/` in its folder; costumes in `Personal/Library/<character>/Costumes/` in the data folder |
| Sketchbook | Per character: the scenes it made up, those taken out with the reason, its drawing notes | `Personal/Library/<character>/Scenes.json` in the data folder |

- **The stage line:** each reply's hidden first line names the scene to play, the face, whether the conversation is over, and whether a slow answer stays on screen. The model writes it; the app plays it.
- **Moods** are the scenes the app calls by name (idle, listening, thinking, talking and so on): every character must have all of them, as listed in `assistant/scripts/required.json`. `urgent` is the one shown for an urgent warning.
- **The character text** (`character.md`) starts with a short header (names, creature, body, voices), then the temper, manner and appearance in plain words. Settings edits a copy in `Personal/Library/<id>/Preferences.md` in the data folder, which wins.
- **Looks around** learn how you take them in `looks.md` in the data folder; your style notes for scenes are `art-style.md` there.

How the player and films work is in [development.md](development.md#the-player-and-films). The contract for a character is `assistant/scripts/CHARACTER.md`; an example is `assistant/scripts/examples/snake/`.

## Required movement

Every character needs both of these actions. A snake can slither and a bird can flap.

- In `running.js`, animate travel in place. Show leftward travel for `given.dir === -1` and rightward travel for `1`. Buddy moves the window and can carry an object on either side.
- In `penning.js`, start with the pencil touching the page and no ink. Set `scene.penTip` to the centre of a visible rectangle or oval at most one grid cell across and one high. Keep the grip and nib fixed. In `character.draw`, show two phases of movement for `c.travelStep` values 0 and 1. Look along `c.look[0]` independently of the grip. Buddy selects the phase by distance travelled and handles mirroring near screen edges.

Before installation the checker compares five expression pairs on the standing body. The character must visibly respond to at least one of the changes. The checker makes no assumption about how many eyes, mouths or limbs the body has. Use the expression previews to judge whether each emotion reads at desktop size.

The checker also renders each wearable at rest and while running left and right, with exceptions reported against the accessory file. Inspect the previews for slipping and scale. A script can run without throwing and still draw a misplaced accessory.

The checker renders both runs and four drawing poses before installation. It checks for visible differences and a stationary nib. Review the previews too. Check that the eyes face the correct way and that the movement comes from the creature itself. A blinking light can change pixels without conveying a step.

## A character is one folder

A character is one folder, whole, the same wherever it is:

- `character.json`: `{"format": 1, "id": "kit", "title": "Kit", "titleUk": "Кіт"}`
- `character.js`: the creature's drawing
- `character.md`: who it is, in words
- `scenes/`: its scenes
- `worn/`: what it can wear

Characters are looked for in `assistant/characters/` (those that ship), then your own folders (`charactersPath` in the [settings file](configuration.md#the-settings-file)), then the data folder's `Personal/Characters/`. The first that has an id wins, so nothing replaces one that ships.

### Voice fields in character.md

Use `voice` for English and `voiceUk` for Ukrainian. Empty fields select `kokoro:af_heart` and `supertonic:F2` respectively. English also accepts an installed system voice identifier. For Ukrainian choose a supported Supertonic voice, an installed Holos voice or explicitly select `apple`. Copy identifiers from a working character on the target Mac. A missing or invalid selection leaves the response silent. Test both languages when sharing a character.

## Making one with the builder

The builder's `make-character` skill runs the six sittings described in [characters.md](characters.md#making-a-character). The scenes every character must have are `assistant/scripts/required.json`; `bridge/sketch.mjs` draws, pages, checks and installs it.

## The sketch.mjs commands

- **Creator export** with `node bridge/sketch.mjs export <id> <folder>` writes `<folder>/<id>.buddy/` including the original manifest, README and character description. For a friend, use [Share character…](characters.md#sharing-and-adding-a-character) in Settings to omit these free-form details by default. The optional original description includes the pack’s names, creature, body and prose without local overrides or voice fields.
- **Install:** `node bridge/sketch.mjs install <folder>` installs a folder with `character.json`, the same as dropping it on the mascot. Both check every script in the shut-away player first and copy only plain script and text files, into `Personal/Characters/<id>/` in the data folder.

[All guides](README.md) · [Back to Buddy](../README.md)

### Checking orientation and scale

Run `node bridge/sketch.mjs review <folder>` for validation, contact sheets and a desktop-size gallery in one pass. Use `look <folder> scene1 scene2` for a smaller batch. Installation stays separate.

Start with a clear silhouette, expressive eyes and a few contrasting shapes at nine points per cell. For a character facing you, its right hand is on your left. Judge reading from the reader’s own point of view. A reader that faces us with the book in front of its body has its left on screen right: its eyes scan each line from screen right to left, then reset quickly, it reads the page on screen right first, and a page turns around the spine from screen left to right. A reader beside a book that stands open to us reads as we would: each line from screen left to right, pages turning from screen right to left. The gaze follows the turning page. On a right-handed guitar, the player’s left hand frets and the right strums. Respect the character’s handedness. Leave text, arrows, and desktop ink in the viewer’s coordinates.
