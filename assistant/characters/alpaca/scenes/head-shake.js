// Head shake: it says "no", a little sorry. From 0.25 s to 1.75 s, its head a little bowed and its ears down, it sways left and right three times, in steps, its eyes turned the way it sways and a small frown; then it stands as in idle. No props.
scene = {
  seconds: 2.2,
  loop: false,
  about: "shakes its head no",
  draw(t, k, d, creature, given) {
    const on = t > 0.25 && t < 1.75, side = Math.floor((t - 0.25) / 0.25) % 2 === 0 ? -1 : 1;
    creature(on ? { neck: 0.4, sway: side * 0.7, ears: "down", look: [side * 0.8, 0], mouth: "frown", blink: false } : { blink: false });
  }
};
