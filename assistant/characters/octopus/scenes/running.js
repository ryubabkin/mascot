// Running: it runs on the spot in the direction given.dir, stepping nine times a second. Its body bobs, its arms swing in turn, and its eyes look where it is going. No props.
scene = {
  seconds: 6,
  loop: true,
  about: "The octopus runs in the direction it is facing: legs step, arms swing and stretch, body bobs, eyes look ahead.",
  draw(t, k, d, creature, given) {
    const dir = given.dir;
    const on = d.step(t, 9) % 2 === 0;
    creature({
      legs: "walk",
      dir: dir,
      bob: on ? 0.5 : 0,
      reach: on ? 0.9 : 0.2,
      leftArm: on ? 2 : 4,
      rightArm: on ? 4 : 2,
      look: [dir * 0.9, 0],
      blink: false
    });
  }
};