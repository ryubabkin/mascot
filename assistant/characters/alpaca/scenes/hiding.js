// Hiding: facing left, it ducks down into the ground in 0.8 s while its shadow shrinks to a small spot, and stays gone while it counts.
scene = {
  seconds: 1.2,
  loop: false,
  about: "It ducks into the ground in 0.8 s as its shadow shrinks to a small spot.",
  draw(t, k, d, creature, given) {
    const sunk = Math.min(1, t / 0.8);
    d.oval((16 + 50 * sunk) / 9, 9 - 3 / 9, (112 - 100 * sunk) / 9, 8 / 9, "#000000", 0.16);
    creature({ facing: -1, sink: sunk, ears: "down", eyes: "closed" });
  }
};
