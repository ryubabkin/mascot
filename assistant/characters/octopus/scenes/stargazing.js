// Stargazing (10 s): it sits on the ground, gazing up at twinkling stars. A shooting star streaks across at about 55-70%, and its right arm points up from 62% to 80%, with the eyes following it across. It stands up a little (drop 0.9) at the start and end.
scene = {
  seconds: 10,
  when: "night",
  loop: false,
  // It sits down in its first 0.81 s and gets up in its last 0.74 s: between them the body goes round while it stays.
  stages: { enter: 0.81, exit: 0.74 },
  about: "Sits and gazes at twinkling stars; a shooting star streaks past and it points up at it.",
  covers: ["hand"],
  occasions: "a clear night; late evening near the day's end; talk of space",
  draw(t, k, d, creature, given) {
    const p = k;
    const sit = !(p < 0.08 || p > 0.92);
    creature({
      drop: sit ? 1.8 : 0.9,
      legs: sit ? "sit" : "stand",
      kick: Math.floor(t * 2.5) % 2,
      leftArm: 4.4,
      rightArm: (p > 0.62 && p < 0.8) ? 0.6 : 4.4,
      eyes: "gaze",
      look: [p > 0.55 && p < 0.7 ? (9 - (p - 0.55) / 0.15 * 14) / 8 : 0, 0],      // after the shooting star,
      legMotion: "still"
    });
    const stars = [[1, -5], [5, -6.5], [9.5, -5.6], [13.5, -6.8], [16, -4.4], [3, -3.2]];
    for (let i = 0; i < stars.length; i++) {
      const on = Math.sin(t * 2 + i * 1.7) > -0.4;
      d.px(stars[i][0], stars[i][1], 0.45, 0.45, "#ffcc00", on ? 1 : 0.35);
    }
    if (p > 0.55 && p < 0.7) {
      const q = (p - 0.55) / 0.15;
      for (let n = 0; n < 4; n++) {
        d.px(17 - q * 14 + n * 0.6, -7 + q * 3 - n * 0.15, 0.5, 0.35, "#ffffff", 1 - n * 0.25);
      }
    }
  }
};