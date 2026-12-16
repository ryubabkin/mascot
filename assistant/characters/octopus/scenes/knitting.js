// Knitting (pastime, 9 s): it sits with its legs out in front, two needles click over its lap, and a wool scarf grows row by row while the ball of yarn rests beside it. It shuts its eyes for a stitch from 6 s to 9 s.
scene = {
  seconds: 9,
  loop: false,
  // It sits down in its first 0.74 s and gets up in its last 0.67 s: between them the body goes round while it stays.
  stages: { enter: 0.74, exit: 0.67 },
  about: "Sits and knits: needles click, a scarf grows row by row, ball of yarn beside it, eyes close for a calm stitch.",
  covers: ["hand"],
  occasions: "cold weather indoors; a slow evening; a long task of the user's coming along",
  draw(t, k, d, creature, given) {
    const p = Math.min(1, Math.max(0, k));
    const edge = p < 0.08 || p > 0.92;
    const drop = edge ? 0.9 : 1.8;
    const tick = Math.floor(t * 4) % 2 === 0;
    const frame = "#332926";
    const wool = "#d65466";

    creature({
      drop: drop,
      legs: edge ? "stand" : "sit",
      kick: Math.floor(t * 2.5) % 2,
      leftArm: 4.2 + (tick ? 0.3 : 0),
      rightArm: 4.2 + (tick ? 0 : 0.3),
      hold: 3.2,
      eyes: Math.floor(t / 3) % 3 === 2 ? "closed" : "open",
      legMotion: "still"
    });

    // two needles
    d.px(5, 5 + (tick ? 0.2 : 0) + drop, 3.4, 0.3, frame);
    d.px(7.6, 5 + (tick ? 0 : 0.2) + drop, 3.4, 0.3, frame);

    // the scarf growing
    const rows = Math.floor(p * 8);
    for (let r = 0; r < rows; r++) {
      d.px(6.3, 5.6 + r * 0.4 + drop, 3.4, 0.4, wool, r % 2 === 0 ? 1 : 0.75);
    }

    // the ball of yarn
    d.oval(14.2, 7.6, 1.8, 1.6, wool);
  }
};