// Exercising: the octopus squats up and down, arms up with dumbbells, then sweats after 40% of the pastime.
scene = {
  seconds: 8,
  loop: false,
  about: "It does squats with a dumbbell in each hand and starts to sweat.",
  covers: ["hand"],
  looksAround: true,     // its hands do the work: its eyes may follow the pointer
  occasions: "hours at the desk without a break; morning; energy to spare; talk of sport or health",
  draw(t, k, d, creature, given) {
    const a = t;
    const past = Math.min(1, Math.max(0, k));
    const squat = Math.floor(a * 2) % 2 === 1;
    const frame = "#332926";
    const blue = "#9eccff";
    const dr = squat ? 1 : 0;

    creature({
      drop: squat ? 1 : 0,
      leftArm: squat ? 4 : 0.5,
      rightArm: squat ? 4 : 0.5,
      legMotion: "twitch"
    });

    const height = (squat ? 4.0 : 0.5) + 0.7;
    for (const x of [-0.4, 14.4]) {
      d.px(x, height + dr, 2.8, 0.45, frame);
      for (const end of [x, x + 2.2]) {
        d.px(end, height - 0.55 + dr, 0.6, 1.55, frame);
      }
    }

    if (past > 0.4) {
      for (let i = 0; i < 2; i++) {
        d.px(i === 0 ? 1.2 : 14.4, -0.6 + ((a * 1.8 + i * 0.6) % 2), 0.5, 0.8, blue);
      }
    }
  }
};