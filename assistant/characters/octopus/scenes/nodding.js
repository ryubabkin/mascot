// Nodding: it says "yes" with three friendly nods. From 0.2 s to 1.9 s its body and face dip and come back up three times, in steps, its eyes looking down with each dip and smiling at the user between; then it stands as in idle. No props.
scene = {
  seconds: 2.2,
  loop: false,
  about: "nods yes",
  draw(t, k, d, creature, given) {
    const on = t > 0.2 && t < 1.9, down = on && (t - 0.2) % 0.56 < 0.28;
    creature(on ? { drop: down ? 0.8 : 0, look: [0, down ? 0.9 : 0], eyes: down ? "open" : "happy", mouth: "smile", blink: false, legMotion: "still" } : { blink: false });
  }
};
