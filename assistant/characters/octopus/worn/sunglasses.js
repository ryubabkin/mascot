// Sunglasses: dark lenses with a glint, a bridge, and two short arms at the sides of the head.
worn = {
  name: "sunglasses",
  about: "Dark sunglasses over the eyes, with a glint on each lens.",
  on: "eyes",
  draw(d, t, points, c, given) {
    const ox = points.top.x - 8, oy = points.top.y + 1;
    const lens = "#171721", frame = "#332926";
    for (const x of [3.0, 9.6]) {
      d.px(ox + x, oy + 1.7, 3.4, 2, lens);
      d.px(ox + x + 0.5, oy + 2.1, 0.9, 0.4, "#ffffff", 0.7);
    }
    d.px(ox + 6.4, oy + 2.1, 3.2, 0.45, frame);
    d.px(ox + 2, oy + 2.1, 1, 0.45, frame);
    d.px(ox + 13, oy + 2.1, 1, 0.45, frame);
  }
};
