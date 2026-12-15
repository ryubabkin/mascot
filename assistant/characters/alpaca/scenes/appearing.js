// Appearing: it rises out of the ground in 0.9 s in whole steps, its shadow growing, then nods hello with its ears pricked and its tail up.
scene = {
  seconds: 2,
  loop: false,
  about: "It rises out of the ground in whole steps, then nods hello, ears pricked, tail up.",
  draw(t, k, d, creature, given) {
    const sunk = Math.max(0, 1 - t / 0.9);
    d.oval((16 + 50 * sunk) / 9, 9 - 3 / 9, (112 - 100 * sunk) / 9, 8 / 9, "#000000", 0.16);
    const o = { sink: sunk };
    if (t >= 0.9) Object.assign(o, { neck: Math.floor(t * 4) % 2 === 0 ? 0 : 1, ears: "perk", tail: 1 });
    creature(o);
  }
};
