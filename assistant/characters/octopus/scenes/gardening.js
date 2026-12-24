// Gardening (9 s, once): the octopus watches a small plot at its right. It digs with a trowel for the first third, a seed drops, then a sprout grows with two leaves and a pink flower.
scene = {
  seconds: 9,
  loop: false,
  about: "Digs a small plot with a trowel, drops a seed, and watches a sprout grow into a flower.",
  covers: ["hand"],
  occasions: "a calm daytime stretch; a mild morning; spring; a new project or a first day",
  draw(t, k, d, creature, given) {
    const p = k;
    const dig = Math.floor(t * 4) % 2 === 0 ? 0.6 : 0;
    creature({
      rightArm: p < 0.35 ? 3.6 + dig : p < 0.45 ? 3.6 : 3,
      ...(p > 0.85 ? { eyes: "happy", mouth: "smile" } : { watch: [16, 7] }),
      legMotion: "twitch"
    });
    const soil = "#734d33", leaf = "#59b359", frame = "#332926", gray = "#8e8e93";
    d.px(14.4, 8.6, 3, 0.6, soil);
    if (p < 0.35) {
      d.px(15.2, 5.4 + dig, 0.4, 2.2, frame);      // the handle, from its hand
      d.px(14.9, 7.6 + dig, 1, 0.7, gray);
    }
    if (p > 0.38 && p < 0.45) {
      d.px(15.7, 5.6 + (p - 0.38) / 0.07 * 2.8, 0.35, 0.35, leaf);      // the seed, from its hand to the soil
    }
    if (p > 0.45) {
      const grow = Math.min(1, (p - 0.45) / 0.4);
      d.px(15.8, 8.6 - 2.4 * grow, 0.3, 2.4 * grow, leaf);
      if (grow > 0.5) {
        d.px(15, 7.2 - (grow - 0.5) * 2, 0.8, 0.45, leaf);
        d.px(16.1, 7.5 - (grow - 0.5) * 2, 0.8, 0.45, leaf);
      }
      if (grow >= 1) {
        d.px(15.6, 5.6, 0.7, 0.7, "#ff2d55");
      }
    }
  }
};