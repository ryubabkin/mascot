// Sandcastle: the octopus watches a sand castle build up at its right, a bucket beside it. The right arm digs in a slow two-step, and a red flag goes up on top at the end.
scene = {
  seconds: 9,
  when: "hot",
  loop: false,
  about: "Builds a sand castle beside it in stages, a flag on top at the end.",
  covers: ["hand"],
  occasions: "summer, the beach, holidays; missing summer in the cold; building something step by step",
  draw(t, k, d, creature, given) {
    const dig = Math.floor(t * 2.5) % 2 === 0;
    creature({
      rightArm: dig ? 3.8 : 4.4,
      watch: [16, 5],
      legMotion: "twitch"
    });
    const sand = "#edcc80", dark = "#a6a659";
    const shade = "#cca659";
    if (k > 0.1) d.px(14.2, 7.4, 3.4, 1.6, sand);
    if (k > 0.35) {
      d.px(14.2, 6, 1, 1.4, sand);
      d.px(16.6, 6, 1, 1.4, sand);
      d.px(14.2, 5.7, 0.4, 0.3, shade);
      d.px(17, 5.7, 0.4, 0.3, shade);
    }
    if (k > 0.6) {
      d.px(15.3, 5.2, 1.2, 2.2, sand);
      d.px(15.6, 6.4, 0.6, 1, shade);
    }
    if (k > 0.82) {
      d.px(15.8, 3.6, 0.2, 1.6, "#332926");
      d.px(16, 3.6, 0.8, 0.5, "#ff3b30");
    }
    d.px(12.6, 8, 1.2, 1, "#4d99f2");
  }
};