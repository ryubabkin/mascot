// Dancing: four beats a second, turning round every two seconds: it bobs on every other beat, sways left, centre, right, centre, its head going up and down and its tail swinging, happy eyes, while two orange notes rise and fade at either side.
scene = {
  seconds: 12,
  loop: true,
  about: "Dances to four beats a second, swaying, bobbing its head and wagging its tail, with music notes floating up.",
  draw(t, k, d, creature, given) {
    const b = Math.floor(t * 4) % 4, sway = [-0.7, 0, 0.7, 0][b];
    creature({ facing: Math.floor(t / 2) % 2 === 0 ? 1 : -1, bob: b % 2 === 0 ? 0.55 : 0, sway: sway, neck: b < 2 ? -0.6 : 0.4, tail: b % 2 === 0 ? 1 : 0, eyes: "happy", ears: b < 2 ? "perk" : "up" });
    for (let i = 0; i < 2; i++) {
      const rise = (t * 1.75 + i * 1.5) % 3, a = 1 - rise / 3.4, c = "#ff9500";
      const cx = (i === 0 ? 1 + rise * 0.3 : 17.5 - rise * 0.3) + sway, cy = (i === 0 ? -1 : -4) - rise * 1.3;
      if (i === 0) {
        d.oval(cx - 0.8, cy + 0.3, 1.1, 0.8, c, a); d.px(cx + 0.1, cy - 1.1, 0.25, 1.6, c, a); d.px(cx + 0.35, cy - 1.1, 0.7, 0.3, c, a); d.px(cx + 0.8, cy - 0.8, 0.3, 0.5, c, a);
      } else {
        d.oval(cx - 1.3, cy + 0.5, 1.1, 0.8, c, a); d.oval(cx + 0.2, cy + 0.3, 1.1, 0.8, c, a);
        d.px(cx - 0.4, cy - 1.1, 0.25, 1.9, c, a); d.px(cx + 1.1, cy - 1.1, 0.25, 1.9, c, a); d.px(cx - 0.4, cy - 1.1, 1.75, 0.4, c, a);
      }
    }
  }
};
