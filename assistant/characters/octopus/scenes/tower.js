// Tower: every 1.2 s its right hand lifts a coloured block over the stack beside it and lets it go on top. The tower wobbles after 78%, topples after 86%, and it is startled.
scene = {
  seconds: 9,
  loop: false,
  about: "Stacks coloured blocks beside itself, wobbling and then toppling near the end.",
  covers: ["hand"],
  occasions: "a playful lull; building something step by step; something that failed; a near miss",
  draw(t, k, d, creature, given) {
    const colours = ["#ff3b30", "#ff9500", "#ffcc00", "#34c759", "#007aff", "#af52de"];
    const beat = 1.2, count = Math.min(6, Math.floor(t / beat)), within = (t % beat) / beat;
    const fall = Math.min(1, Math.max(0, (k - 0.86) / 0.05)), top = i => 7.9 - i * 1.1;
    // The next block is in its hand for the second half of each beat, goes over the stack and is let go onto it.
    const carries = count < 6 && within > 0.45, place = Math.max(0.3, Math.min(4.5, top(count) - 2.6));
    const hand = creature({
      rightArm: carries ? place : 3,
      ...(fall > 0 ? { eyes: "startled", mouth: "o" } : { watch: [16, Math.max(1, top(count))] }),
      legMotion: "twitch"
    }).right;
    const block = (x, y, i) => {
      d.px(x, y, 1.2, 1.1, colours[i]);
      d.px(x, y, 1.2, 0.2, "#ffffff", 0.35);
    };
    for (let i = 0; i < count; i++) {
      const wobble = k > 0.78 ? Math.sin(t * 8) * 0.15 * i : 0;
      block(d.between(15.4 + wobble, 15.4 + i * 0.9, fall), d.between(top(i), 7.9 - (i % 2) * 0.4, fall * fall), i);
    }
    if (carries) {
      const let_go = Math.max(0, (within - 0.85) / 0.15), y = Math.min(top(count), hand.y + 0.5);
      block(d.between(hand.x - 0.6, 15.4, let_go), d.between(y, top(count), let_go * let_go), count);
    }
  }
};
