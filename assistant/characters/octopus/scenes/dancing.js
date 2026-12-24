// Dancing: the octopus bobs on every other beat (four beats a second), sways left, centre, right, centre, swings its arms up in turn, has happy eyes and seaweed legs, while an orange eighth note and a beamed pair of notes rise and fade at either side.
scene = {
  seconds: 12,
  loop: true,
  about: "Dances to four beats a second, swaying and swinging its arms, with music notes floating up.",
  draw(t, k, d, creature, given) {
    const b = Math.floor(t * 4) % 4;
    const sway = [-0.7, 0, 0.7, 0][b];
    creature({
      bob: b % 2 === 0 ? 0.55 : 0,
      sway: sway,
      leftArm: b < 2 ? 0.8 : 4,
      rightArm: b < 2 ? 4 : 0.8,
      eyes: "happy",
      legMotion: "seaweed"
    });
    for (let i = 0; i < 2; i++) {
      const rise = (t * 1.75 + i * 1.5) % 3;
      const px = i === 0 ? 20 + rise * 3 : 142 - rise * 3;
      const cx = (px - 8) / 9 + sway;
      const cy = (-4 - rise * 12) / 9;
      const a = 1 - rise / 3.4;
      const c = "#ff9500";
      if (i === 0) {
        d.oval(cx - 0.8, cy + 0.3, 1.1, 0.8, c, a);
        d.px(cx + 0.1, cy - 1.1, 0.25, 1.6, c, a);
        d.px(cx + 0.35, cy - 1.1, 0.7, 0.3, c, a);
        d.px(cx + 0.8, cy - 0.8, 0.3, 0.5, c, a);
      } else {
        d.oval(cx - 1.3, cy + 0.5, 1.1, 0.8, c, a);
        d.oval(cx + 0.2, cy + 0.3, 1.1, 0.8, c, a);
        d.px(cx - 0.4, cy - 1.1, 0.25, 1.9, c, a);
        d.px(cx + 1.1, cy - 1.1, 0.25, 1.9, c, a);
        d.px(cx - 0.4, cy - 1.1, 1.75, 0.4, c, a);
      }
    }
  }
};