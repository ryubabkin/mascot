// Yawning: it shuts its eyes, stretches its neck up tall and yawns wide once, showing its tongue, then settles back.
scene = {
  seconds: 3.4,
  loop: false,
  about: "Eyes shut, neck stretched up tall, one big yawn.",
  covers: ["eyes"],
  draw(t, k, d, creature, given) {
    const up = t > 0.8 && t < 2.6;
    creature({ neck: up ? -1.2 : 0, ears: up ? "down" : "up", eyes: "yawning", mouth: "yawn", yawn: Math.min(1, Math.max(0, t / 3.4)) });
  }
};
