// Penning: the octopus stands with its left arm resting and its right hand scribbling in small quick strokes with a pencil, pausing now and then to look. Beside it, ink lines grow one under another on a note, then start again.
scene = {
  seconds: 7.2,
  loop: true,
  about: "The octopus writes on a sticky note beside it with a pencil in its right hand; ink lines grow and restart.",
  covers: ["hand"],
  draw(t, k, d, creature, given) {
    const hand = (t % 1.8) < 1.4 ? 2.3 + 0.45 * Math.sin(t * 16) : 2.1;
    creature({
      leftArm: hand, // screen left is the front-facing creature’s own right
      rightArm: 3.5,
      legMotion: "still"
    });

    const wood = "#fac740", lead = "#404047";
    d.px(0.35, hand - 0.9, 0.45, 0.45, "#f28c99");
    for (let i = 0; i < 4; i++) {
      d.px(0.10 - i * 0.3, hand - 0.5 + i * 0.42, 0.45, 0.45, wood);
    }
    d.px(-0.85, hand + 1.2, 0.35, 0.35, lead);

    // The desktop follows this clean first pose while the whiteboard supplies the ink.
    if (t === 0) this.penTip = [-0.675, hand + 1.375];
    const wrote = (t % 3.6) / 3.6;
    for (let line = 0; line < 3; line++) {
      const done = Math.min(1, Math.max(0, wrote * 3 - line));
      if (done > 0) d.px(-1.7, 3.0 + line * 0.7, 0.15 + 0.9 * done, 0.2, lead, 0.8);
    }
  }
};