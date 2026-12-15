// Reading: it holds a book against its belly and wears glasses. Its eyes sweep along the line in four steps a second and jump back, and every so often a page turns in the middle.
scene = {
  seconds: 12,
  loop: true,
  about: "Reading a book in its hands, with glasses; eyes sweep along the lines and a page turns now and then.",
  covers: ["eyes", "hand"],
  draw(t, k, d, creature, given) {
    const frame = "#332927", paper = "#faf5e6", gray = "#8e8e93", limb = "#bf5440";
    creature({
      leftArm: 4,
      rightArm: 4,
      hold: 3.3,
      look: [Math.floor(t * 4) % 4 * 0.3 - 0.45, 0.3],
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
    if (Math.floor(t * 1.4) % 3 === 0) {
      d.px(7.2, 4.5, 1.8, 3, paper);
      d.box(7.2, 4.5, 1.8, 3, frame, 0.2);
    }
    // hands
    for (const x of [2.6, 12.0]) {
      d.px(x + 0.3, 6.2, 0.8, 1.2, limb);
      d.px(x, 6.5, 1.4, 0.6, limb);
    }
  }
};