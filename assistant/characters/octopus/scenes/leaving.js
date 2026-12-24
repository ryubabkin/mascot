// Leaving: the octopus waves its right arm for 0.6 s (alternating up and low, 8 times a second), then sinks into the ground over 0.5 s, while its shadow shrinks to a small spot in the middle.
scene = {
  seconds: 1.2,
  loop: false,
  about: "The octopus waves goodbye with its right arm, then sinks into the ground as its shadow shrinks.",
  covers: ["hand"],
  draw(t, k, d, creature, given) {
    const sunk = Math.max(0, Math.min(1, (t - 0.6) / 0.5));
    // the shadow on the ground, drawn before the body
    d.oval((16 + 50 * sunk) / 9, 9 - 3 / 9, (112 - 100 * sunk) / 9, 8 / 9, "#000000", 0.16);
    const waving = t < 0.6;
    const up = Math.floor(t * 8) % 2 === 0;
    creature({
      sink: sunk,
      leftArm: waving ? (up ? 0 : 1.5) : 3,
      legMotion: "still",
      blink: false
    });
  }
};