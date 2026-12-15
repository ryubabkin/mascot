// listening: arms raised (2), tall alert eyes, curling legs; five bars above the head bounce like a sound meter.
scene = {
  seconds: Math.PI * 2,
  loop: true,
  about: "Listening: arms up, tall alert eyes, and five body-coloured level bars bouncing above its head.",
  covers: ["hand"],
  draw(t, k, d, creature, given) {
    creature({
      leftArm: 2,
      rightArm: 2,
      eyes: "alert",
      legMotion: "curl"
    });
    for (let i = 0; i < 5; i++) {
      const h = 0.6 + Math.abs(Math.sin(t * 7 + i * 1.3)) * 1.8;
      d.px(4.5 + i * 1.5, -1.4 - h, 0.8, h, "#a8473a");
    }
  }
};