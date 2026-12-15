// Browsing: facing left, its feet are gone in a small white cloud it floats on, drifting up and down a quarter unit twice a second; blue streaks run under the cloud and three blue marks over its back light up in turn.
scene = {
  seconds: 8,
  loop: true,
  about: "Floats on a drifting cloud with blue streaks; three blue marks over its back light up in turn.",
  draw(t, k, d, creature, given) {
    const blue = "#9eccff", cloud = "#f2f4f8";
    const step = Math.floor(t * 3);
    const drift = Math.floor(t * 2) % 2 === 0 ? 0 : 0.25;
    creature({ facing: -1, legs: "none", bob: 0.4 - drift, look: [-0.4, -0.3] });
    for (const [x, y, w, h] of [[1.2, 7.4, 12.6, 1.4], [2.6, 6.9, 3.4, 1], [8, 6.7, 4, 1.3], [0.2, 7.9, 1.4, 0.9], [13.4, 7.9, 1.4, 0.9], [2.4, 8.6, 10, 0.4]]) d.px(15 - x - w, y + drift, w, h, cloud);
    for (const [x, y, w] of [[2.4, 8.65, 10], [0.2, 8.5, 1.4], [13.4, 8.5, 1.4]]) d.px(15 - x - w, y + drift, w, 0.3, blue);
    for (let i = 0; i < 3; i++) d.px(12.4 - i * 1.6, -1 - i * 0.5, 0.6, 0.6 + i * 0.5, blue, step % 4 > i ? 1 : 0.25);
  }
};
