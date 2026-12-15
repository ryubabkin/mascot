// Sign for a reply's expression: question, exclaim, heart, drop, bulb, zzz, note, spark. It floats over its back,
// beside its tall head (behind the head, whichever way it faces).
worn = {
  name: "expression sign",
  about: "the small sign over its back chosen by the reply's expression",
  draw(d, t, points, c, given) {
    const sign = given && given.sign;
    if (!sign) return;
    const back = points.nape.x < points.top.x ? -1 : 1, cx = points.top.x + back * 6.5, cy = points.top.y + 1.2;
    const pictures = {
      heart: { rows: [".#.#.", "#####", "#####", ".###.", "..#.."], colour: "#e64059" },
      drop: { rows: ["..#..", "..#..", ".###.", "#####", "#####", ".###."], colour: "#73b3f2" },
      bulb: { rows: [".###.", "#####", "#####", ".###.", ".===.", "..=.."], colour: "#facc40" },
      note: { rows: ["..###", "..#.#", "..#..", "###..", "##..."], colour: "#1f1714" },
      question: { rows: [".###.", "#...#", "....#", "...#.", "..#..", ".....", "..#.."], colour: "#8e8e93" },
      exclaim: { rows: [".##.", ".##.", ".##.", ".##.", ".##.", "....", ".##."], colour: "#ff9500" },
      zzz: { rows: ["#####", "...#.", "..#..", ".#...", "#####"], colour: "#8e8e93" },
      spark: { rows: ["...#...", "...#...", "..###..", "#######", "..###..", "...#...", "...#..."], colour: "#fabf33" }
    };
    const pic = pictures[sign];
    if (!pic) return;
    const cell = pic.rows.length > 6 ? 0.4 : 0.55, w = pic.rows[0].length * cell, h = pic.rows.length * cell;
    pic.rows.forEach((row, r) => {
      for (let k = 0; k < row.length; k++) {
        if (row[k] === ".") continue;
        d.px(cx - w / 2 + k * cell, cy - h / 2 + r * cell, cell + 0.02, cell + 0.02, row[k] === "=" ? "#8c8c8c" : pic.colour);
      }
    });
  }
};
