// Sleeping: facing left, it lies down with its legs folded under, ears flat and eyes shut, its body rising a little with each slow breath. A small grey "z" and a bigger "Z" sit over its back.
scene = {
  seconds: 6,
  loop: true,
  about: "Asleep: lying down with ears flat and eyes shut, breathing slowly, with a z and a bigger Z over its back.",
  covers: ["eyes", "hand"],
  draw(t, k, d, creature, given) {
    const breath = t % 3 < 1.5 ? 0 : 0.2;
    creature({ facing: -1, legs: "sit", drop: 1.8 - breath, kick: "none", eyes: "closed", ears: "down", neck: 0.5 });
    const c = "#8e8e93";
    // small z over its back
    d.px(8.8, -1.5, 1, 0.25, c);
    d.line([[9.8, -1.35], [8.8, -0.55]], c, 0.25);
    d.px(8.8, -0.65, 1, 0.25, c);
    // big Z, higher and further back
    d.px(11.1, -4.0, 1.5, 0.35, c);
    d.line([[12.55, -3.8], [11.15, -2.5]], c, 0.35);
    d.px(11.1, -2.65, 1.5, 0.35, c);
  }
};
