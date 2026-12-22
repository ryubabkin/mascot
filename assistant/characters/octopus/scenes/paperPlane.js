// paperPlane: it holds a paper plane in its right hand, then throws it in one loop overhead and away, watching it the whole way, while its right arm lifts to throw and again at the end.
scene = {
  seconds: 6,
  loop: false,
  about: "Holds a paper plane, throws it in a loop overhead and watches it fly off.",
  covers: ["hand"],
  occasions: "a playful, idle moment; something just sent off or finished; a trip ahead",
  draw(t, k, d, creature, given) {
    const between = (a, b, q) => a + (b - a) * Math.min(1, Math.max(0, q));
    const plane = (q) => {
      if (q < 0.2) return { x: 15.2, y: 1.6 };
      const f = (q - 0.2) / 0.65;
      if (f > 1) return null;
      const a = f * Math.PI * 2;
      return { x: between(14, 1, f * 1.1) + Math.sin(a) * 5, y: -3 - Math.sin(a) * 0.5 - (1 - Math.cos(a)) * 2 };
    };
    const at = plane(k);
    const target = at ? [at.x, at.y] : [-2, -6];
    creature({
      rightArm: k < 0.12 ? 1.5 : k < 0.2 ? 3.5 : k > 0.9 ? 1 : 3,
      watch: target,
      legMotion: "seaweed"
    });
    if (at) {
      let leftward = false;
      if (k >= 0.2) {
        const nx = plane(k + 0.01);
        leftward = (nx ? nx.x : at.x - 1) < at.x;
      }
      const n = leftward ? -1 : 1;
      const pts = [
        [at.x + 1.7 * n, at.y],
        [at.x - 1.3 * n, at.y - 1],
        [at.x - 0.5 * n, at.y],
        [at.x - 1.1 * n, at.y + 0.9]
      ];
      const ys = pts.map(p => p[1]);
      const minY = Math.min(...ys), maxY = Math.max(...ys);
      for (let yy = minY + 0.05; yy < maxY; yy += 0.1) {
        const xs = [];
        for (let i = 0; i < pts.length; i++) {
          const a = pts[i], b = pts[(i + 1) % pts.length];
          if ((a[1] <= yy && b[1] > yy) || (b[1] <= yy && a[1] > yy)) {
            xs.push(a[0] + (yy - a[1]) / (b[1] - a[1]) * (b[0] - a[0]));
          }
        }
        xs.sort((p, q) => p - q);
        for (let i = 0; i + 1 < xs.length; i += 2) {
          d.px(xs[i], yy - 0.05, xs[i + 1] - xs[i], 0.1, "#ffffff");
        }
      }
      d.line([...pts, pts[0]], "#332926", 0.11);
    }
  }
};