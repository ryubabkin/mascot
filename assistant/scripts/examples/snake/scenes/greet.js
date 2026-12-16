// Sprig greets you. It starts shy, head tucked on its coil and peeking up with half-lidded eyes. Then it
// notices you: wide eyes and a small "!" above its head. It rears up on its neck with a smile and waves
// its tail tip beside its head in a steady rhythm. At the end it fans its frilled hood with happy eyes, and
// a few sparkles twinkle around it.
scene = { seconds: 7, about: "peeks shyly, notices you, then rears up and waves its tail hello", occasions: "the user arriving or coming back; the first minutes of the day",
  draw(t, k, d, creature) {
    const shy = k < 0.22, noticed = k >= 0.22 && k < 0.34, wave = k >= 0.34 && k < 0.82, proud = k >= 0.82;
    const flick = d.step(t, 3) % 2 === 0;
    const p = creature({
      rear: shy ? -1 : noticed ? 0 : 0.6,
      eyes: shy ? "squint" : noticed ? "wide" : proud ? "happy" : "open",
      look: shy ? [d.step(t, 1) % 2 === 0 ? -0.6 : 0.6, -0.3] : [0, 0],
      mouth: shy ? "none" : noticed ? "o" : "smile",
      tail: wave ? (flick ? 0.6 : 1) : proud ? 1 : 0,
      flare: proud ? 1 : 0,
      tongue: proud ? (flick ? 1 : 0) : 0
    });
    if (noticed) { d.px(p.top.x - 0.25, p.top.y - 3, 0.5, 1.6, "#f59e0b"); d.px(p.top.x - 0.25, p.top.y - 1.1, 0.5, 0.5, "#f59e0b"); }   // "!"
    if (proud) for (let i = 0; i < 4; i++) {                                                                                                  // sparkles
      const a = i * Math.PI / 2 + 0.6, on = (d.step(t, 4) + i) % 2 === 0;
      const x = p.top.x + Math.cos(a) * 4.2, y = p.top.y + 1 + Math.sin(a) * 2.6;
      if (on) { d.px(x - 0.3, y - 0.1, 0.6, 0.2, "#ffe066"); d.px(x - 0.1, y - 0.3, 0.2, 0.6, "#ffe066"); }
      else d.px(x - 0.1, y - 0.1, 0.2, 0.2, "#ffe066");
    }
  } };