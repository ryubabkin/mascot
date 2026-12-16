// Drawing (8 s): it sketches a heart on a sheet on its knees with a pencil, then holds the picture up.
// Until 75% the sheet rests low, the right hand scribbles and the eyes watch the paper, and the heart is drawn row by row.
// After 75% both arms go up, the sheet is held above its head with the finished heart, and it looks up at it.
scene = {
  seconds: 8,
  loop: false,
  about: "Draws a heart on a sheet with a pencil, then holds the picture up.",
  covers: ["hand"],
  occasions: "the user drawing or designing; after thanks or a stroke; a free weekend hour",
  draw(t, k, d, creature, given) {
    const p = k;
    const up = p > 0.75;
    const frame = "#332926", paper = "#faf5e6";
    creature({
      leftArm: up ? 0.8 : 4,
      rightArm: up ? 0.8 : 3.6 + (Math.floor(t * 6) % 2 === 0 ? 0.3 : 0),
      watch: up ? [8, -2] : [6, 7],
      legMotion: "curl"
    });
    const sx = up ? 4.5 : 3.8, sy = up ? -4.5 : 4.6;
    d.px(sx, sy, 6.4, 4, paper);
    d.box(sx, sy, 6.4, 4, frame, 0.2);
    const heart = [".#.#.", "#####", "#####", ".###.", "..#.."];
    const drawn = up ? 1 : p / 0.75;
    for (let r = 0; r < heart.length; r++) {
      if (!(r < drawn * 5)) continue;
      for (let c = 0; c < heart[r].length; c++) {
        if (heart[r][c] === "#") d.px(sx + 1.7 + c * 0.6, sy + 0.8 + r * 0.55, 0.6, 0.55, "#ff3b30");
      }
    }
    if (!up) {
      d.px(14.6, 3.8, 0.45, 2, "#fac740");
      d.px(14.6, 5.8, 0.45, 0.4, frame);
    }
  }
};