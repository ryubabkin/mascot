// Leaving: it nods goodbye twice in 0.6 s, then sinks into the ground over 0.5 s while its shadow shrinks to a small spot.
scene = {
  seconds: 1.2,
  loop: false,
  about: "It nods goodbye, then sinks into the ground as its shadow shrinks.",
  draw(t, k, d, creature, given) {
    const sunk = Math.max(0, Math.min(1, (t - 0.6) / 0.5));
    d.oval((16 + 50 * sunk) / 9, 9 - 3 / 9, (112 - 100 * sunk) / 9, 8 / 9, "#000000", 0.16);
    creature({ sink: sunk, neck: t < 0.6 && Math.floor(t * 6) % 2 === 1 ? 1 : 0, ears: t < 0.6 ? "perk" : "up", blink: false });
  }
};
