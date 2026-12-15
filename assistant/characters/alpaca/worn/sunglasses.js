// Sunglasses: two dark lenses over its eyes with a glint, a bridge between them and an arm back to the side of its head.
worn = {
  name: "sunglasses",
  about: "Dark sunglasses over the eyes, with a glint on each lens.",
  on: "eyes",
  draw(d, t, points, c, given) {
    const lens = "#171721", frame = "#332926", e = points.eyes, back = points.nape.x < e.x ? -1 : 1;
    for (const x of [e.x - 1.75, e.x + 0.45]) {
      d.px(x, e.y - 0.85, 1.3, 1.4, lens);
      d.px(x + 0.2, e.y - 0.65, 0.4, 0.3, "#ffffff", 0.7);
    }
    d.px(e.x - 0.45, e.y - 0.6, 0.9, 0.3, frame);
    const near = back < 0 ? e.x - 1.75 : e.x + 1.75, far = points.nape.x;
    d.px(Math.min(near, far), e.y - 0.6, Math.abs(far - near), 0.3, frame);
  }
};
