// Celebrating: it jumps for joy, turning round in the air now and then, hopping 0, 0.7, 1, 0.7 units eight steps a second, feet kicking out, tail up, ears pricked, happy eyes and a grin, while confetti in six colours falls in front of it.
scene = {
  seconds: 6,
  loop: false,
  about: "Jumping for joy with its tail up, ears pricked and happy eyes while confetti falls.",
  draw(t, k, d, creature, given) {
    const hops = [0, 0.7, 1, 0.7];
    creature({ facing: Math.floor(t * 1.5) % 2 === 0 ? 1 : -1, legs: "cheer", hop: hops[Math.floor(t * 8) % 4], jumpTop: 1, tail: 1, ears: "perk", eyes: "happy", mouth: "grin" });
    const colours = ["#ff9500", "#007aff", "#ff2d55", "#34c759", "#ffcc00", "#af52de"];
    for (let i = 0; i < 24; i++) {
      const fall = (t * (2.2 + (i % 3) * 0.6) + i * 1.7) % 17.4;      // down to the ground
      d.px(0.4 + ((i * 7) % 15), -9 + fall, 0.55, 0.55, colours[i % colours.length]);
    }
  }
};
