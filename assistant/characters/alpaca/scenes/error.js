// Error: facing left, it stands with x-shaped eyes and its ears flat out to the sides, its head a little low, put out and sorry. A small grey puff of a sigh comes from it now and then.
scene = {
  seconds: 6,
  loop: true,
  about: "Error: x eyes, ears flat, head low, and now and then a small grey sigh.",
  covers: ["eyes"],
  draw(t, k, d, creature, given) {
    const p = creature({ facing: -1, eyes: "cross", ears: "down", neck: 0.5 });
    const a = t % 3;
    if (a > 1.6) { const r = (a - 1.6) / 1.4; d.oval(p.mouth.x - 2 - r * 2.5, p.mouth.y - 0.6 - r * 1.2, 0.8 + r, 0.6 + r * 0.6, "#b8b8be", 0.8 - r * 0.6); }
  }
};
