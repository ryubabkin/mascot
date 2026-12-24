// Sandcastle: it pats up a sand castle at its right, part by part, a bucket beside it. A red flag goes up on top, and it is pleased with it.
scene = {
  seconds: 9,
  when: "hot",
  loop: false,
  about: "Builds a sand castle beside it in stages, a flag on top at the end.",
  covers: ["hand"],
  occasions: "summer, the beach, holidays; missing summer in the cold; building something step by step",
  draw(t, k, d, creature, given) {
    const dig = Math.floor(t * 2.5) % 2 === 0, done = k > 0.9;
    creature({
      rightArm: done ? 1.4 : dig ? 3.8 : 4.4,
      ...(done ? { eyes: "happy", mouth: "smile" } : { watch: [16, 6] }),
      legMotion: "twitch"
    });
    const sand = "#edcc80", shade = "#cca659";
    // Each part is patted up from its foot, in steps.
    const rise = from => Math.round(Math.min(1, Math.max(0, (k - from) / 0.12)) * 4) / 4;
    const part = (x, foot, w, h, from, colour = sand) => { const up = h * rise(from); if (up > 0) d.px(x, foot - up, w, up, colour); };
    part(14.2, 9, 3.4, 1.6, 0.08);
    part(14.2, 7.4, 1, 1.4, 0.32);
    part(16.6, 7.4, 1, 1.4, 0.4);
    if (k > 0.52) { d.px(14.2, 5.7, 0.4, 0.3, shade); d.px(17.2, 5.7, 0.4, 0.3, shade); }
    part(15.3, 7.4, 1.2, 2.2, 0.56);
    part(15.6, 7.4, 0.6, 1, 0.68, shade);
    if (k > 0.82) {
      d.px(15.8, 3.6, 0.2, 1.6, "#332926");
      d.px(16, 3.6, 0.8 + (d.step(t, 4) % 2) * 0.2, 0.5, "#ff3b30");
    }
    d.px(12.6, 8, 1.2, 1, "#4d99f2");
  }
};
