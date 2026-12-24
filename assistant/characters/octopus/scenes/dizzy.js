// Dizzy: the octopus sways side to side in whole steps, its arms swing in opposite directions, its eyes spin, and three yellow stars circle above its head.
scene = {
  seconds: Math.PI * 2,      // whole turns of everything that swings, so the loop has no seam
  loop: true,
  about: "Head spinning: it sways, its arms swing in turns, its eyes go round, and three stars circle above.",
  covers: ["eyes", "hand"],
  draw(t, k, d, creature, given) {
    const sway = Math.round(Math.sin(t * 5) * 0.9) * 0.6;
    creature({
      sway: sway,
      leftArm: 2 + Math.sin(t * 9),
      rightArm: 2 - Math.sin(t * 9),
      eyes: "dizzy",
      legMotion: "twitch"
    });
    for (let i = 0; i < 3; i++) {
      const a = t * 5 + i * 2.1;
      const cx = 8 + Math.cos(a) * 44 / 9 + sway;
      const cy = -16 / 9 + Math.sin(a) * 7 / 9;
      const c = "#ffcc00";
      d.px(cx - 0.15, cy - 0.7, 0.3, 1.4, c);
      d.px(cx - 0.7, cy - 0.15, 1.4, 0.3, c);
      d.px(cx - 0.25, cy - 0.25, 0.5, 0.5, c);
    }
  }
};