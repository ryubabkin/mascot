// Woolly hat: a knitted blue cap with a pale rolled brim, ribbing and a bobble, ported from outfit.hat
worn = {
  name: "woolly hat",
  about: "a knitted blue cap with a pale brim and a bobble",
  on: "head",
  draw(d, t, points, c, given) {
    const wool = "#3b73b8", trim = "#8cbae6";
    const ox = points.top.x - 8, oy = points.top.y + 1;
    d.px(ox + 3.4, oy - 1.9, 9.2, 1.4, wool);
    d.px(ox + 4.6, oy - 2.5, 6.8, 0.7, wool);
    d.px(ox + 2.8, oy - 0.6, 10.4, 1.1, trim);
    for (let i = 0; i < 5; i++) {
      d.px(ox + 3.5 + i * 2.1, oy - 0.6, 0.45, 1.1, wool, 0.35);
    }
    d.px(ox + 7, oy - 3.7, 2, 1.3, trim);
    return { over: { x: points.top.x, y: oy - 3.7 } };      // what goes over its head now goes over the bobble
  }
}
