// Petted: facing left, it leans into the stroking, sinking a little in time with it, eyes happy, ears laid back, tail up and a small smile, while three pink hearts rise and fade over its back.
scene = {
  seconds: 8,
  loop: true,
  about: "Being petted: happy eyes, ears laid back, a small bounce, and hearts floating up.",
  covers: ["eyes"],
  draw(t, k, d, creature, given) {
    const s = Math.floor(t * 3);
    creature({ facing: -1, drop: s % 2 === 0 ? 0.3 : 0, neck: 0.5, ears: "down", tail: 1, eyes: "happy", mouth: "smile" });
    const rows = [".##.##.", "#######", ".#####.", "..###..", "...#..."], cell = 0.2;
    for (let i = 0; i < 3; i++) {
      const rise = (t * 1.3 + i * 0.9) % 2.6, cx = 13 - i * 2.6 + Math.sin(t * Math.PI + i) * 0.4, cy = 0.2 - rise * 2, alpha = Math.max(0, 1 - rise / 3);
      rows.forEach((row, r) => { for (let c = 0; c < row.length; c++) if (row[c] === "#") d.px(cx - 0.7 + c * cell, cy - 0.5 + r * cell, cell, cell, "#ff2d55", alpha); });
    }
  }
};
