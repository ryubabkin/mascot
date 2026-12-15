// Listening: it holds its head up, ears pricked, with tall alert eyes looking out; five bars over its back bounce like a sound meter.
scene = {
  seconds: Math.PI * 2,
  loop: true,
  about: "Listening: head up, ears pricked, tall alert eyes, and five level bars bouncing over its back.",
  draw(t, k, d, creature, given) {
    creature({ neck: -0.5, ears: "perk", eyes: "alert" });
    for (let i = 0; i < 5; i++) {
      const h = 0.6 + Math.abs(Math.sin(t * 7 + i * 1.3)) * 1.8;
      d.px(0.8 + i * 1.3, -0.4 - h, 0.7, h, "#d8b48c");
    }
  }
};
