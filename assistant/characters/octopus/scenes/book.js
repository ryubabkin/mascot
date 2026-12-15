// Book: it sits, drops to a seated lean and reads an open blue book on its lap, glancing over the top now and then. Every 2.2 s (odd turns) a page flips across the book.
scene = {
  seconds: 9,
  loop: false,
  // It sits down in its first 0.74 s and gets up in its last 0.67 s: between them the body goes round while it stays.
  stages: { enter: 0.74, exit: 0.67 },
  about: "Sits and reads an open book on its lap, turning a page now and then and peeking over the top.",
  covers: ["hand"],
  occasions: "a quiet moment; talk about a book or a story; the user is reading too",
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
      leftArm: 4.3,
      rightArm: turning ? 3.3 : 4.3,
      hold: 3.3,
      watch: peek ? [8, -1] : [8, 7]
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
    if (turning) {
      d.px(8 + (1 - turn / 0.5) * 3, 4.9 + y0, 0.6 + turn * 4, 2.8, paper, 0.9);
    }
  }
};