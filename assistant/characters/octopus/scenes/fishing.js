// Fishing (10 s pastime): it sits a little low and watches a bobber at the water on the right. From about 68% a fish bites and the bobber twitches. At 78% it yanks the rod up with its right arm and a fish dangles from the line.
scene = {
  seconds: 10,
  loop: false,
  about: "It fishes at the water on its right, a fish bites and the bobber jiggles, then it hauls up a catch.",
  covers: ["hand"],
  occasions: "a long wait for something to finish; a slow, uneventful stretch; a long-awaited result",
  draw(t, k, d, creature, given) {
    const p = k;
    const pulled = p > 0.78;
    creature({
      drop: 0.6,
      rightArm: pulled ? 1 : 3.5,
      ...(pulled ? { eyes: "happy", mouth: "smile" } : { watch: [17, 8] }),
      legMotion: "twitch"
    });

    const water = "#73a8eb";
    d.px(13.4, 8.4, 3.6, 0.8, water, 0.75);
    d.px(12.9, 8.7, 4.6, 0.4, water, 0.75);

    const tipY = pulled ? -5 : -1.6;
    const tipX = pulled ? 15.2 : 16.4;
    d.line([[15.2, (pulled ? 1.8 : 4.2) + 0.6], [tipX, tipY]], "#8c6133", 0.33);

    const bite = (p > 0.68 && !pulled) ? (d.step(t, 9) % 2) * 0.35 : Math.sin(t * 2.5) * 0.1;
    const endY = pulled ? -2.4 : 8.2 + bite;
    d.line([[tipX, tipY], [16.4, endY]], "#8e8e93", 0.11);

    if (pulled) {
      const flap = (d.step(t, 8) % 2) * 0.3;
      d.px(14.8, endY, 2, 1.1, "#ff9500");
      d.px(15.4, endY + 1.1, 0.8, 0.7 + flap, "#ff9500");
      d.px(15.2, endY + 0.25, 0.35, 0.35, "#1f1714");
    } else {
      d.px(15.9, 7.6 + bite, 1, 0.55, "#ff3b30");
      d.px(15.9, 8.15 + bite, 1, 0.45, "#ffffff");
    }
    if (p > 0.68 && !pulled) {
      d.px(14.8, 6.6, 0.35, 0.9, "#ff9500");
      d.px(14.8, 7.7, 0.35, 0.3, "#ff9500");
    }
  }
};