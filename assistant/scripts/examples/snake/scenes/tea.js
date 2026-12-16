// Has a cup of tea. Sprig lifts a steaming cup on the hooked tip of its tail and leans in for a sip, but the tea is
// too hot: wide eyes, tongue out, a "!". It waits, squinting at the steam, then sips in a steady rhythm, eyes
// shut. At the end the cup is drained and it fans its hood in a happy little glow.
scene = { seconds: 9, about: "has a cup of tea: too hot at first, then sips it happily", occasions: "mid-afternoon; a short break; a small slip or funny surprise",
  draw(t, k, d, creature) {
    const lift = k < 0.12, firstSip = k >= 0.12 && k < 0.22, hot = k >= 0.22 && k < 0.4, wait = k >= 0.4 && k < 0.6;
    const sipping = k >= 0.6 && k < 0.88, done = k >= 0.88;
    const sip = sipping && d.step(t, 1 / 0.8) % 2 === 1;
    const pose = { tail: lift ? d.between(0, 1, k / 0.12) : 1, curl: 1, look: [0.8, 0.3], tongue: 0 };
    if (firstSip) Object.assign(pose, { lean: 0.8, eyes: "closed", mouth: "o" });
    if (hot) Object.assign(pose, { lean: 0.1, rear: 0.4, eyes: "wide", mouth: "open", tongue: d.step(t, 6) % 2 ? 1 : 0.6, look: [0.8, 0] });
    if (wait) Object.assign(pose, { lean: 0.3, eyes: "squint", look: [0.9, 0.2] });
    if (sipping) Object.assign(pose, { lean: sip ? 0.8 : 0.3, eyes: sip ? "closed" : "open", tongue: sip ? 0.7 : 0 });
    if (done) Object.assign(pose, { lean: 0.2, rear: 0.5, eyes: "happy", mouth: "smile", flare: 0.6 });
    const p = creature(pose);
    const x = p.tailTip.x - 2.7, y = p.tailTip.y - 0.4;                                                      // the cup hangs by its handle on the tail hook
    const level = sipping ? d.between(0.5, 1.3, (k - 0.6) / 0.28) : done ? 1.6 : 0.3;
    d.px(x, y, 2.4, 2, "#f7f3e8"); d.box(x, y, 2.4, 2, "#3a2e26");
    if (level < 1.6) d.px(x + 0.25, y + 0.25 + level * 0.7, 1.9, 0.45, "#b0682e");                         // the tea, going down
    d.px(x + 2.4, y + 0.4, 0.5, 0.3, "#3a2e26"); d.px(x + 2.7, y + 0.4, 0.3, 1, "#3a2e26"); d.px(x + 2.4, y + 1.1, 0.5, 0.3, "#3a2e26");
    const wisps = k < 0.4 ? 3 : k < 0.6 ? 2 : sipping ? 1 : 0;                                              // steam thins as it cools
    for (let i = 0; i < wisps; i++) { const rise = (t * 1.5 + i * 0.8) % 2.4; d.px(x + 0.5 + i * 0.6 + Math.sin(t * 4 + i) * 0.25, y - 0.6 - rise, 0.35, 0.6, "#9a9a9a", 0.8 - rise * 0.3); }
    if (hot) { d.px(p.top.x + 1.2, p.top.y - 2.6, 0.5, 1.5, "#f59e0b"); d.px(p.top.x + 1.2, p.top.y - 0.8, 0.5, 0.5, "#f59e0b"); }   // "!"
    if (done) for (let i = 0; i < 3; i++) { const a = t * 3 + i * 2.1; d.px(p.top.x - 1 + i * 1.4, p.top.y - 1.2 + Math.sin(a) * 0.4, 0.3, 0.3, "#fde68a", 0.6 + 0.4 * Math.sin(a)); }
  } };