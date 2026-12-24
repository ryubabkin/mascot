// paperPlane: it holds a paper plane in its right hand, then throws it in one loop overhead and away, watching it the whole way, while its right arm lifts to throw and again at the end.
scene = {
  seconds: 6,
  loop: false,
  about: "Holds a paper plane, throws it in a loop overhead and watches it fly off.",
  covers: ["hand"],
  occasions: "a playful, idle moment; something just sent off or finished; a trip ahead",
  draw(t, k, d, creature, given) {
    // Thrown at 20%: up and over in one loop to the right, then away to the left and out of sight.
    const flying = q => {
      const f = (q - 0.2) / 0.68, a = f * Math.PI * 2;
      return f > 1 ? null : { x: 15 - 27 * f + Math.sin(a) * 7 * (1 - f), y: d.between(1.6, -3, f / 0.2) - (1 - Math.cos(a)) * 1.6 - 2.5 * f * f };
    };
    const thrown = k >= 0.2, wind = k >= 0.12 && !thrown, seen = thrown ? flying(k) : { x: 15, y: 1 };
    const hand = creature({
      rightArm: wind ? 2.8 : k < 0.3 ? 1 : k > 0.88 ? 1 : 3,      // it draws back, throws, and waves it off at the end
      watch: seen ? [seen.x, seen.y] : [-2, -6],
      legMotion: "seaweed"
    }).right;
    const at = thrown ? seen : { x: hand.x + 0.4, y: hand.y - 0.2 };
    if (at) {
      let leftward = false;
      if (thrown) {
        const nx = flying(k + 0.01);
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