// Sleeping: the octopus stands with its arms hanging low and its eyes shut, its leg tips curling slowly. A small grey "z" and a larger "Z" sit still above its right side.
scene = {
  seconds: 6,
  loop: true,
  about: "Asleep: arms hanging, eyes shut, leg tips curling, with a small z and a bigger Z beside its head.",
  covers: ["eyes", "hand"],
  draw(t, k, d, creature, given) {
    creature({ leftArm: 4, rightArm: 4, eyes: "closed", legMotion: "curl" });
    const c = "#8e8e93";
    // small z, centred at (12.2, -1.1)
    d.px(11.7, -1.65, 1, 0.25, c);
    d.line([[12.7, -1.5], [11.7, -0.7]], c, 0.25);
    d.px(11.7, -0.8, 1, 0.25, c);
    // big Z, centred at (14, -3.1)
    d.px(13.25, -3.95, 1.5, 0.35, c);
    d.line([[14.7, -3.75], [13.3, -2.45]], c, 0.35);
    d.px(13.25, -2.6, 1.5, 0.35, c);
  }
};