// Bubbles (8 s pastime): the octopus holds a bubble wand in its raised right hand and watches it. Every 2 s the arm lifts for 0.8 s, and five bubbles drift up and to the left, then pop into four small dots.
scene = {
  seconds: 8,
  loop: false,
  about: "Blows bubbles from a wand in its right hand; they drift up and pop.",
  covers: ["hand"],
  occasions: "a small task just done; a short break; a light midday moment",
  draw(t, k, d, creature, given) {
    const frame = "#332926";
    const blue = "#9eccff";
    const hand = creature({
      leftArm: (t % 2) < 0.8 ? 2.2 : 3,
      watch: [6, -3],
      legMotion: "seaweed"
    }).left;
    // the wand
    d.line([[hand.x,hand.y],[0.3,0.2]], frame, 0.3);
    d.box(-0.5, -1.2, 1.6, 1.6, frame, 0.3);
    // the bubbles
    for (let i = 0; i < 5; i++) {
      const life = (t * 0.8 + i * 0.55) % 2.8;
      const x = 0.1 + life * 3.2 + (i % 2);
      const y = -1.6 - life * 1.6 + Math.sin(t * 3 + i) * 0.3;
      const r = 0.7 + (i % 3) * 0.25;
      if (life < 2.4) {
        const pts = [];
        for (let j = 0; j <= 16; j++) {
          const a = j / 16 * Math.PI * 2;
          pts.push([x + r / 2 + Math.cos(a) * r / 2, y + r / 2 + Math.sin(a) * r / 2]);
        }
        d.line(pts, blue, 0.17);
      } else {
        const offs = [[-0.4, 0], [0.4, 0], [0, -0.4], [0, 0.4]];
        for (const o of offs) d.px(x + o[0] + 0.3, y + o[1] + 0.3, 0.25, 0.25, blue);
      }
    }
  }
};