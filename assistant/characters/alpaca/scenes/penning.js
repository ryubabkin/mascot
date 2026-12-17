// Penning: it holds a pencil in its mouth, the point forward, and scribbles on the sticky note beside it in small quick nods, pausing now and then to look; ink lines grow one under another, then start again.
scene = {
  seconds: 7.2,
  loop: true,
  about: "Writes on a sticky note beside it with a pencil held in its mouth; ink lines grow and restart.",
  covers: ["hand"],
  draw(t, k, d, creature, given) {
    const writing = (t % 1.8) < 1.4, neck = writing ? [0.2, 0.5, 0.3, 0.6][d.step(t, 8) % 4] : 0;
    const p = creature({ neck: neck, look: [0.8, 0.3] });
    const wood = "#fac740", lead = "#404047";
    d.px(p.mouth.x - 0.4, p.mouth.y - 0.15, 0.45, 0.45, "#f28c99");
    for (let i = 0; i < 4; i++) d.px(p.mouth.x + 0.05 + i * 0.6, p.mouth.y - 0.15, 0.6, 0.45, wood);
    d.px(p.mouth.x + 2.45, p.mouth.y - 0.05, 0.35, 0.25, lead);
    // The desktop follows this clean first pose while the whiteboard supplies the ink.
    if (t === 0) this.penTip = [p.mouth.x + 2.625, p.mouth.y + 0.075];
    const wrote = (t % 3.6) / 3.6;
    for (let line = 0; line < 3; line++) {
      const done = Math.min(1, Math.max(0, wrote * 3 - line));
      if (done > 0) d.px(15.6, -1.2 + line * 0.7, 0.15 + 1.2 * done, 0.2, lead, 0.8);
    }
  }
};
