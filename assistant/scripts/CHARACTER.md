# A character as a script

A character is one small JavaScript file that draws one creature and says what it can do. Every animation of it is made by posing it through the controls it declares, so the controls are the creature: choose them for this body. A snake has no arms to raise; it has a neck that rears and a tail that lifts.

```
character = {
  name: "Sprig",
  about: "One or two sentences: what it is, its colours, its temper.",
  controls: `Its manual, in plain text (see below).`,
  draw(d, t, c) { ...; return { top: {x, y}, mouth: {x, y}, ... }; }
};
```

## The borders (code checks these)

- Only `Math` and the drawing calls of the scene guide (`GUIDE.md`: px, box, oval, line, step, between) exist, plus `d.shadow(k)`: how much of its shadow shows on the ground, 1 by default, less as it sinks into the ground or leaves it.
- The grid is the scene guide's: it stands in x 0 to 16 with its middle at x 8, the ground is y 9, one unit is 9 screen pixels. Nothing of it is drawn below the ground.
- `draw` depends only on `t` (seconds) and `c` (the controls set for this frame; any may be missing). No stored state, no randomness except from formulas of `t`.
- At most 400 shapes a frame for it and everything around it together, so keep the body to well under 200.
- Colours are "#rrggbb" only; transparency is the alpha argument.

## The contract (what the app relies on)

- **Every control has a resting value** and may be left out; `draw(d, t, {})` is the creature standing as it is.
- **It draws itself crisp:** whole rectangles on the grid, moved in steps, never rotated or stretched smoothly. Small life of its own (a blink, a twitch) may come from formulas of `t`.
- **`eyes` and `mouth` are controls, with the app's words**, because the expression of a reply is set from outside: eyes `open closed happy wide left right up down wink sad squint cross`, mouth `smile grin frown open o`. It may have more of its own. A word it doesn't know is treated as the resting value, never an error.
- **`draw` returns named points** for the pose it drew, in grid units: at least `top` (the top of its head, where a hat sits and a sign floats) and `mouth`. Add every place where things meet it: what it holds with (`hand`, `tailTip`, `beak`), `chin`, `back`. Scenes put a cup or a kite at these points, so they must follow the pose every frame.
- **The manual (`controls`) is all a scene writer knows about it.** List every control with its range, its resting value and what it looks like; then the points `draw` returns; then, in a few lines, how this creature does the common things in its own way (greet, hold a thing up, work on a thing beside it, rest, show joy, travel). Write what it does, never what it lacks.

## How the good ones are made

- Few controls, each a whole gesture of this body (the snake: rear, lean, tail, curl, flare, slither), not a joint angle.
- Recognisable at a glance at this size: a clear silhouette, two or three colours, the three or four features that make it itself.
- Eyes large enough to read: they carry every mood.
- One control for travelling its own way (walk, slither, hop, roll). In `running.js`, animate it and look along `given.dir` (−1 left, 1 right).
- Movement while drawing is mandatory too. In `penning.js`, give `scene.penTip` as the centre of a visible rectangular or oval nib no larger than one grid cell. Start without ink. In `character.draw`, alternate two visible travel poses for `c.travelStep` 0 and 1, and follow `c.look[0]` in each. Keep the grip and nib still. Review the left and right runs and all four drawing poses before offering the character.

Two whole examples: `../characters/octopus/character.js` (legs and arms) and `examples/snake/character.js` (neither).
