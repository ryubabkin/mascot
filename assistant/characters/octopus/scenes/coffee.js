// Coffee: the octopus holds a cup at its right side with steam rising. Every 1.6 s it raises the cup to its mouth, closes its eyes for a sip, then lowers it again.
scene = {
  seconds: 8,
  loop: false,
  about: "Octopus drinks coffee: cup with steam at its side, then lifted to its mouth for a sip with eyes shut, alternating every 1.6 s.",
  covers: ["hand"],
  looksAround: true,     // between sips its eyes may follow the pointer; a sip shuts them
  occasions: "morning; the first hour at the Mac; back from a break",
  draw(t, k, d, creature, given) {
    const sip = Math.floor(t / 1.6) % 2 === 1;
    if (sip) {
      creature({ rightArm: 3.7, holdRight: 5.2, eyes: "closed", legMotion: "curlTwitch" });
    } else {
      creature({ rightArm: 4.2, legMotion: "curlTwitch" });
    }
    const paper = "#faf5e6", frame = "#332927", coffee = "#664026", gray = "#8e8e93";
    const x = sip ? 6.8 : 14.2, y = sip ? 3.9 : 3.4;      // a sip: the cup at its mouth
    d.px(x, y, 2.4, 2.3, paper);
    d.box(x, y, 2.4, 2.3, frame, 0.25);
    d.px(x + 0.25, y + 0.25, 1.9, 0.45, coffee);
    d.px(x + 2.4, y + 0.6, 0.6, 0.35, frame);
    d.px(x + 2.7, y + 0.6, 0.35, 1.2, frame);
    d.px(x + 2.4, y + 1.5, 0.6, 0.35, frame);
    if (!sip) {
      for (let i = 0; i < 3; i++) {
        const rise = (t * 1.6 + i * 0.9) % 2.7;
        d.px(x + 0.5 + (i % 2) * 0.9 + Math.sin(t * 4 + i) * 0.25, y - 0.7 - rise, 0.35, 0.6, gray, 0.8 - rise * 0.25);
      }
    }
  }
};