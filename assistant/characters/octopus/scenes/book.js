// Book: it sits, drops to a seated lean and reads an open blue book on its lap, glancing over the top now and then. Every 2.2 s (odd turns) a page flips across the book.
scene = {
  seconds: 9,
  loop: false,
  // It sits down in its first 0.74 s and gets up in its last 0.67 s: between them the body goes round while it stays.
  stages: { enter: 0.74, exit: 0.67 },
  about: "Sits and reads an open book on its lap, turning a page now and then and peeking over the top.",
  covers: ["hand"],
  occasions: "a quiet evening; grey or rainy weather; the user reading for a while",
  draw(t, k, d, creature, given) {
    const a = t, p = k;
    const low = p < 0.08 || p > 0.92;
    const drop = low ? 0.9 : 1.8;
    const turnIdx = Math.floor(a / 2.2);
    const turn = a % 2.2;
    const turning = turnIdx % 2 === 1 && turn < 0.5;
    const peek = Math.floor(a / 3.1) % 3 === 2;

    creature({
      drop: drop,
      legs: low ? "stand" : "sit",
      kick: Math.floor(a * 2.5) % 2,
      legMotion: "still",
      leftArm: turning ? 3.3 : 4.3,
      rightArm: 4.3,
      hold: 3.3,
      watch: peek && !turning ? [8, -1] : [turning ? 4 + 8 * turn / 0.5 :
        13 - (turnIdx % 2 === 0 ? 0 : 5) - Math.floor(turn * 4) % 4 * 1.4, 7]
    });

    const cover = "#406b9e", paper = "#faf5e6", gray = "#8e8e93";
    const y0 = drop;
    d.px(3.5, 5.6 + y0, 9, 3, cover);
    d.px(4, 5.3 + y0, 3.8, 2.8, paper);
    d.px(8.2, 5.3 + y0, 3.8, 2.8, paper);
    for (let i = 0; i < 3; i++) {
      d.px(4.5, 5.8 + i * 0.7 + y0, 2.8, 0.25, gray, 0.6);
      d.px(8.7, 5.8 + i * 0.7 + y0, 2.8, 0.25, gray, 0.6);
    }
    // Hinge at the spine. A page travels from the reader's right to their left.
    const phase = turning ? turn / 0.5 : 0;
    if (phase > 0 && phase < 1) {
      const spine = 8, lift = Math.sin(phase * Math.PI);
      const span = -3.8 * Math.cos(phase * Math.PI);
      const start = spine + Math.min(0, span), width = Math.max(0.18, Math.abs(span));
      const top = 5.3 + y0 - 0.55 * lift;
      d.px(start, top, width, 2.8, paper);
      d.box(start, top, width, 2.8, cover, 0.16);
    }
  }
};