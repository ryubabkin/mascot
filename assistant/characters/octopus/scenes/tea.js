// Tea (8 s pastime): a cup stands on the ground at the right. It dunks a biscuit in it from above, twice; the second time (40-62%) the biscuit breaks and half floats in the cup. It looks startled with a gasp and an orange "!" (62-80%), then watches the lost half.
scene = {
  seconds: 8,
  loop: false,
  about: "Dunks a biscuit in a cup of tea, the biscuit breaks, and the octopus gasps with a startled '!'.",
  covers: ["hand"],
  occasions: "mid-afternoon; a short break; a small slip or funny surprise",
  draw(t, k, d, creature, given) {
    const p = Math.min(1, Math.max(0, k));
    const startled = p > 0.62 && p < 0.8, broken = p > 0.62;
    const dunked = (p > 0.16 && p < 0.28) || (p > 0.4 && p < 0.62), arm = dunked ? 4.5 : 3.3;
    const hand = creature({
      rightArm: arm,
      legMotion: "curlTwitch",
      ...(startled ? { eyes: "startled", mouth: "gasp" } : { watch: [15, broken ? 8 : 6] })
    }).right;
    const paper = "#faf5e6", frame = "#332927", biscuit = "#d69e52", x = hand.x - 1.2, y = 6.9;
    // The tea, the biscuit going into it from the hand above, then the front of the cup.
    d.px(x + 0.2, y + 0.15, 2, 0.6, "#996633");
    d.px(hand.x - 0.45, arm + 1.8, 0.9, broken ? 0.7 : 1.7, biscuit);
    if (broken) d.px(hand.x - 0.8, y - 0.25 + (startled ? 0 : 0.2), 0.9, 0.6, biscuit);      // the other half floats
    d.px(x, y + 0.5, 2.4, 1.6, paper);
    d.box(x, y, 2.4, 2.1, frame, 0.25);
    if (startled) {
      d.px(hand.x - 0.3, -2.4, 0.55, 1.6, "#ff9500");
      d.px(hand.x - 0.3, -0.5, 0.55, 0.45, "#ff9500");
    }
  }
};
