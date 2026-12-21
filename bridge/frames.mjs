// A film as one small picture: a few of its frames side by side, for the critic to look at. Plain
// pixels and a PNG written here, with nothing but Node's own zlib: no script runs, nothing is read.
import { deflateSync } from "node:zlib";
import { room } from "./player.mjs";

const table = Array.from({ length: 256 }, (_, n) => { let c = n; for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1; return c >>> 0; });
const crc = b => { let c = 0xffffffff; for (const v of b) c = table[(c ^ v) & 255] ^ (c >>> 8); return (c ^ 0xffffffff) >>> 0; };
function chunk(kind, data) {
  const head = Buffer.alloc(4), body = Buffer.concat([Buffer.from(kind, "latin1"), data]), tail = Buffer.alloc(4);
  head.writeUInt32BE(data.length); tail.writeUInt32BE(crc(body));
  return Buffer.concat([head, body, tail]);
}
export function png(width, height, rgb) {
  const head = Buffer.alloc(13), rows = Buffer.alloc((width * 3 + 1) * height);
  head.writeUInt32BE(width, 0); head.writeUInt32BE(height, 4); head[8] = 8; head[9] = 2;
  for (let y = 0; y < height; y++) rgb.copy(rows, y * (width * 3 + 1) + 1, y * width * 3, (y + 1) * width * 3);
  return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk("IHDR", head), chunk("IDAT", deflateSync(rows)), chunk("IEND", Buffer.alloc(0))]);
}

// Sample the largest visible jump at low resolution. A jump is evidence for the critic,
// since intentional fast movements also change many pixels at once.
export function reviewFrames({ frames, poses = [] }) {
  if (poses.length) {
    const selected = [frames[0], frames.at(-1)];
    for (const pose of poses) selected.push(pose[Math.floor(pose.length / 3)]);
    for (const pose of poses) selected.push(pose[Math.floor(2 * pose.length / 3)]);
    return selected.slice(0, 6);
  }
  if (frames.length <= 6) return frames;
  const width = room.x1 - room.x0, height = room.y1 - room.y0;
  let previous, first, largest = -1, jump = 1;
  // A brief disappearance can be smaller than a pose change. Find channels
  // that changed once and then returned, ignoring repeating motion.
  const start = new Uint16Array(width * height * 3), end = new Uint16Array(start.length);
  for (const [index, frame] of frames.entries()) {
    const pixels = Buffer.alloc(width * height * 3, 0xe4);
    paint(frame, pixels, width, 0, 0, 1, false);
    if (previous) {
      let change = 0;
      for (let i = 0; i < pixels.length; i++) {
        const delta = Math.abs(previous[i] - pixels[i]);
        if (!delta) continue;
        change += delta;
        if (!start[i]) start[i] = index;
        else if (!end[i]) end[i] = index;
        else start[i] = frames.length;
      }
      if (change > largest) { largest = change; jump = index; }
    }
    first ??= pixels;
    previous = pixels;
  }
  const chosen = new Set([0, jump - 1, jump, frames.length - 1]);
  const scores = new Uint16Array(frames.length);
  for (let i = 0; i < start.length; i++) {
    if (start[i] < end[i] && first[i] === previous[i]) scores[Math.floor((start[i] + end[i] - 1) / 2)]++;
  }
  const peak = Math.max(...scores);
  if (peak) chosen.add(scores.indexOf(peak));
  while (chosen.size < 6) {
    const sorted = [...chosen].sort((a, b) => a - b);
    let gap = 0, middle;
    for (let i = 1; i < sorted.length; i++) {
      const distance = sorted[i] - sorted[i - 1];
      if (distance > gap) { gap = distance; middle = sorted[i - 1] + Math.floor(gap / 2); }
    }
    chosen.add(middle);
  }
  return [...chosen].sort((a, b) => a - b).map(i => frames[i]);
}

// Keep the endpoints, adjacent jump evidence and every distinct drawing.
// Only a duplicate away from a transition can yield its slot. Choose the
// most visually different pose inside the same interval, at grid resolution.
export function reviewPlan(film) {
  const samples = reviewFrames(film), policy = String(reviewFrames);
  const { frames } = film;
  if (film.poses?.length || frames.length <= 6) return { samples, policy };
  const ids = samples.map(f => frames.indexOf(f));
  const keys = samples.map(f => JSON.stringify(f));
  const width = room.x1 - room.x0, height = room.y1 - room.y0;
  function raster(f) {
    const pixels = Buffer.alloc(width * height * 3, 0xe4);
    paint(f, pixels, width, 0, 0, 1, false);
    return pixels;
  }
  let pixels, changed = false;
  for (let i = 1; i < ids.length - 1; i++) {
    if (ids[i] - ids[i-1] <= 1 || ids[i+1] - ids[i] <= 1 ||
        keys.indexOf(keys[i]) === keys.lastIndexOf(keys[i])) continue;
    pixels ??= samples.map(raster);
    let best = 0, slot = ids[i], winner;
    for (let j = ids[i-1]+1; j < ids[i+1]; j++) {
      if (j === ids[i]) continue; // already represented, distance zero
      const candidate = raster(frames[j]);
      let distance = Infinity;
      for (const other of pixels) {
        let delta = 0;
        for (let n = 0; n < other.length; n++) delta += Math.abs(candidate[n] - other[n]);
        distance = Math.min(distance, delta);
        if (distance < best) break;
      }
      if (distance > best || (distance === best && Math.abs(j-ids[i]) < Math.abs(slot-ids[i]))) {
        best = distance;
        slot = j;
        winner = candidate;
      }
    }
    if (!best) continue;
    changed = true;
    samples[i] = frames[slot];
    pixels[i] = winner;
    keys[i] = JSON.stringify(samples[i]);
    ids[i] = slot;
  }
  // The receipt already binds the entire film. Retain it only if the
  // actual evidence is unchanged. Otherwise bind the new ordered indices.
  return { samples, policy: changed ? policy + JSON.stringify(ids) : policy };
}

// Describe only visible paint in the same raster the critic receives. Equal
// colour and size are observations, not object identities or a verdict.
function visibleMarks(rgb, width, cw, ch, count, across) {
  const groups = new Map(), seen = new Uint8Array(cw * ch), stack = [];
  for (let frame = 0; frame < count; frame++) {
    seen.fill(0);
    const offset = Math.floor(frame / across) * ch * width + (frame % across) * cw;
    const pixel = i => 3 * (offset + Math.floor(i / cw) * width + i % cw);
    for (let i = 0; i < seen.length; i++) {
      if (seen[i]) continue;
      const colour = rgb.readUIntBE(pixel(i), 3);
      if (colour === 0xe4e4e4) continue;
      let left = cw, top = ch, right = 0, bottom = 0, area = 0;
      function add(j) {
        if (!seen[j] && rgb.readUIntBE(pixel(j), 3) === colour) {
          seen[j] = 1;
          stack.push(j);
        }
      }
      add(i);
      while (stack.length) {
        const j = stack.pop(), x = j % cw, y = Math.floor(j / cw);
        left = Math.min(left,x); right = Math.max(right,x);
        top = Math.min(top,y); bottom = Math.max(bottom,y);
        area++;
        if (x) add(j-1);
        if (x+1 < cw) add(j+1);
        if (y) add(j-cw);
        if (y+1 < ch) add(j+cw);
      }
      if (!left || !top || right === cw-1 || bottom === ch-1 || area < 16) continue;
      const key = "#" + rgb.toString("hex", pixel(i), pixel(i)+3) + " " + (right-left+1) + "x" + (bottom-top+1);
      if (!groups.has(key)) groups.set(key, {});
      const marks = groups.get(key);
      (marks[frame+1] ??= []).push([(left+right+1)/2, (top+bottom+1)/2]);
    }
  }
  // The pictures already convey broad gestures. Prioritise subtle shifts,
  // and avoid pairing clusters that change count or move inconsistently.
  const pairs = [];
  for (const [key, marks] of groups) {
    const frames = Object.keys(marks), first = frames[0], a = marks[first];
    if (a.length > 3 || frames.some(i => marks[i].length !== a.length)) continue;
    for (const row of Object.values(marks)) row.sort((p,q) => p[0]-q[0] || p[1]-q[1]);
    for (const i of frames.reverse()) {
      const b = marks[i], dx = b[0][0]-a[0][0], dy = b[0][1]-a[0][1];
      const distance = Math.hypot(dx,dy);
      if (!distance || distance > Math.min(cw,ch)/4) continue;
      if (a.some(([x,y], j) => b[j][0]-x !== dx || b[j][1]-y !== dy)) continue;
      pairs.push({ key, distance, points: { [first]: a, [i]: b } });
      break;
    }
  }
  const result = {};
  for (const pair of pairs.sort((a,b) => a.distance-b.distance).slice(0,4)) result[pair.key] = pair.points;
  return result;
}

// "count" frames spread over the film, "across" to a row, each unit of the grid "scale" pixels.
export function sheet(film, { count = 6, across = 3, scale = 8, measure = false } = {}) {
  const cw = (room.x1 - room.x0) * scale, ch = (room.y1 - room.y0) * scale, n = Math.min(count, film.frames.length), rows = Math.ceil(n / across);
  const width = cw * across, height = ch * rows, rgb = Buffer.alloc(width * height * 3, 0xe4);
  for (let j = 0; j < n; j++) paint(film.frames[Math.floor((j + 0.5) * film.frames.length / n)], rgb, width, (j % across) * cw, Math.floor(j / across) * ch, scale, true);
  return { width, height, frames: n, png: png(width, height, rgb),
    ...(measure ? { marks: visibleMarks(rgb, width, cw, ch, n, across) } : {}) };
}

// Keep benchmark evidence and the live review at the same resolution.
export function reviewSheet(samples, measure = false) {
  return sheet({frames:samples}, {scale:16, measure});
}

// One frame alone as a PNG of the whole room, a unit "scale" pixels, on a light background (tools/demo-gifs.py).
export function framePng(frame, { scale = 6, background = 0xee } = {}) {
  const width = (room.x1 - room.x0) * scale, height = (room.y1 - room.y0) * scale, rgb = Buffer.alloc(width * height * 3, background);
  paint(frame, rgb, width, 0, 0, scale, false);
  return png(width, height, rgb);
}

// One frame painted into a picture at (ox, oy), a unit of the grid "scale" pixels: the shadow the app draws under
// the creature, then every shape. "edge" draws a thin line along its top and left, to tell frames apart in a sheet.
function paint(frame, rgb, width, ox, oy, scale, edge) {
  const cw = (room.x1 - room.x0) * scale, ch = (room.y1 - room.y0) * scale;
  const rgbOf = c => [1, 3, 5].map(i => parseInt(String(c).slice(i, i + 2), 16) || 0);
  const dot = (x, y, [r, g, b], a) => {
    if (x < 0 || y < 0 || x >= cw || y >= ch) return;
    const i = ((oy + y) * width + ox + x) * 3;
    rgb[i] = rgb[i] + (r - rgb[i]) * a; rgb[i + 1] = rgb[i + 1] + (g - rgb[i + 1]) * a; rgb[i + 2] = rgb[i + 2] + (b - rgb[i + 2]) * a;
  };
  // Every pixel whose middle is inside: the same test for a box, an oval and a thick line.
  const fill = (x0, y0, x1, y1, col, a, inside) => {
    for (let y = Math.max(0, Math.floor(y0)); y < Math.min(ch, Math.ceil(y1)); y++)
      for (let x = Math.max(0, Math.floor(x0)); x < Math.min(cw, Math.ceil(x1)); x++) if (inside(x + 0.5, y + 0.5)) dot(x, y, col, a);
  };
  const px = v => (v - room.x0) * scale, py = v => (v - room.y0) * scale;
  const box = (x, y, w, h, col, a) => fill(px(x), py(y), px(x + w), py(y + h), col, a, (u, v) => u >= px(x) && u < px(x + w) && v >= py(y) && v < py(y + h));
  const oval = (x, y, w, h, col, a) => { const cx = px(x + w / 2), cy = py(y + h / 2), rx = w * scale / 2, ry = h * scale / 2; fill(cx - rx, cy - ry, cx + rx, cy + ry, col, a, (u, v) => ((u - cx) / rx) ** 2 + ((v - cy) / ry) ** 2 <= 1); };
  if (edge) { box(room.x0, room.y0, room.x1 - room.x0, 1 / scale, [150, 150, 150], 1); box(room.x0, room.y0, 1 / scale, room.y1 - room.y0, [150, 150, 150], 1); }
  const sunk = 1 - (frame.find(c => c[0] === "s")?.[1] ?? 1);
  oval(1.8 + 5.5 * sunk, 8.7, 12.4 - 11 * sunk, 0.9, [0, 0, 0], 0.16);
  for (const c of frame) {
    if (c[0] === "r") box(c[1], c[2], c[3], c[4], rgbOf(c[5]), c[6]);
    else if (c[0] === "e") oval(c[1], c[2], c[3], c[4], rgbOf(c[5]), c[6]);
    else if (c[0] === "l") for (let i = 1; i < c[1].length; i++) {
      const [ax, ay] = [px(c[1][i - 1][0]), py(c[1][i - 1][1])], [bx, by] = [px(c[1][i][0]), py(c[1][i][1])], half = Math.max(0.5, c[3] * scale / 2), dx = bx - ax, dy = by - ay, long = dx * dx + dy * dy || 1;
      fill(Math.min(ax, bx) - half, Math.min(ay, by) - half, Math.max(ax, bx) + half, Math.max(ay, by) + half, rgbOf(c[2]), 1, (u, v) => {
        const k = Math.max(0, Math.min(1, ((u - ax) * dx + (v - ay) * dy) / long));
        return (u - ax - k * dx) ** 2 + (v - ay - k * dy) ** 2 <= half * half;
      });
    }
  }
}

// A whole film as an animated GIF that loops, for the user to watch (sketch.mjs page): every frame at its own pace,
// the room cut to "crop" (grid units), a unit "scale" pixels, on a light background. Written here, with no library.
export function gif(film, { scale = 6, crop = { x0: -6, x1: 22, y0: -11, y1: 10 }, background = 0xee } = {}) {
  const fw = (room.x1 - room.x0) * scale, fh = (room.y1 - room.y0) * scale;
  const cx = (crop.x0 - room.x0) * scale, cy = (crop.y0 - room.y0) * scale, w = (crop.x1 - crop.x0) * scale, h = (crop.y1 - crop.y0) * scale;
  const colours = new Map(), nearest = new Map(), pictures = [];
  for (const frame of film.frames) {
    const rgb = Buffer.alloc(fw * fh * 3, background);
    paint(frame, rgb, fw, 0, 0, scale, false);
    const idx = new Uint8Array(w * h);
    for (let y = 0; y < h; y++) for (let x = 0; x < w; x++) {
      const i = ((cy + y) * fw + cx + x) * 3;
      // Blends (the shadow, faded things) can make many shades: past 255 colours they are rounded to fewer.
      let key = (rgb[i] << 16) | (rgb[i + 1] << 8) | rgb[i + 2];
      if (!colours.has(key) && colours.size >= 255) {
        // The palette is frozen. Equal distances keep the first colour.
        if (!nearest.has(key)) {
          let best, distance = Infinity;
          for (const k of colours.keys()) {
            const diff = Math.abs((k >> 16) - rgb[i]) + Math.abs(((k >> 8) & 255) - rgb[i+1]) + Math.abs((k & 255) - rgb[i+2]);
            if (diff < distance) { best = k; distance = diff; }
          }
          if (nearest.size >= 4096) nearest.clear();
          nearest.set(key, best);
        }
        key = nearest.get(key);
      }
      if (!colours.has(key)) colours.set(key, colours.size);
      idx[y * w + x] = colours.get(key);
    }
    const last = pictures.at(-1), step = 100 / (film.fps || 15);
    if (last && Buffer.compare(last.idx, idx) === 0) last.time += step; else pictures.push({ idx, time: step });
  }
  const bits = Math.max(2, Math.ceil(Math.log2(Math.max(2, colours.size)))), table = Buffer.alloc(3 << bits);
  for (const [k, i] of colours) table.writeUIntBE(k, i * 3, 3);
  const u16 = v => [v & 255, v >> 8], parts = [Buffer.from("GIF89a"), Buffer.from([...u16(w), ...u16(h), 0xf0 | (bits - 1), 0, 0]), table,
    Buffer.from([0x21, 0xff, 11, ...Buffer.from("NETSCAPE2.0"), 3, 1, 0, 0, 0])];
  let owed = 0;
  for (const p of pictures) {
    const due = owed + p.time, delay = Math.max(2, Math.round(due)); owed = due - delay;
    parts.push(Buffer.from([0x21, 0xf9, 4, 0, ...u16(delay), 0, 0, 0x2c, 0, 0, 0, 0, ...u16(w), ...u16(h), 0, bits]), lzw(p.idx, bits), Buffer.from([0]));
  }
  parts.push(Buffer.from([0x3b]));
  return Buffer.concat(parts);
}

// GIF's LZW: codes grow from bits+1 to 12 bits, a clear code when the table is full; packed in blocks of 255.
function lzw(indices, bits) {
  const clear = 1 << bits, end = clear + 1, out = [];
  let size = bits + 1, next = end + 1, table = new Map(), acc = 0, held = 0;
  const put = code => { acc |= code << held; held += size; while (held >= 8) { out.push(acc & 255); acc >>>= 8; held -= 8; } };
  put(clear);
  let prefix = indices[0];
  for (let i = 1; i < indices.length; i++) {
    const k = indices[i], key = prefix * 256 + k, found = table.get(key);
    if (found !== undefined) { prefix = found; continue; }
    put(prefix);
    if (next === 4096) { put(clear); table = new Map(); size = bits + 1; next = end + 1; }
    else { if (next >= 1 << size) size++; table.set(key, next++); }
    prefix = k;
  }
  put(prefix); put(end);
  if (held > 0) out.push(acc & 255);
  const blocks = [];
  for (let i = 0; i < out.length; i += 255) blocks.push(Math.min(255, out.length - i), ...out.slice(i, i + 255));
  return Buffer.from(blocks);
}
