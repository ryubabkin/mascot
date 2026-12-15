// Thinking: the octopus glances up, switching between the upper right and upper left once a second, while its legs twitch. Three coral dots rise one after another above its head (0 to 3 dots, repeating every 4/3 s).
scene = {
  seconds: 8,
  loop: true,
  about: "Looks up and glances side to side while three dots build up above its head.",
  draw(t, k, d, creature, given) {
    const s = Math.floor(t * 3);
    const side = Math.floor(s / 3) % 2 === 0 ? 0.5 : -0.5;
    const over = creature({
      look: [side, -0.8],
      legMotion: "twitch"
    }).over;
    // The dots float over its head, or over the hat it wears; a sign over its head takes their place.
    if (given && given.sign) return;
    for (let i = 0; i < 3; i++) {
      if (s % 4 > i) d.px(over.x - 2.5 + i * 2, over.y - 1.2, 1, 1, "#a8473a");
    }
  }
};