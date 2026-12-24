// Nodding: it says "yes" with three friendly nods. From 0.2 s to 1.9 s it bows its head on its neck and lifts it again three times, in steps, ears perked and a smile; then it stands as in idle. No props.
scene = {
  seconds: 2.2,
  loop: false,
  about: "nods yes",
  draw(t, k, d, creature, given) {
    const on = t > 0.2 && t < 1.9, down = on && (t - 0.2) % 0.56 < 0.28;
    creature(on ? { neck: down ? 1.2 : 0, ears: "perk", eyes: down ? "open" : "happy", look: [0, down ? 0.6 : 0], mouth: "smile", blink: false } : { blink: false });
  }
};
