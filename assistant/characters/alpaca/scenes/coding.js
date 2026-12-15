// Coding: it lies down in front of a laptop on the ground and types with its nose in bursts: 4.6 s of quick taps with its eyes on the screen, then a 1.4 s pause, chewing, looking up. Small blue "{ }" rise and fade over its back.
scene = {
  seconds: 12,
  loop: true,
  about: "Lies down at a laptop and types with its nose in bursts; blue braces float up over its back.",
  draw(t, k, d, creature, given) {
    const burst = (t % 6) < 4.6, key = Math.floor(t * 8) % 2 === 0;
    creature({ legs: "sit", drop: 1.8, kick: "none", neck: burst ? (key ? 1.2 : 1.6) : 0.4, look: burst ? [0.7, 0.6] : [0.3, -0.8], chew: !burst });
    const frame = "#332926", metal = "#c7c9d1", shade = "#8c8f99", glow = "#e6f1ff", blue = "#9eccff";
    d.px(15, 8.5, 5.4, 0.5, metal);
    d.px(15, 8.85, 5.4, 0.15, shade);
    d.px(20, 4.6, 0.5, 4.2, metal);
    d.px(19.7, 4.8, 0.3, 3.8, glow);
    if (burst) d.px(15.2, 8.3, 0.6, 0.2, key ? frame : shade);
    const rise = (t % 2.4) / 2.4, fade = 1 - rise;
    const x = Math.floor(t / 2.4) % 2 === 0 ? 1 : 4.4, y = 0.6 - rise * 3;
    d.px(x + 0.5, y, 0.5, 0.4, blue, fade); d.px(x, y + 0.4, 0.5, 1.2, blue, fade); d.px(x + 0.5, y + 1.6, 0.5, 0.4, blue, fade);
    d.px(x + 1.4, y, 0.5, 0.4, blue, fade); d.px(x + 1.9, y + 0.4, 0.5, 1.2, blue, fade); d.px(x + 1.4, y + 1.6, 0.5, 0.4, blue, fade);
  }
};
