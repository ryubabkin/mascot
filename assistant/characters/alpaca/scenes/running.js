// Running: it trots the way given.dir says, facing it, its feet stepping nine times a second, its body bobbing and its tail bouncing, eyes ahead.
scene = {
  seconds: 6,
  loop: true,
  about: "It trots the way it is going: feet stepping, body bobbing, tail bouncing, eyes ahead.",
  draw(t, k, d, creature, given) {
    const dir = given.dir === -1 ? -1 : 1, on = d.step(t, 9) % 2 === 0;
    creature({ legs: "walk", dir: dir, bob: on ? 0.5 : 0, tail: on ? 1 : 0.4, neck: on ? -0.3 : 0, look: [dir * 0.9, 0], blink: false });
  }
};
