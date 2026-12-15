// Working: facing left, it nods busily, three times a second, ears up, while a grey cog over its back turns in steps.
scene = {
  seconds: 6,
  loop: true,
  about: "Working: it nods busily while a grey cog over its back turns.",
  draw(t, k, d, creature, given) {
    const s = Math.floor(t * 3);
    creature({ facing: -1, neck: s % 2 === 0 ? 0 : 0.5, look: [0.3, 0.4] });
    const g = "#8e8e93", cx = 11, cy = -2.4, turn = d.step(t, 4) % 2;
    d.px(cx - 1, cy - 1, 2, 2, g);
    d.px(cx - 0.35, cy - 0.35, 0.7, 0.7, "#e4e4e4");
    const teeth = turn === 0 ? [[-0.3, -1.6], [-0.3, 1], [-1.6, -0.3], [1, -0.3]] : [[-1.4, -1.4], [0.8, -1.4], [-1.4, 0.8], [0.8, 0.8]];
    for (const [x, y] of teeth) d.px(cx + x, cy + y, 0.6, 0.6, g);
  }
};
