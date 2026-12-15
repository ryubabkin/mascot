// Talking: it bobs a third of a unit every other step, three steps a second, its small mouth opening and shutting in time.
scene = {
  seconds: 6,
  loop: true,
  about: "Talking: it bobs in little steps while its mouth opens and shuts.",
  draw(t, k, d, creature, given) {
    const s = Math.floor(t * 3);
    creature({ bob: s % 2 === 0 ? 1 / 3 : 0, mouth: s % 4 === 1 ? "none" : s % 2 === 0 ? "o" : "smile" });
  }
};
