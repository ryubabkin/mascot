// Woolly hat: a knitted blue cap with a pale rolled brim, ribbing and a bobble, sitting on top of its hood between its ears.
worn = {
  name: "woolly hat",
  about: "a knitted blue cap with a pale brim and a bobble, between its ears",
  on: "head",
  draw(d, t, points, c, given) {
    const wool = "#3b73b8", trim = "#8cbae6", x = points.top.x, y = points.top.y;
    d.px(x - 1.7, y - 1.5, 3.4, 1.1, wool);
    d.px(x - 1.2, y - 2.0, 2.4, 0.6, wool);
    d.px(x - 2.1, y - 0.5, 4.2, 0.9, trim);
    for (let i = 0; i < 4; i++) d.px(x - 1.8 + i * 1.1, y - 0.5, 0.35, 0.9, wool, 0.35);
    d.px(x - 0.5, y - 2.9, 1, 0.9, trim);
    return { over: { x, y: y - 2.9 } };      // what goes over its head now goes over the bobble
  }
};
