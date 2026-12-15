// Working: the octopus taps with its two arms in turn (three steps a second), legs only twitch lightly; no props are drawn.
scene = {
  seconds: 6,
  loop: true,
  about: "Working: arms tap alternately, legs rest still.",
  covers: ["hand"],
  draw(t, k, d, creature, given) {
    const s = Math.floor(t * 3);
    const even = s % 2 === 0;
    creature({
      leftArm: even ? 3 : 4,
      rightArm: even ? 4 : 3,
      legMotion: "still"
    });
  }
};