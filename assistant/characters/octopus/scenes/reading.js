// Reading: it holds a book against its belly and wears glasses. Its eyes sweep along the line in four steps a second and jump back, and every so often a page turns in the middle.
scene = {
  seconds: 12,
  loop: true,
  about: "Reading a book in its hands, with glasses; eyes sweep along the lines and a page turns now and then.",
  covers: ["eyes", "hand"],
  draw(t, k, d, creature, given) {
    const beat = t % 4;
    // It faces us, so its left is our right: each line goes from screen right to screen left, then the eyes follow the page.
    const phase = (beat - 3.2) / 0.8;
    const line = Math.floor(beat / 1.6) * 0.5 + (Math.floor(beat * 5) % 4) / 7;
    const scan = phase >= 0 ? -0.8 * Math.cos(phase * Math.PI) : 0.8 - 1.6 * line;
    const frame = "#332927", paper = "#faf5e6", gray = "#8e8e93", limb = "#bf5440";
    creature({
      leftArm: 4,
      rightArm: 4,
      hold: 3.3,
      look: [scan, 0.45],
      legMotion: "still"
    });
    // glasses
    d.box(3, 1.2, 3.4, 3.2, frame, 0.45);
    d.box(9.6, 1.2, 3.4, 3.2, frame, 0.45);
    d.px(6.4, 2.4, 3.2, 0.45, frame);
    // book cover and pages
    d.px(3.5, 5.3, 9, 3.2, frame);
    d.px(4, 5, 3.8, 3, paper);
    d.px(8.2, 5, 3.8, 3, paper);
    for (let row = 0; row < 3; row++) {
      d.px(4.5, 5.6 + row * 0.75, 2.8, 0.25, gray);
      d.px(8.7, 5.6 + row * 0.75, 2.8, 0.25, gray);
    }
    // a page turning
    // Hinge at the spine. The page goes from its right to its left: for us, from screen left to screen right.
    if (phase > 0 && phase < 1) {
      const spine = 8, lift = Math.sin(phase * Math.PI);
      const span = -3.8 * Math.cos(phase * Math.PI);
      const start = spine + Math.min(0, span), width = Math.max(0.18, Math.abs(span));
      const top = 5 - 0.55 * lift;
      d.px(start, top, width, 3, paper);
      d.box(start, top, width, 3, frame, 0.16);
    }
    // hands
    for (const x of [2.6, 12.0]) {
      d.px(x + 0.3, 6.2, 0.8, 1.2, limb);
      d.px(x, 6.5, 1.4, 0.6, limb);
    }
  }
};