// Tower: it stacks coloured blocks beside itself, one more each stretch of the 9 s. Its right arm lifts on every 1.4 s beat to place a block while its eyes watch the stack. The tower wobbles after 78% and spills over after 86%.
scene = {
  seconds: 9,
  loop: false,
  about: "Stacks coloured blocks beside itself, wobbling and then toppling near the end.",
  covers: ["hand"],
  occasions: "a playful lull; building something step by step; something that failed; a near miss",
  draw(t, k, d, creature, given) {
    const past = Math.min(1, Math.max(0, k));
    creature({
      rightArm: (t % 1.4) < 0.5 ? 1.6 : 3,
      watch: [16, 5],
      legMotion: "twitch"
    });
    const colours = ["#ff3b30", "#ff9500", "#ffcc00", "#34c759", "#007aff", "#af52de"];
    const count = Math.min(6, Math.floor(past * 7.5));
    const falls = Math.floor(t / 30) % 2 === 0 && past > 0.86;
    for (let i = 0; i < count; i++) {
      const wobble = past > 0.78 ? Math.sin(t * 8) * 0.15 * i : 0;
      const x = falls ? 15.4 + i * 0.9 : 15.4 + wobble;
      const y = falls ? 7.9 - (i % 2) * 0.4 : 7.9 - i * 1.1;
      d.px(x, y, 1.2, 1.1, colours[i]);
      d.px(x, y, 1.2, 0.2, "#ffffff", 0.35);
    }
  }
};