// coding: the octopus sits low (drop 0.9) behind a laptop seen from behind and types in bursts: 4.6 s of alternating key taps with eyes on the screen, then a 1.4 s pause with eyes looking up. Small blue "{ }" glyphs rise and fade beside it, alternating sides every 2.4 s.
scene = {
  seconds: 12,
  loop: true,
  about: "Sits behind a laptop and types in bursts; blue braces float up beside it.",
  covers: ["hand"],
  draw(t, k, d, creature, given) {
    const burst = (t % 6) < 4.6;
    const key = Math.floor(t * 8) % 2 === 0;
    creature({
      drop: 0.9,
      leftArm: 4.2 + (burst && key ? 0.6 : 0),
      rightArm: 4.2 + (burst && !key ? 0.6 : 0),
      hold: 3,
      look: [0, burst ? 0.3 : -0.8],
      legMotion: "still"
    });

    const blue = "#9eccff", frame = "#332926";
    const metal = "#c7c9d1", shade = "#8c8f99", light = "#e6e8ed";
    d.px(3.3, 5.3, 9.4, 0.25, blue, 0.55);
    d.px(3.5, 5.5, 9, 0.2, light);
    d.px(3.2, 5.7, 9.6, 2.75, metal);
    d.px(3.2, 8.25, 9.6, 0.2, shade);
    d.px(3.5, 8.45, 9, 0.3, frame);

    const apple = [".......##....", "......##.....", ".............", "..###...###..", ".###########.", "##########...", "#########....", "#########....",
                   "##########...", "############.", ".###########.", "..#########..", "...###.###..."];
    const dot = 0.16;
    for (let r = 0; r < apple.length; r++) {
      for (let c = 0; c < apple[r].length; c++) {
        if (apple[r][c] === "#") d.px(8 - 6.5 * dot + c * dot, 5.95 + r * dot, dot, dot, "#575963");
      }
    }

    const rise = (t % 2.4) / 2.4, fade = 1 - rise;
    const x = Math.floor(t / 2.4) % 2 === 0 ? 0.2 : 13.6;
    const y = -0.2 - rise * 3;
    d.px(x + 0.5, y, 0.5, 0.4, blue, fade);
    d.px(x, y + 0.4, 0.5, 1.2, blue, fade);
    d.px(x + 0.5, y + 1.6, 0.5, 0.4, blue, fade);
    d.px(x + 1.4, y, 0.5, 0.4, blue, fade);
    d.px(x + 1.9, y + 0.4, 0.5, 1.2, blue, fade);
    d.px(x + 1.4, y + 1.6, 0.5, 0.4, blue, fade);
  }
};