// error: the octopus stands with x-shaped eyes and twitching legs; no props, no sign.
scene = {
  seconds: 6,
  loop: true,
  about: "Error: the octopus stares with x eyes while its legs twitch.",
  covers: ["eyes"],
  draw(t, k, d, creature, given) {
    creature({ eyes: "cross", legMotion: "twitch" });
  }
};