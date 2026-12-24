// Working: the octopus taps with its two arms in turn (three steps a second), legs only twitch lightly, while a grey cog turns over its head.
scene = {
  seconds: 6,
  loop: true,
  about: "Working: arms tap alternately, a grey cog turns over its head.",
  covers: ["hand"],
  draw(t, k, d, creature, given) {
    const s = Math.floor(t * 3);
    const even = s % 2 === 0;
    const over = creature({
      leftArm: even ? 3 : 4,
      rightArm: even ? 4 : 3,
      legMotion: "still"
    }).over;
    // A grey cog turns over its head, or over the hat it wears; a sign there takes its place.
    if (given && given.sign) return;
    const g = "#8e8e93", cx = over.x, cy = over.y - 2.4;
    d.px(cx - 1, cy - 1, 2, 2, g);
    d.px(cx - 0.35, cy - 0.35, 0.7, 0.7, "#e4e4e4");
    const teeth = d.step(t, 4) % 2 === 0 ? [[-0.3, -1.6], [-0.3, 1], [-1.6, -0.3], [1, -0.3]] : [[-1.4, -1.4], [0.8, -1.4], [-1.4, 0.8], [0.8, 0.8]];
    for (const [x, y] of teeth) d.px(cx + x, cy + y, 0.6, 0.6, g);
  }
};