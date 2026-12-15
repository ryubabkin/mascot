// Searching: it holds a magnifying glass by the handle in its mouth and sweeps it from side to side, raising and lowering its head, its eyes on the lens.
scene = {
  seconds: 6,
  loop: true,
  about: "Searching: a magnifying glass held in its mouth sweeps up and down in front of it as it looks.",
  covers: ["hand"],
  draw(t, k, d, creature, given) {
    const step = d.step(t, 4) % 6, neck = [0, 0.6, 1.2, 1.8, 1.2, 0.6][step];
    const p = creature({ neck: neck, look: [0.8, 0.2], ears: "perk" });
    const frame = "#332927", blue = "#9eccff";
    const x = p.mouth.x + 2.2, y = p.mouth.y - 1.4;
    for (let i = 0; i < 3; i++) d.px(p.mouth.x - 0.1 + i * 0.6, p.mouth.y + 0.1 - i * 0.35, 0.7, 0.4, frame);   // the handle
    d.px(x + 0.4, y + 0.4, 2.4, 2.4, blue, 0.55);
    d.px(x + 0.6, y, 2, 0.4, frame); d.px(x + 0.6, y + 2.8, 2, 0.4, frame);
    d.px(x, y + 0.6, 0.4, 2, frame); d.px(x + 2.8, y + 0.6, 0.4, 2, frame);
    d.px(x + 0.3, y + 0.3, 0.4, 0.4, frame); d.px(x + 2.5, y + 0.3, 0.4, 0.4, frame); d.px(x + 0.3, y + 2.5, 0.4, 0.4, frame); d.px(x + 2.5, y + 2.5, 0.4, 0.4, frame);
    d.px(x + 0.8, y + 0.8, 0.6, 0.4, "#ffffff");
  }
};
