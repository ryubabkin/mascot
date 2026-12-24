// Browsing: the octopus has no legs and floats on a small white cloud that drifts up and down a quarter unit twice a second. Blue streaks run along the cloud's underside, and three blue marks rise above its head, lighting up one after another.
scene = {
  seconds: 8,
  loop: true,
  about: "Floats on a drifting white cloud with blue streaks; three blue marks above its head light up in turn.",
  draw(t, k, d, creature, given) {
    const blue = "#9eccff";
    const step = Math.floor(t * 3);
    const drift = Math.floor(t * 2) % 2 === 0 ? 0 : 0.25;

    // It rides the cloud: down in it, and up and down with it.
    creature({ legs: "none", drop: 1 + drift });

    const cloud = [
      [2.2, 7.2, 11.6, 1.6],
      [3.4, 6.6, 3.2, 1],
      [7.2, 6.3, 4, 1.3],
      [1.2, 7.7, 1.4, 0.9],
      [13.4, 7.7, 1.4, 0.9],
      [3.6, 8.6, 8.8, 0.6]
    ];
    for (const [x, y, w, h] of cloud) {
      d.px(x, y + drift, w, h, "#ffffff");
    }
    const streaks = [[3.6, 8.9, 8.8], [1.2, 8.4, 1.4], [13.4, 8.4, 1.4]];
    for (const [x, y, w] of streaks) {
      d.px(x, y + drift, w, 0.35, blue);
    }

    for (let i = 0; i < 3; i++) {
      d.px(6 + i * 1.5, -1.2 - i * 0.5, 0.6, 0.6 + i * 0.5, blue, step % 4 > i ? 1 : 0.25);
    }
  }
};