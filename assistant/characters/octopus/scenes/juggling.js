// Juggling: the octopus stands and twitches its legs, hands swapping up and down five times a second, eyes following three balls (red, blue, green) that circle overhead. In the last 6% of the seven seconds the balls drop.
scene = {
  seconds: 7,
  loop: false,
  about: "Juggling three balls overhead, eyes following them; the balls fall at the end.",
  covers: ["hand"],
  occasions: "several Claude Code sessions or tasks at once; a busy, crowded day",
  draw(t, k, d, creature, given) {
    const a = t;
    const even = Math.floor(a * 5) % 2 === 0;
    creature({
      leftArm: even ? 3 : 4,
      rightArm: even ? 4 : 3,
      watch: [8 + Math.sin(a * 4.2) * 4, -3],
      legMotion: "twitch"
    });
    const colours = ["#ff3b30", "#007aff", "#34c759"];
    const drop = k > 0.94 ? 6 * (k - 0.94) / 0.06 : 0;
    for (let i = 0; i < 3; i++) {
      const ang = a * 4.2 + i * 2 * Math.PI / 3;
      d.px(7.4 + Math.cos(ang) * 6.6, 0.4 - Math.abs(Math.sin(ang)) * 5 + drop, 1.2, 1.2, colours[i]);
    }
  }
};