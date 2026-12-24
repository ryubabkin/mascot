// butterfly: a blue butterfly flutters about overhead for the first half, settles on the creature's head, rests there, then flies off up and to the right. The octopus watches it the whole time.
scene = {
  seconds: 10,
  loop: false,
  about: "A butterfly flutters overhead, rests on the head, then flies away; the octopus watches it.",
  occasions: "spring or summer; a sunny, mild day; a still daytime pause",
  draw(t, k, d, creature, given) {
    const flutter = (a) => {
      const kk = a / 10;
      const lx = 7.2 + Math.sin(a * 1.5) * 6.8;
      const ly = -3.4 + Math.sin(a * 3.1) * 1.9 + Math.sin(a * 9) * 0.25;
      const come = Math.min(1, a / 1.2);      // it flies in from the left
      if (kk < 0.55) return { x: d.between(-5, lx, come), y: d.between(-8, ly, come) };
      const fx = 7.2 + Math.sin(0.55 * 10 * 1.5) * 6.8;
      const fy = -3.4 + Math.sin(0.55 * 10 * 3.1) * 1.9;
      if (kk < 0.65) return { x: d.between(fx, 7.2, (kk - 0.55) / 0.1), y: d.between(fy, -1.2, (kk - 0.55) / 0.1) };
      if (kk < 0.82) return { x: 7.2, y: -1.2 };
      return { x: d.between(7.2, 19, (kk - 0.82) / 0.18), y: d.between(-1.2, -8, (kk - 0.82) / 0.18) };
    };

    const at = flutter(t);
    creature({ watch: [at.x, at.y], legMotion: "seaweed", mouth: k >= 0.65 && k < 0.82 ? "smile" : "none" });

    const open = Math.floor(t * 7) % 2 === 0;
    const wing = "#5c9ef5", spot = "#fad159", frame = "#332926";
    for (const side of [-1, 1]) {
      const w = open ? 1.9 : 0.7;
      const x = side < 0 ? at.x - w : at.x + 0.45;
      d.px(x, at.y - 1, w, 1.35, wing);
      d.px(x + (open ? 0.6 : 0.15), at.y - 0.65, 0.55, 0.55, spot);
      d.px(side < 0 ? x + w * 0.3 : x, at.y + 0.35, w * 0.7, 0.85, wing);
    }
    d.px(at.x, at.y - 1, 0.45, 2.2, frame);
    d.px(at.x - 0.35, at.y - 1.4, 0.3, 0.4, frame);
    d.px(at.x + 0.5, at.y - 1.4, 0.3, 0.4, frame);
  }
};