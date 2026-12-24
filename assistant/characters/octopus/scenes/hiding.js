// hiding: the octopus sinks into the ground in 0.8 s while its shadow shrinks to a small spot, then it is gone.
scene = {
  seconds: 1.2,
  loop: false,
  about: "The octopus sinks into the ground in 0.8 s as its shadow shrinks to a small spot.",
  draw(t, k, d, creature, given) {
    const sunk = Math.min(1, t / 0.8);
    d.oval((16 + 50 * sunk) / 9, 9 - 3 / 9, (112 - 100 * sunk) / 9, 8 / 9, "#000000", 0.16);
    creature({
      sink: sunk,
      legMotion: "still",
      blink: false
    });
  }
};