// Sprig juggles three balls with no hands: it bats them between its nose and its raised tail tip.
// The head bobs and the tail flicks in turn, and the balls fly a high arc one way and a low arc back.
// At the end it tosses them all sky-high. They fall back one by one and stack on its head, and it fans its hood in triumph.
scene = { seconds: 8, about: "juggles three balls between nose and tail, then they land stacked on its head", occasions: "several Claude Code sessions or tasks at once; a busy, crowded day",
  draw(t, k, d, creature) {
    const juggling = k < 0.78;
    const beat = d.step(t, 2.4) % 2 === 0;
    const landed = k > 0.93;
    const falling = k >= 0.78 && !landed;
    const p = creature({
      rear: juggling ? (beat ? 0.7 : 0.4) : 0.5,
      tail: juggling ? (beat ? 0.75 : 1) : 0.7,
      look: juggling ? [0.3, -0.8] : [0, -1],
      eyes: landed ? "happy" : falling ? "wide" : "open",
      mouth: landed ? "smile" : falling ? "o" : "none",
      flare: landed ? 1 : 0
    });
    const colours = ["#e5484d", "#3b82f6", "#a855f7"];
    const hx = p.top.x, hy = p.top.y - 0.8, tx = p.tailTip.x, ty = p.tailTip.y - 0.8;
    colours.forEach((colour, i) => {
      let x, y;
      if (k < 0.84) {
        const ph = (t * 0.6 + i / 3) % 1;
        if (ph < 0.5) { const s = ph / 0.5; x = hx + (tx - hx) * s; y = hy + (ty - hy) * s - 6 * Math.sin(Math.PI * s); }
        else { const s = (ph - 0.5) / 0.5; x = tx + (hx - tx) * s; y = ty + (hy - ty) * s - 2.5 * Math.sin(Math.PI * s); }
        if (k > 0.78) y -= (k - 0.78) / 0.06 * 14;
      } else {
        const tl = 0.87 + 0.03 * i;
        x = p.top.x;
        y = p.top.y - 0.5 - i * 1.0 - Math.max(0, tl - k) * 150;
      }
      if (y > -9) d.oval(x - 0.5, y - 0.5, 1, 1, colour);
    });
    if (landed) for (let i = 0; i < 3; i++) {
      const tw = (t * 3 + i) % 1.5;
      d.px(p.top.x - 2 + i * 2, p.top.y - 3.5 - tw, 0.35, 0.35, "#fde047", 1 - tw * 0.6);
    }
  } };