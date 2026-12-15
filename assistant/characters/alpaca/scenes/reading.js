// Reading: an open book stands on the ground in front of it; it bows its head over the pages, its eyes going along the lines in four steps and back, and now and then a page turns.
scene = {
  seconds: 12,
  loop: true,
  about: "Reads a book open on the ground in front of it, head bowed, eyes along the lines; a page turns now and then.",
  draw(t, k, d, creature, given) {
    const frame = "#332927", paper = "#faf5e6", gray = "#8e8e93";
    creature({ neck: 2, look: [0.6, 0.2 + Math.floor(t * 4) % 4 * 0.15] });
    // the book, open, propped up on the ground
    d.px(14.6, 6.4, 6, 2.6, frame);
    d.px(14.9, 6.1, 2.6, 2.6, paper);
    d.px(17.7, 6.1, 2.6, 2.6, paper);
    for (let row = 0; row < 3; row++) {
      d.px(15.2, 6.6 + row * 0.6, 2, 0.2, gray);
      d.px(18, 6.6 + row * 0.6, 2, 0.2, gray);
    }
    if (Math.floor(t * 1.4) % 5 === 0) { d.px(17.1, 5.6, 1.4, 2.8, paper); d.box(17.1, 5.6, 1.4, 2.8, frame, 0.2); }
  }
};
