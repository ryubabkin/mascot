// Idle: it stands at rest, blinking, its ear and tail flicking by themselves; now and then it chews a little, as alpacas do.
scene = {
  seconds: 10,
  loop: true,
  about: "Idle: standing at rest, blinking, chewing now and then, an ear and the tail flicking.",
  draw(t, k, d, creature, given) {
    creature({ chew: t > 4 && t < 7.5 });
  }
};
