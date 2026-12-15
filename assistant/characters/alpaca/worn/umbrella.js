// Umbrella: a red umbrella planted in the ground just in front of its face, its canopy over its head, with rain falling beside it.
worn = {
  name: "umbrella",
  about: "A red umbrella standing in the ground beside it, over its head, with rain falling round it.",
  on: "hand",
  draw(d, t, points, c, given) {
    const frame = "#332926", red = "#db4040", blue = "#9ecbff";
    const ahead = points.nape.x < points.top.x ? 1 : -1, cx = points.top.x + ahead * 4.2, top = Math.max(-11, Math.min(-9.6, points.over.y - 2.3));      // over its head, or over the hat it wears, inside the room
    // the pole, from the ground up to the canopy, with its foot pushed into the ground
    d.px(cx - 0.2, top + 2, 0.4, 9 - top - 2, frame);
    d.px(cx - 0.4, 8.6, 0.8, 0.4, frame);
    for (const [x, y, w, h] of [[-2.2, 0, 4.4, 0.7], [-5, 0.6, 10, 0.7], [-7.2, 1.2, 14.4, 0.8]]) d.px(cx + x, top + y, w, h, red);
    for (let i = 0; i < 5; i++) d.px(cx - 6.9 + i * 3.15, top + 2, 1.2, 0.35, red);
    d.px(cx - 0.2, top - 0.5, 0.4, 0.5, frame);
    for (let i = 0; i < 7; i++) {
      const fall = (t * 7 + i * 2.3) % 9;
      d.px(i % 2 === 0 ? cx - 8.6 + (i % 3) * 0.4 : cx + 8.2 - (i % 3) * 0.4, top + 2.4 + fall, 0.3, 0.8, blue);
    }
  }
};
