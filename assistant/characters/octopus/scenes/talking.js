// Talking: the octopus bobs up a third of a unit every other step (three steps a second) while its legs sway like seaweed. Nothing else is drawn.
scene = {
  seconds: 6,
  loop: true,
  about: "Talking: it bobs in little steps while its legs sway like seaweed.",
  draw(t, k, d, creature, given) {
    const s = Math.floor(t * 3);
    creature({
      bob: s % 2 === 0 ? 1 / 3 : 0,
      legMotion: "seaweed"
    });
  }
};