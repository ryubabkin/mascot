// Asking: the octopus stands with its legs rippling in a wave while its right arm bobs between raised (0) and 1 three times a second (s = floor(t*3), even steps up). An orange "!" is drawn above its head from rectangles.
scene = {
  seconds: 6,
  loop: true,
  about: "Right arm waves up and down in steps while an orange ! floats over the head",
  covers: ["hand"],
  draw(t, k, d, creature, given) {
    const s = Math.floor(t * 3);
    creature({
      rightArm: s % 2 === 0 ? 0 : 1,
      legMotion: "wave"
    });
    const orange = "#ff9500";
    d.px(7.45, -4.0, 1.1, 1.7, orange);
    d.px(7.45, -1.85, 1.1, 0.7, orange);
  }
};