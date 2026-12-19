// Searching: the octopus holds its right arm by the handle with its legs nearly still, while a magnifying glass sweeps side to side in front of its head: a blue lens, a dark frame, a glint, the magnified eye and a handle.
scene = {
  seconds: 6,
  loop: true,
  about: "Searching: a magnifying glass sweeps side to side over its head with the handle in its right hand.",
  covers: ["hand"],
  draw(t, k, d, creature, given) {
    const { left } = creature({ leftArm: 4.5, legMotion: "still" });
    const frame = "#332927", blue = "#9eccff", dark = "#1f1714";
    const sweep = [0, 0.6, 1.2, 0.6, 0, -0.6][d.step(t, 5) % 6];
    const x = 2.4 - sweep, y = 0.8;
    d.px(x + 0.6, y + 0.6, 3.2, 3.2, blue, 0.55);
    d.px(x + 0.8, y, 2.8, 0.6, frame);
    d.px(x + 0.8, y + 3.8, 2.8, 0.6, frame);
    d.px(x, y + 0.8, 0.6, 2.8, frame);
    d.px(x + 3.8, y + 0.8, 0.6, 2.8, frame);
    for (const [dx, dy] of [[0.4, 0.4], [3.4, 0.4], [0.4, 3.4], [3.4, 3.4]]) {
      d.px(x + dx, y + dy, 0.6, 0.6, frame);
    }
    d.px(x + 1.2, y + 1.1, 0.8, 0.5, "#ffffff");
    d.px(x + 1.9, y + 1.7, 0.9, 1.6, dark);
    // Join the moving rim to the hand without changing the lens sweep.
    const start = x + 0.8, steps = Math.max(1, Math.ceil((start - left.x) / 0.7));
    for (let i = 0; i <= steps; i++) {
      const u = i / steps;
      d.px(start + (left.x - start) * u - 0.4, y + 3.2 + (left.y - y - 3.2) * u, 0.8, 0.8, frame);
    }
  }
};