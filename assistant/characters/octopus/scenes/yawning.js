// Yawning: the octopus shuts its eyes and yawns wide once. Both arms stretch up from 0.8 s to 2.6 s, then drop. The mouth opens to its widest at the middle, showing the tongue, and closes again. Its legs curl gently. There are no props.
scene = {
  seconds: 3.4,
  loop: false,
  about: "Eyes shut, arms stretched up, one big yawn.",
  covers: ["eyes", "hand"],
  draw(t, k, d, creature, given) {
    const arms = (t > 0.8 && t < 2.6) ? 0.5 : 3;
    creature({
      leftArm: arms,
      rightArm: arms,
      eyes: "yawning",
      mouth: "yawn",
      yawn: Math.min(1, Math.max(0, t / 3.4)),
      legMotion: "curl"
    });
  }
};