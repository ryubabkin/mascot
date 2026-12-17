// Sitting (9 s pastime): it lowers to a half crouch, sits with its six legs out in front kicking in turns and its arms hanging low, then stands up again. Nothing else is drawn.
scene = {
  seconds: 9,
  loop: false,
  // It sits down in its first 0.74 s and gets up in its last 0.67 s: between them the body goes round while it stays.
  stages: { enter: 0.74, exit: 0.67 },
  looksAround: true,     // nothing in hand: its eyes may follow the pointer
  about: "The octopus sits down, kicks its legs in turns, then gets up again.",
  occasions: "the neutral choice when resting; a pause; the user away a short while",
  draw(t, k, d, creature, given) {
    const transition = k < 0.08 || k > 0.92;
    creature({
      drop: transition ? 0.9 : 1.8,
      legs: transition ? "stand" : "sit",
      kick: Math.floor(t * 2.5) % 2,
      leftArm: 4.5,
      rightArm: 4.5,
      legMotion: "still"
    });
  }
};