// Sign above the head for a reply's expression: question, exclaim, heart, drop, bulb, zzz, note, spark
worn = {
  name: "expression sign",
  about: "the small sign above the head chosen by the reply's expression",
  draw(d, t, points, c, given) {
    const sign = given && given.sign;
    if (!sign) return;
    const top = points.top;
    const pictures = {
      heart: { rows: [".#.#.", "#####", "#####", ".###.", "..#.."], colour: "#e64059" },
      drop: { rows: ["..#..", "..#..", ".###.", "#####", "#####", ".###."], colour: "#73b3f2" },
      bulb: { rows: [".###.", "#####", "#####", ".###.", ".===.", "..=.."], colour: "#facc40" },
      note: { rows: ["..###", "..#.#", "..#..", "###..", "##..."], colour: "#1f1714" }
    };
    const pic = pictures[sign];
    if (pic) {
      const y = -5.6 + (points.over.y - top.y);          // over a hat when it wears one
      pic.rows.forEach((row, r) => {
        for (let k = 0; k < row.length; k++) {
          const m = row[k];
          if (m === ".") continue;
          d.px(top.x - 8 + 6.5 + k * 0.6, top.y + 1 + y + r * 0.6, 0.6, 0.6, m === "=" ? "#8c8c8c" : pic.colour);
        }
      });
      return;
    }
    const glyphs = {
      question: { rows: [".###.", "#...#", "....#", "...#.", "..#..", ".....", "..#.."], cell: 0.36, colour: "#8e8e93" },
      exclaim: { rows: [".##.", ".##.", ".##.", ".##.", ".##.", "....", ".##."], cell: 0.36, colour: "#ff9500" },
      zzz: { rows: ["#####", "...#.", "..#..", ".#...", "#####"], cell: 0.27, colour: "#8e8e93" },
      spark: { rows: ["...#...", "...#...", "..###..", "#######", "..###..", "...#...", "...#..."], cell: 0.25, colour: "#fabf33" }
    };
    const g = glyphs[sign];
    if (!g) return;
    const cx = top.x;
    const cy = top.y + 1 + (-5.6 + (points.over.y - top.y) + 1.5);
    const w = g.rows[0].length * g.cell, h = g.rows.length * g.cell;
    g.rows.forEach((row, r) => {
      for (let k = 0; k < row.length; k++) {
        if (row[k] === "#") d.px(cx - w / 2 + k * g.cell, cy - h / 2 + r * g.cell, g.cell + 0.02, g.cell + 0.02, g.colour);
      }
    });
  }
};
