// Snowman (9 s pastime): the octopus rolls a snowman beside it on the right. The bottom ball grows, then the middle ball, then the head with eyes, then a carrot nose. Snow falls throughout. It wears a winter cap and watches the work. The right arm pats in turn, and the left arm goes up at the end.
scene = {
  seconds: 9,
  when: "cold",
  loop: false,
  about: "Builds a snowman beside it while snow falls, wearing a winter cap.",
  covers: ["head", "hand"],
  occasions: "snow falling or lying outside; a frosty day; the winter holidays",
  draw(t, k, d, creature, given) {
    const frame = "#332927";
    const snow = "#ffffff";
    creature({
      leftArm: k > 0.85 ? 1 : 3,
      rightArm: d.step(t, 2) % 2 === 0 ? 3.6 : 4.2,
      ...(k > 0.85 ? { eyes: "happy", mouth: "smile" } : { watch: [16, 5] }),
      legMotion: "twitch"
    });

    if (k > 0.05) {
      const r = d.between(0.4, 2.4, (k - 0.05) / 0.3);
      d.oval(16.2 - r / 2, 9 - r, r, r, snow);
    }
    // each ball grows where it is patted on, standing on the one below
    if (k > 0.38) { const r = d.between(0.4, 1.8, (k - 0.38) / 0.1); d.oval(16.2 - r / 2, 6.9 - r, r, r, snow); }
    if (k > 0.6) {
      const r = d.between(0.3, 1.3, (k - 0.6) / 0.08);
      d.oval(16.2 - r / 2, 5.1 - r, r, r, snow);
    }
    if (k > 0.7) {
      d.px(15.9, 4.2, 0.2, 0.2, frame);
      d.px(16.4, 4.2, 0.2, 0.2, frame);
    }
    if (k > 0.8) d.px(16.8, 4.5, 0.7, 0.25, "#ff9500");
    for (let i = 0; i < 6; i++) {
      const fall = (t * 1.2 + i * 1.5) % 10;
      d.px((i * 5) % 17, -3 + fall, 0.35, 0.35, snow);
    }

    // the winter cap
    const wool = "#3973b8", trim = "#8cbae6";
    d.px(3.4, -1.9, 9.2, 1.4, wool);
    d.px(4.6, -2.5, 6.8, 0.7, wool);
    d.px(2.8, -0.6, 10.4, 1.1, trim);
    for (let i = 0; i < 5; i++) d.px(3.5 + i * 2.1, -0.6, 0.45, 1.1, wool, 0.35);
    d.px(7, -3.7, 2, 1.3, trim);
  }
};