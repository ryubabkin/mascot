// Dizzy: it turns this way and that, sways from side to side in whole steps, its head bobbing out of time, its eyes going round, while three yellow stars circle over its head.
scene = {
  seconds: Math.PI * 2,      // whole turns of everything that swings, so the loop has no seam
  loop: true,
  about: "Head spinning: it sways, its head wobbles, its eyes go round, and three stars circle over its head.",
  covers: ["eyes"],
  draw(t, k, d, creature, given) {
    const sway = Math.round(Math.sin(t * 5) * 0.9) * 0.6;
    const p = creature({ facing: Math.sin(t) >= 0 ? 1 : -1, sway: sway, neck: Math.round(Math.sin(t * 7) * 2) * 0.3, ears: "down", eyes: "dizzy" });
    for (let i = 0; i < 3; i++) {
      const a = t * 5 + i * 2.1, cx = p.top.x + Math.cos(a) * 3.4, cy = p.top.y - 2.2 + Math.sin(a) * 0.8, c = "#ffcc00";
      d.px(cx - 0.15, cy - 0.7, 0.3, 1.4, c); d.px(cx - 0.7, cy - 0.15, 1.4, 0.3, c); d.px(cx - 0.25, cy - 0.25, 0.5, 0.5, c);
    }
  }
};
