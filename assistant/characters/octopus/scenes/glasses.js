// Glasses (7 s pastime): the octopus wears its sunglasses, lifts them off with its right arm, breathes a puff on them, wipes them with a cloth, then puts them back on.
scene = {
  seconds: 7,
  when: "sunny",
  loop: false,
  about: "Takes off its sunglasses, breathes on them, wipes them with a cloth, and puts them back on.",
  covers: ["eyes", "hand"],
  occasions: "bright daylight; a pause between things; getting ready before a meeting",
  draw(t, k, d, creature, given) {
    const p = k;
    const on = p < 0.15 || p > 0.85;
    // off its eyes and down to its belly, and back up, in a few steps
    const off = Math.round(Math.min(1, Math.max(0, Math.min((p - 0.12) / 0.08, (0.88 - p) / 0.08))) * 4) / 4;
    creature({
      rightArm: on ? 1.4 : 3.2 + (p > 0.35 ? Math.sin(t * 10) * 0.4 : 0),
      leftArm: (p > 0.35 && p < 0.85) ? 3.2 : 3,
      mouth: p > 0.2 && p < 0.35 ? "o" : "none",
      legMotion: "curl"
    });
    const frame = "#332926";
    const lens = "#171721";
    const atX = 3.0;
    const atY = d.between(1.7, 4.6, off);
    const misted = p > 0.2 && p < 0.5 && !on;
    for (const x of [atX, atX + 6.6]) {
      d.px(x, atY, 3.4, 2, misted ? "#737885" : lens);
      d.px(x + 0.5, atY + 0.4, 0.9, 0.4, "#ffffff", misted ? 0.3 : 0.7);
    }
    d.px(atX + 3.4, atY + 0.4, 3.2, 0.45, frame);
    if (off === 0) {
      d.px(2, atY + 0.4, 1, 0.45, frame);
      d.px(13, atY + 0.4, 1, 0.45, frame);
    }
    if (p > 0.2 && p < 0.35) {
      d.oval(6.5, 3.6, 3, 1.4, "#ffffff", 0.7);
    }
    if (p > 0.35 && p < 0.85) {
      d.px(7 + Math.sin(t * 10) * 2.5, 4.9, 2, 1.2, "#b3d9f2");
    }
  }
};