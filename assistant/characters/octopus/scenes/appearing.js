// appearing: the octopus rises out of the ground in 0.7 s, then waves its right arm until the end. The shadow on the ground grows as it rises.
scene = {
  seconds: 2,
  loop: false,
  about: "The octopus rises out of the ground in whole pixels, then waves its right arm.",
  covers: ["hand"],
  draw(t, k, d, creature, given) {
    const sunk = Math.max(0, 1 - t / 0.7);
    // shadow on the ground: drawn before the body and not sunk
    d.oval((16 + 50 * sunk) / 9, 9 - 3 / 9, (112 - 100 * sunk) / 9, 8 / 9, "#000000", 0.16);
    const o = { sink: sunk, legMotion: "still" };
    if (t >= 0.7) o.rightArm = Math.floor(t * 8) % 2 === 0 ? 0 : 1.5;
    creature(o);
  }
};