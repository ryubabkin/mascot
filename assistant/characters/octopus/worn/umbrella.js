// Umbrella held in the right hand, with rain falling beside it (outfit.umbrella)
worn = {
  name: "umbrella",
  about: "A red umbrella held up in the right hand, with rain falling beside it.",
  on: "hand",
  controls: { rightArm: 2 },
  draw(d, t, points, c, given) {
    const ox = points.top.x - 8, oy = points.top.y + 1;
    const frame = "#332926", red = "#db4040", blue = "#9ecbff";
    const px = (x, y, w, h, col, a) => d.px(ox + x, oy + y, w, h, col, a);
    const top = Math.min(-5.4, points.over.y - oy - 2.9);      // the canopy over a hat when it wears one; the pole stays in the hand
    // pole
    const end = points.right.y - oy + 0.6;
    px(14.7, top + 1.8, 0.45, end - top - 1.8, frame);
    px(14.7, end - 0.45, points.right.x - ox - 14.7, 0.45, frame);
    // canopy
    const rows = [[6.4, top, 6.4, 0.8], [4.4, top + 0.7, 10.4, 0.8], [2.8, top + 1.4, 13.6, 0.9]];
    for (const [x, y, w, h] of rows) px(x, y, w, h, red);
    // scalloped edge
    for (let i = 0; i < 4; i++) px(3.2 + i * 3.8, top + 2.3, 1.6, 0.4, red);
    // tip
    px(9.4, top - 0.5, 0.45, 0.6, frame);
    // rain, beside it
    for (let i = 0; i < 7; i++) {
      const fall = (t * 7 + i * 2.3) % 9;
      px(i % 2 === 0 ? -0.4 + (i % 3) * 0.5 : 17 - (i % 3) * 0.4, top + 2 + fall, 0.3, 0.8, blue);
    }
  }
}
