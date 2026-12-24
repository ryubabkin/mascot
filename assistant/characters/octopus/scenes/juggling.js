// Juggling: three balls (red, blue, green) go over its head from hand to hand; each hand dips as a ball lands in it, and the eyes follow. In the last 6% of the seven seconds the balls drop.
scene = {
  seconds: 7,
  loop: false,
  about: "Juggling three balls overhead, eyes following them; the balls fall at the end.",
  covers: ["hand"],
  occasions: "a playful moment; several tasks at once; a busy, crowded day",
  draw(t, k, d, creature, given) {
    const a = t, at = i => a * 4.2 + i * 2 * Math.PI / 3;
    // A hand waits a little higher and dips as a ball comes down into it.
    const caught = side => [0, 1, 2].some(i => side * Math.cos(at(i)) > 0.93);
    creature({
      leftArm: caught(-1) ? 3 : 2.4,
      rightArm: caught(1) ? 3 : 2.4,
      watch: [8 + Math.sin(a * 4.2) * 4, -3],
      legMotion: "twitch"
    });
    const colours = ["#ff3b30", "#007aff", "#34c759"];
    const drop = k > 0.94 ? 6 * (k - 0.94) / 0.06 : 0;
    for (let i = 0; i < 3; i++) {
      d.px(7.4 + Math.cos(at(i)) * 7.3, 1.8 - Math.pow(Math.abs(Math.sin(at(i))), 1.6) * 6.4 + drop, 1.2, 1.2, colours[i]);
    }
  }
};
