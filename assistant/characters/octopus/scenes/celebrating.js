// Celebrating: the octopus jumps for joy, hopping 0, 0.7, 1, 0.7 units eight steps a second with its legs tucked and kicking. Both arms are raised, the eyes are happy arches, and 22 pieces of confetti in six colours fall to the ground around it.
scene = {
  seconds: 6,
  loop: false,
  about: "Jumping for joy with raised arms and happy eyes while confetti falls",
  covers: ["hand"],
  draw(t, k, d, creature, given) {
    const hops = [0, 0.7, 1, 0.7];
    creature({
      legs: "cheer",
      hop: hops[Math.floor(t * 8) % 4],
      jumpTop: 1,
      leftArm: 1,
      rightArm: 1,
      eyes: "happy"
    });
    const colours = ["#ff9500", "#007aff", "#ff2d55", "#34c759", "#ffcc00", "#af52de"];
    for (let i = 0; i < 22; i++) {
      const fall = (t * (2.2 + (i % 3) * 0.6) + i * 1.7) % 13.4;      // down to the ground
      d.px(0.4 + ((i * 7) % 15), -5 + fall, 0.55, 0.55, colours[i % colours.length]);
    }
  }
};