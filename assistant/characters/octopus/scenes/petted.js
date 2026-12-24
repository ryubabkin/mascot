// petted: the octopus squats a little in time with the stroking, arms half raised, happy eyes, and three pink hearts rise and fade above it.
scene = {
  seconds: 8,
  loop: true,
  about: "Being petted: happy arched eyes, a small bounce, and hearts floating up.",
  covers: ["eyes"],
  draw(t, k, d, creature, given) {
    const s = Math.floor(t * 3);
    creature({
      drop: s % 2 === 0 ? 0.3 : 0,
      leftArm: 2.5,
      rightArm: 2.5,
      eyes: "happy",
      legMotion: "seaweed"
    });
    const rows = [
      ".##.##.",
      "#######",
      ".#####.",
      "..###..",
      "...#..."
    ];
    const cell = 0.2;
    for (let i = 0; i < 3; i++) {
      const rise = (t * 1.3 + i * 0.9) % 2.6;
      const sx = 40 + i * 40 + Math.sin(t * Math.PI + i) * 4;
      const cx = (sx - 8) / 9;
      const cy = (-8 - rise * 18) / 9;
      const alpha = Math.max(0, 1 - rise / 3);
      for (let r = 0; r < rows.length; r++) {
        for (let c = 0; c < rows[r].length; c++) {
          if (rows[r][c] === "#") {
            d.px(cx - 0.7 + c * cell, cy - 0.5 + r * cell, cell, cell, "#ff2d55", alpha);
          }
        }
      }
    }
  }
};