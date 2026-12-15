// Tired: the octopus sinks low (drop 0.7), arms hang, heavy-lidded eyes blink, and a nearly empty battery above its head flashes red.
scene = {
  seconds: 12,
  loop: true,
  about: "Tired octopus, drooping with heavy lids, under a nearly empty battery whose red sliver blinks.",
  covers: ["eyes"],
  draw(t, k, d, creature, given) {
    creature({
      drop: 0.7,
      leftArm: 4.5,
      rightArm: 4.5,
      eyes: "tired",
      legMotion: "still"
    });
    const f = "#332927";
    d.px(6, -3.2, 3.6, 0.35, f);
    d.px(6, -1.7, 3.6, 0.35, f);
    d.px(6, -3.2, 0.35, 1.8, f);
    d.px(9.25, -3.2, 0.35, 1.8, f);
    d.px(9.6, -2.8, 0.45, 1, f);
    if (Math.floor(t * 1.5) % 2 === 0) d.px(6.6, -2.65, 0.8, 0.75, "#ff3b30");
  }
};