// Book: it sits, drops to a seated lean and reads an open blue book on its lap, glancing over the top now and then. The eye sweep and turning page follow the same four-second rhythm as reading.
scene = {
  seconds: 9.4,      // between sitting down and getting up: two whole beats of reading
  loop: false,
  // It sits down in its first 0.74 s and gets up in its last 0.67 s: between them the body goes round while it stays.
  stages: { enter: 0.74, exit: 0.67 },
  about: "Sits and reads an open book on its lap, turning a page now and then and peeking over the top.",
  covers: ["hand"],
  occasions: "a quiet evening; grey or rainy weather; the user reading for a while",
  draw(t, k, d, creature, given) {
    const a = t;
    const low = a < 0.72 || a > 8.72;
    const drop = low ? 0.9 : 1.8;
    const beat = a % 4;
    const phase = (beat - 3.2) / 0.8;
    const turning = phase >= 0;
    const line = Math.floor(beat / 1.6) * 0.5 + (Math.floor(beat * 5) % 4) / 7;
    // It faces us, so its left is our right: each line goes from screen right to screen left, then the eyes follow the page.
    const gaze = turning ? 8 - 5 * Math.cos(phase * Math.PI) : 13 - 10 * line;
    const peek = a >= 5.1 && a < 5.6;

    creature({
      drop: drop,
      legs: low ? "stand" : "sit",
      kick: Math.floor(a * 2.5) % 2,
      legMotion: "still",
      leftArm: turning ? 3.3 : 4.3,
      rightArm: 4.3,
      hold: 3.3,
      watch: peek ? [8, -1] : [gaze, 7]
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
    // Hinge at the spine. The page goes from its right to its left: for us, from screen left to screen right.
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