// Writing: a laptop stands open on the ground in front of it; it bows over it and taps the keys with its nose, three times a second, while lines of text appear on the screen.
scene = {
  seconds: 12,
  loop: true,
  about: "Types on a laptop on the ground in front of it, tapping keys with its nose, lines of text appearing.",
  draw(t, k, d, creature, given) {
    const step = Math.floor(t * 3);
    creature({ neck: step % 2 === 0 ? 1.6 : 2, look: [0.6, 0.6] });
    const frame = "#332926", metal = "#c7c9d1", shade = "#8c8f99", glow = "#e6f1ff";
    // the keyboard on the ground and the screen standing up behind it, seen from the side
    d.px(14.2, 8.5, 5.4, 0.5, metal);
    d.px(14.2, 8.85, 5.4, 0.15, shade);
    d.px(19.2, 3.8, 0.6, 5, metal);
    d.px(18.8, 4.0, 0.4, 4.6, glow);
    for (let i = 0; i < 3; i++) if ((step + i) % 4 !== 0) d.px(16.4 - ((step + i * 2) % 3) * 0.4, 4.9 + i * 1.1, 0.25, 0.6 + ((step + i * 2) % 3) * 0.4, "#9eccff");
    d.px(14.4, 8.3, 0.6, 0.2, step % 2 === 0 ? frame : shade);
  }
};
