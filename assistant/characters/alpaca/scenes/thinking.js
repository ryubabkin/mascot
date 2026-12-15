// Thinking: facing left, it lifts its head a little and glances up, from one side to the other once a second, chewing it over. Three tan dots build up over its back.
scene = {
  seconds: 8,
  loop: true,
  about: "Looks up, glancing side to side and chewing it over, while three dots build up over its back.",
  draw(t, k, d, creature, given) {
    const s = Math.floor(t * 3);
    const side = Math.floor(s / 3) % 2 === 0 ? 0.5 : -0.5;
    creature({ facing: -1, neck: -0.5, look: [side, -0.8], chew: true });
    if (given && given.sign) return;      // a sign takes the dots' place
    for (let i = 0; i < 3; i++) {
      if (s % 4 > i) d.px(12.4 - i * 2, -1.8 - i * 0.6, 1, 1, "#d8b48c");
    }
  }
};
