// Reading: an open book stands on the ground in front of it; it bows its head over the pages, its eyes going along the lines in four steps and back, and now and then a page turns.
scene = {
  seconds: 12,
  loop: true,
  about: "Reads a book open on the ground in front of it, head bowed, eyes along the lines; a page turns now and then.",
  draw(t, k, d, creature, given) {
    const beat = t % 4;
    const line = beat < 3.2 ? Math.floor(beat / 1.6) * 0.5 + Math.floor(beat * 5) % 4 / 8 : (4 - beat) / 0.8;
    const scan = 0.15 + 0.65 * line;
    const frame = "#332927", paper = "#faf5e6", gray = "#8e8e93";
    creature({ neck: 2, look: [scan, 0.6] });
    // the book, open, propped up on the ground
    d.px(14.6, 6.4, 6, 2.6, frame);
    d.px(14.9, 6.1, 2.6, 2.6, paper);
    d.px(17.7, 6.1, 2.6, 2.6, paper);
    for (let row = 0; row < 3; row++) {
      d.px(15.2, 6.6 + row * 0.6, 2, 0.2, gray);
      d.px(18, 6.6 + row * 0.6, 2, 0.2, gray);
    }
    // Hinge at the spine. A page travels from the reader's right to their left.
    const phase = (t % 4 - 3.2) / 0.8;
    if (phase > 0 && phase < 1) {
      const spine = 17.6, lift = Math.sin(phase * Math.PI);
      const span = 2.6 * Math.cos(phase * Math.PI);
      const start = spine + Math.min(0, span), width = Math.max(0.18, Math.abs(span));
      const top = 6.1 - 0.55 * lift;
      d.px(start, top, width, 2.6, paper);
      d.box(start, top, width, 2.6, frame, 0.16);
    }
  }
};
