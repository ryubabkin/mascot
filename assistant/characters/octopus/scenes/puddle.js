// Puddle: it hops on the spot with arms raised, a puddle lies under its feet, a splash flies up on each landing, and rain falls.
scene = {
  seconds: 7.2,      // eight whole jumps
  when: "rain",
  loop: false,
  about: "Jumping in a puddle: a splash on each landing, with rain falling.",
  looksAround: true,     // nothing to watch: its eyes may follow the pointer
  occasions: "rain falling or just stopped; a wet day",
  draw(t, k, d, creature, given) {
    const kk = (t % 0.9) / 0.9;
    creature({
      legs: "jump",
      jumpTop: 1.4,
      hop: Math.sin(kk * Math.PI) * 1.4,
      leftArm: 2,
      rightArm: 2
    });

    const water = "#73a8eb";
    const blue = "#9eccff";

    d.oval(0.5, 8.6, 15, 1.2, water, 0.7);

    if (kk < 0.25) {
      for (let i = 0; i < 6; i++) {
        const x = i < 3 ? 1 - i * 0.8 : 14.4 + (i - 3) * 0.8;
        const y = 8 - kk * 6 - (i % 3) * 0.4;
        d.px(x, y, 0.4, 0.4, water);
      }
    }

    for (let i = 0; i < 6; i++) {
      const fall = (t * 50 / 7.2 + i * 2.3) % 10;
      d.px(((i * 3) % 17) - 0.5, -2 + fall, 0.25, 0.7, blue);
    }
  }
};