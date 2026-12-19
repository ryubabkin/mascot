character = {
  name: "Sprig",
  about: "A little green grass snake with a butter-yellow belly. Shy by default (it tucks its head down and peeks), but when it is excited it rears up, fans a bright frilled hood and flicks its tongue like a show-off.",
  controls: `Sprig has no arms or legs. It sits coiled on the ground (two rings of body), with its head on a short neck above the coil and its tail trailing out to the right.
- hop 0..2 (rest 0): the whole snake springs up off the ground by that many units. A faint shadow stays on the ground. Use it to jump for joy.
- rear -1..1 (rest 0): neck height. 1 rears the head up 2.5 units on a long neck (alert, proud, showing off). -1 sinks the head down onto the coil (settle, sleep, shy, sad).
- lean -1..1 (rest 0): swings the head sideways on its neck, up to 3 units left (-1) or right (1). Use it to look at or work on a thing beside it.
- look [x, y], each -1..1 (rest [0,0]): the direction the pupils look.
- eyes "open" | "closed" | "happy" | "wide" | "squint" (rest "open"). Open eyes blink by themselves. closed = sleepy downward arcs, happy = upward arcs, wide = big round eyes, squint = half-lidded peeking eyes that still follow look.
- mouth "none" | "smile" | "open" | "o" | "frown" (rest "none", a faint closed line). "open" shows a pink inside.
- tongue 0..1: how far the forked tongue is out. If you leave it unset, the tongue flicks by itself every few seconds.
- tail 0..1 (rest 0): lifts the tail. 0 lies along the ground to the right. 1 raises it in a curve so the tip stands beside the head at about (17, 2.5). The tail is its only "hand": it waves, points and holds things up with it.
- curl 0..1 (rest 0): curls the last part of the tail into a hook. Use it to grip, carry or hang something from the tip.
- flare 0..1 (rest 0): fans out a frilled hood behind the head, with yellow spots above 0.4. This is its showy excitement.
- slither 0..1 (rest 0): animates travelling. The coils shift back and forth, the stripes move, and the neck and tail wave. Move the sprite across the screen while this is on.
How it does things: greet = rear 0.6 + tail 1 (animate tail between 0.6 and 1 to wave) + smile. Rest = rear -1, eyes closed. Joy = hop + flare 1 + happy eyes. Travel = slither 1 with lean toward the direction of travel. Hold up = tail 1 + curl 1 (the object sits at tailTip). Work on a thing = lean toward it, tail out to it with curl, tongue out, squint. Look at a thing = lean and look toward it.
draw returns, in grid units for the pose drawn: mouth {x,y} (the middle of the mouth), top {x,y} (the top of the head), tailTip {x,y} (the centre of the tail tip, where held things go), chin {x,y}.`,
  poses: {
    rest: {},
    greet: { rear: 0.6, tail: 1, mouth: "smile", eyes: "happy", flare: 0.3 },
    rearUp: { rear: 1, eyes: "wide", look: [0, -1], mouth: "o" },
    settle: { rear: -1, eyes: "closed", tongue: 0 },
    joy: { hop: 2, rear: 0.5, eyes: "happy", mouth: "open", tail: 0.7, flare: 1 },
    showOff: { flare: 1, rear: 0.8, eyes: "wide", mouth: "smile", tongue: 1 },
    holdUp: { tail: 1, curl: 1, rear: 0.4, look: [1, -1], mouth: "smile" },
    lookLeft: { lean: -1, look: [-1, 0.5], tongue: 0.6 },
    workRight: { lean: 1, look: [1, 1], tail: 0.4, curl: 0.6, rear: -0.3, eyes: "squint" },
    travel: { slither: 1, lean: 0.5, look: [1, 0], tongue: 0.5 },
    shy: { rear: -0.6, lean: -0.4, eyes: "squint", mouth: "o", look: [-1, 1] },
    sad: { rear: -1, look: [0, 1], mouth: "frown", tail: 0 }
  },
  draw(d, t, c = {}) {
    const BODY = "#74C44B", SHADE = "#3E8C2F", BELLY = "#F4D35E", DARK = "#1A2416", TONGUE = "#E2465A", GLINT = "#EAF7D8";
    const HALF = [3.4, 5.2, 5.9, 6, 5.8, 5];
    const q = v => Math.round(v * 4) / 4;
    const cl = (v, a, b) => Math.max(a, Math.min(b, v));
    const hop = cl(c.hop ?? 0, 0, 2), rear = cl(c.rear ?? 0, -1, 1), lean = cl(c.lean ?? 0, -1, 1);
    const tail = cl(c.tail ?? 0, 0, 1), curl = cl(c.curl ?? 0, 0, 1), flare = cl(c.flare ?? 0, 0, 1), slither = c.travelStep == null ? cl(c.slither ?? 0, 0, 1) : 1;
    const lift = q(hop);
    const P = (x, y, w, h, col, a) => d.px(q(x), q(y) - lift, w, h, col, a);
    const st = c.travelStep ?? d.step(t, 6);
    const off = q((st % 2 ? 0.5 : -0.5) * slither);
    const ob = -off, ot = off;
    const bob = d.step(t, 1.5) % 3 === 0 ? 0.25 : 0;
    const headTop = q(-1 - (rear > 0 ? 2.5 * rear : 1.5 * rear) + bob);
    const hx = 8 + Math.round(lean * 6) / 2;

    // shadow on the ground, shrinking as it rises
    { const w = Math.round((14 - hop * 3) * 2) / 2; d.px(q(8 - w / 2), 8.75, w, 0.35, DARK, hop > 0 ? 0.25 : 0.15); }

    // tail: a chain of shrinking blocks along a computed curve
    const n = 15, seg = 0.5, a = tail * 1.5;
    const wig = (d.step(t, 2) % 5 === 0 ? 0.5 : 0) * (1 - curl);
    let x = 14.3 + ob, y = 8.2;
    const pts = [[x, y]];
    for (let i = 0; i < n; i++) {
      const f = i / n;
      let th = a * Math.min(1, 2 * f);
      if (i >= n - 6) th += curl * 0.55 * (i - (n - 6));
      if (i >= n - 3) th += wig;
      th += slither * 0.5 * Math.sin(i * 0.8 - st * 1.2) * f;
      x += seg * Math.cos(th); y -= seg * Math.sin(th);
      pts.push([x, y]);
    }
    pts.forEach(([px, py], i) => {
      const s = Math.round((1.5 - 0.8 * i / n) * 4) / 4;
      P(px - s / 2, py - s / 2, s, s, i % 4 === 2 ? SHADE : BODY);
    });
    const tip = pts[n];

    // bottom ring of the coil
    [[6.5, 5.5], [7, 6.5], [7.5, 7], [8, 7], [8.5, 6.5]].forEach(([ry, h]) => P(8 + ob - h, ry, 2 * h, 0.52, BODY));
    P(8 + ob - 4.5, 8.5, 9, 0.5, BELLY);
    for (let k = 0; k < 4; k++) {
      const bx = 1.5 + ((k * 3.5 + (slither > 0 ? st * 0.5 : 0)) % 12.5);
      P(bx + ob, 7.25, 0.5, 1.25, SHADE);
    }
    // top ring of the coil
    P(8 + ot - 4.5, 7.5, 9, 0.5, SHADE);
    [[5.5, 3], [6, 4], [6.5, 4.5], [7, 4.5]].forEach(([ry, h]) => P(8 + ot - h, ry, 2 * h, 0.52, BODY));
    P(8 + ot - 3.5, 6.25, 0.5, 1, SHADE); P(8 + ot + 3, 6.25, 0.5, 1, SHADE);

    // neck from the coil up to the head
    const base = 6, top = headTop + 5.5;
    if (top < base) {
      const steps = Math.ceil((base - top) / 0.5);
      for (let i = 0; i <= steps; i++) {
        const s = i / steps, yy = base - (base - top) * s, e = s * s * (3 - 2 * s);
        const xx = 8 + ot + (hx - 8 - ot) * e + slither * 1.2 * Math.sin(Math.PI * s) * Math.sin(st * 1.3 + s * 4);
        P(xx - 1.6, yy - 0.3, 3.2, 0.6, BODY);
        P(xx - 0.75, yy - 0.3, 1.5, 0.6, BELLY);
      }
    }

    // frilled hood
    if (flare > 0) {
      const EXT = [0, 1.3, 2.5, 2.8, 2.2];
      for (let r = 1; r <= 4; r++) {
        const h = HALF[r] + Math.round(flare * EXT[r] * 2) / 2;
        P(hx - h, headTop + r, 2 * h, 1.02, SHADE);
        if (flare > 0.4 && (r === 2 || r === 3)) { P(hx - h + 0.4, headTop + r + 0.2, 0.6, 0.6, BELLY); P(hx + h - 1, headTop + r + 0.2, 0.6, 0.6, BELLY); }
      }
    }

    // head
    HALF.forEach((h, r) => P(hx - h, headTop + r, 2 * h, 1.02, BODY));
    P(hx - 3.5, headTop + 5.5, 7, 0.5, BELLY);
    P(hx - 1, headTop + 0.5, 2, 0.5, SHADE); P(hx - 0.5, headTop + 1, 1, 0.5, SHADE);
    P(hx - 1.25, headTop + 4, 0.5, 0.5, SHADE); P(hx + 0.75, headTop + 4, 0.5, 0.5, SHADE);

    // eyes
    const blink = c.blink ?? (t % 4.3 < 0.15);
    let eyes = c.eyes ?? "open";
    if (eyes === "open" && blink) eyes = "closed";
    const look = c.look ?? [0, 0];
    const lx = q(cl(look[0], -1, 1) * 0.5), ly = q(cl(look[1], -1, 1) * 0.5);
    const ey = headTop + 3;
    for (const ex of [hx - 4, hx + 3]) {
      if (eyes === "closed") { P(ex - 0.5, ey + 1, 0.5, 0.5, DARK); P(ex, ey + 1.5, 1.25, 0.5, DARK); P(ex + 1.25, ey + 1, 0.5, 0.5, DARK); }
      else if (eyes === "happy") { P(ex - 0.4, ey + 1, 0.6, 0.6, DARK); P(ex + 0.25, ey + 0.4, 0.75, 0.6, DARK); P(ex + 1, ey + 1, 0.6, 0.6, DARK); }
      else if (eyes === "wide") { P(ex - 0.25 + lx, ey - 0.5 + ly, 1.75, 2.75, DARK); P(ex + lx, ey - 0.25 + ly, 0.5, 0.5, GLINT); }
      else if (eyes === "squint") { P(ex - 0.5, ey + 0.5, 2.25, 0.5, SHADE); P(ex + lx, ey + 1, 1.25, 1, DARK); }
      else { P(ex + lx, ey + ly, 1.25, 2, DARK); P(ex + lx + 0.25, ey + ly + 0.25, 0.35, 0.35, GLINT); }
    }

    // mouth
    const mY = headTop + 5.2, m = c.mouth ?? "none";
    if (m === "smile") { P(hx - 2, mY - 0.25, 0.5, 0.5, DARK); P(hx - 1.5, mY + 0.25, 3, 0.5, DARK); P(hx + 1.5, mY - 0.25, 0.5, 0.5, DARK); }
    else if (m === "frown") { P(hx - 2, mY + 0.25, 0.5, 0.5, DARK); P(hx - 1.5, mY - 0.25, 3, 0.5, DARK); P(hx + 1.5, mY + 0.25, 0.5, 0.5, DARK); }
    else if (m === "open") { P(hx - 1.25, mY - 0.5, 2.5, 1.25, DARK); P(hx - 0.75, mY + 0.25, 1.5, 0.5, TONGUE); }
    else if (m === "o") P(hx - 0.5, mY - 0.25, 1, 1, DARK);
    else P(hx - 1, mY, 2, 0.35, SHADE);

    // forked tongue
    const auto = c.legs === "walk" ? 0 : (t % 3.7) < 0.5 ? (d.step(t, 8) % 2 ? 1 : 0.5) : 0;
    const k = cl(c.tongue ?? (m === "open" ? 0 : auto), 0, 1);
    if (k > 0) {
      const len = Math.round((0.75 + 1.25 * k) * 4) / 4, ty = mY + 0.25;
      P(hx - 0.25, ty, 0.5, len, TONGUE);
      P(hx - 0.75, ty + len, 0.5, 0.5, TONGUE); P(hx + 0.25, ty + len, 0.5, 0.5, TONGUE);
    }

    return {
      mouth: { x: hx, y: q(mY) + 0.25 - lift },
      top: { x: hx, y: headTop - lift },
      chin: { x: hx, y: headTop + 6 - lift },
      tailTip: { x: q(tip[0]), y: q(tip[1]) - lift }
    };
  }
};