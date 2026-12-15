// Tired: facing left, it droops low, head hung and ears flat, heavy lids blinking, under a nearly empty battery whose red sliver blinks over its back.
scene = {
  seconds: 12,
  loop: true,
  about: "Tired: drooping, head hung, ears flat, heavy lids, under a nearly empty battery that blinks.",
  covers: ["eyes"],
  draw(t, k, d, creature, given) {
    creature({ facing: -1, drop: 0.7, neck: 1, ears: "down", eyes: "tired", tail: 0 });
    const f = "#332927", x = 9.4, y = -2.4;   // the battery's nub points the way it faces
    d.px(x, y, 3.6, 0.35, f); d.px(x, y + 1.5, 3.6, 0.35, f);
    d.px(x, y, 0.35, 1.8, f); d.px(x + 3.25, y, 0.35, 1.8, f);
    d.px(x - 0.45, y + 0.4, 0.45, 1, f);
    if (Math.floor(t * 1.5) % 2 === 0) d.px(x + 2.2, y + 0.55, 0.8, 0.75, "#ff3b30");
  }
};
