// Asking: ears pricked, it tips its head up and back down again in a slow nod, waiting, its tail up; an orange "?" hangs over its back.
scene = {
  seconds: 6,
  loop: true,
  about: "Waits for an answer: ears pricked, head bobbing up and down, an orange question mark over its back.",
  draw(t, k, d, creature, given) {
    const s = Math.floor(t * 2);
    creature({ neck: s % 2 === 0 ? -0.6 : 0, ears: "perk", tail: 0.6 });
    const rows = [".###.", "#...#", "....#", "...#.", "..#..", ".....", "..#.."], cell = 0.42, orange = "#ff9500";
    rows.forEach((row, r) => { for (let c = 0; c < row.length; c++) if (row[c] === "#") d.px(3 + c * cell, -4.6 + r * cell, cell + 0.02, cell + 0.02, orange); });
  }
};
