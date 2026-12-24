// Kite: the octopus holds its right arm up, swaying, and watches a red kite bobbing in the wind. A string runs from its raised hand to the kite, which has a coloured tail.
scene = {
  seconds: 9,
  loop: false,
  about: "It flies a red kite on a string from its raised right hand, watching it bob in the wind.",
  covers: ["hand"],
  occasions: "daytime, best with wind; a wish for fresh air; a weekend or a day off",
  draw(t, k, d, creature, given) {
    const w = t * Math.PI * 2 / 9;      // whole swings in the 9 s, so it can go round
    const hand = creature({
      leftArm: 0.8 + Math.sin(w * 3) * 0.3,
      watch: [1, -6],
      legMotion: "seaweed"
    }).left;
    const ax = 2.5 + Math.sin(w * 2) * 1.2;
    const ay = -7 + Math.sin(w * 3) * 0.6;
    // string: quadratic curve from the hand to the kite's bottom
    const p0 = [hand.x, hand.y], c = [-0.5, -3], p2 = [ax, ay + 1.6];
    const pts = [];
    for (let i = 0; i <= 24; i++) {
      const s = i / 24, m = 1 - s;
      pts.push([
        m * m * p0[0] + 2 * m * s * c[0] + s * s * p2[0],
        m * m * p0[1] + 2 * m * s * c[1] + s * s * p2[1]
      ]);
    }
    d.line(pts, "#8e8e93", 0.11);
    // kite body: a diamond, drawn in thin slices
    for (let j = 0; j < 32; j++) {
      const dy = -1.6 + j * 0.1;
      const mid = dy + 0.05;
      const hw = 1.1 * (1 - Math.abs(mid) / 1.6);
      d.px(ax - hw, ay + dy, 2 * hw, 0.11, "#e64d59");
    }
    // tail
    const cols = ["#ffcc00", "#007aff", "#34c759"];
    for (let i = 0; i < 3; i++) {
      d.px(ax - 0.2 + Math.sin(w * 6 + i) * 0.3, ay + 1.8 + i * 0.6, 0.4, 0.3, cols[i]);
    }
  }
};