// The drawing table for whoever makes a character, a scene or a thing to wear (the builder's skill, or a
// person): it runs the scripts in the same shut-away player the app uses and writes pictures of what the
// user will see, checks a whole character against what the app needs, and puts an approved one in place.
//   node sketch.mjs look <folder> [scene ...]      pictures of those scenes (or of every one) into <folder>/look/
//   node sketch.mjs page <folder>                  every scene as a looping GIF, and one page that shows them all, into <folder>/look/
//   node sketch.mjs check <folder>                 is it a whole character: the report, as JSON
//   node sketch.mjs install <folder>               check it, then copy it whole into the app's data folder
//   node sketch.mjs export <id> <folder>           a character's folder, for sharing, as <folder>/<id>.buddy/
// <folder> holds character.json ({"format": 1, "id": "<id>"}), character.js, character.md, scenes/<name>.js and, if
// it has any, worn/<name>.js.
import { storage } from "./storage.mjs";
import { existsSync, mkdirSync, readFileSync, readdirSync, writeFileSync, copyFileSync, rmSync, renameSync, lstatSync } from "node:fs";
import { randomUUID } from "node:crypto";
import { dirname, join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { bake, manualOf, required, manifest, limits, playerFor } from "./player.mjs";
import { sheet, gif } from "./frames.mjs";
import { userFolder } from "./config.mjs";

const named = s => /^[a-zA-Z][a-zA-Z0-9-]{0,39}$/.test(s);
const scripts = (folder, kind) => { try { return readdirSync(join(folder, kind)).filter(f => f.endsWith(".js") && named(f.slice(0, -3))).map(f => f.slice(0, -3)).sort(); } catch { return []; } };
// Standing as it is, with nothing set: what a character looks like before any scene.
const standing = `scene = { name: "standing", about: "stands as it is", when: "any", seconds: 2, draw(t, k, d, creature) { creature({}); } };`;

// Check gaze independently of eye count, shape and colour. A reading line
// advances in steps, then resets quickly. A smooth page return is not a line.
// Directions are the reader's own. With the book in front of its body it faces us, so its left is
// screen right; beside a book that stands open to us it reads as we would.
function checkReading({ gaze, frames }) {
  const xs = gaze.filter((x,i) => x !== gaze[i-1]);
  let backwards = 0, forwards = 0;
  for (let i = 3; i < xs.length; i++) {
    const [a,b,c,reset] = xs.slice(i-3,i+1);
    if (a > b && b > c && reset >= a) backwards++;
    if (a < b && b < c && reset <= a) forwards++;
  }
  // Match a spread and a sheet pivoting between its two pages. Other
  // drawing styles (or a note with no turn) are left to the visual review.
  let previous, spineAt;
  const turns = [];
  for (const frame of frames) {
    const paper = frame.filter(r => r[0] === "r" && r[4] >= 1);
    const pairs = new Map();
    let current;
    for (const [,x,y,w,h,colour] of paper) {
      if (w < 1) continue;
      const key = [y,w,h,colour].join("/");
      const other = pairs.get(key);
      pairs.set(key,x);
      if (other == null || Math.abs(Math.abs(x-other)-w) >= w*0.25) continue;
      const spine = (other+x+w)/2;
      for (const r of paper) {
        if (r[5] !== colour || r[4] !== h || r[3] >= w || Math.abs(r[2]-y) > h/2) continue;
        if (Math.abs(r[1]-spine) < 0.02) current = {key, spine, side:1};
        if (Math.abs(r[1]+r[3]-spine) < 0.02) current = {key, spine, side:-1};
      }
    }
    if (current) spineAt = current.spine;
    if (previous && current && previous.key === current.key && previous.side !== current.side) turns.push(current.side);
    previous = current;
  }
  // No turning page to tell by: a gaze that stays on one side is on something beside it, and either way may be right.
  if (spineAt == null && (Math.min(...gaze) >= 0 || Math.max(...gaze) <= 0)) return;
  const facing = spineAt == null || Math.abs(spineAt - 8) <= 4;
  const [right, wrong] = facing ? [backwards, forwards] : [forwards, backwards];
  if (wrong >= 2 && wrong > right)
    throw Error(facing ? "It faces us, so each line goes from screen right to left, then resets quickly." : "It reads beside us, so each line goes from screen left to right, then resets quickly.");
  if (turns.includes(facing ? -1 : 1))
    throw Error(facing ? "It faces us, so the page turns from screen left to right around the spine." : "It reads beside us, so the page turns from screen right to left around the spine.");
}

// Compare actual rendered pixels, so changing only metadata or invisible shapes
// cannot satisfy the movement contract. The builder also reviews the pictures.
function picture(frame) {
  return sheet({ frames: [frame] }, { count: 1, across: 1, scale: 6 }).png;
}
async function checkMotion(character, scene, name, shot, right) {
  const render = given => bake({ character, scene, given });
  if (name === "running") {
    const left = await render({ dir: -1 });
    shot("running-left", left);
    const first = picture(left.frames[0]), other = picture(right.frames[0]);
    if (!left.frames.some((frame, i) => right.frames[i] && !picture(frame).equals(picture(right.frames[i]))))
      throw new Error("Show the direction of travel. Look left with given.dir -1 and right with 1.");
    if (![left,right].every((film,i) => film.frames.some(frame => !picture(frame).equals(i ? other : first))))
      throw new Error("Animate travel in both directions. A still pose glides.");
  }
  if (name !== "penning") return;
  const grip = await render({ grip: 1 }), steps = await render({ grip: 1, stride: 1 });
  const poses = steps.frames.slice(0, 4);
  shot("drawing-steps", { frames: poses });
  const [x,y] = grip.penTip ?? [];
  const tip = grip.frames[0].find(c => (c[0] === "r" || c[0] === "e") && c[3] <= 1 && c[4] <= 1 &&
    Math.abs(c[1] + c[3]/2 - x) < 0.05 && Math.abs(c[2] + c[4]/2 - y) < 0.05);
  // A valid coordinate can still be invisible behind a later layer.
  const nib = JSON.stringify(tip);
  function visible(frame) {
    const without = frame.filter(c => JSON.stringify(c) !== nib);
    return without.length < frame.length && !picture(frame).equals(picture(without));
  }
  if (!tip || ![grip.frames[0], ...poses].every(visible))
    throw new Error("Set scene.penTip to the centre of the small visible nib in frame zero. Keep it fixed through every travelStep.");
  const [a,b,c,d] = poses.map(picture);
  if (a.equals(b) || c.equals(d)) throw new Error("Move the feet or body on c.travelStep 0 and 1 while drawing in both directions.");
  if (a.equals(c) || b.equals(d)) throw new Error("Look along c.look while drawing in both travel steps.");
}

// One character folder, looked at whole. Never throws: what is wrong is in the report.
export async function inspect(folder, { pictures = null, only = null, onScene } = {}) {
  const report = { ok: false, name: "", about: "", scenes: [], worn: [], missing: [], failed: {}, notes: [] };
  let character;
  try { character = readFileSync(join(folder, "character.js"), "utf8"); } catch { report.failed["character.js"] = "there is no character.js"; return report; }
  try {
    const m = await manualOf(character);
    Object.assign(report, { name: m.name, about: m.about });
    if (!m.name.trim()) report.failed["character.js"] = "character.name is empty";
    else if (m.controls.trim().length < 80) report.failed["character.js"] = "character.controls must be its manual: every control with its range, and the points draw returns";
  } catch (e) { report.failed["character.js"] = e.message; return report; }
  const worn = scripts(folder, "worn"), all = scripts(folder, "scenes"), wanted = only?.length ? only : ["standing", ...all], moods = required().map(r => r.name);
  const shot = (name, film) => { if (pictures) { mkdirSync(pictures, { recursive: true }); writeFileSync(join(pictures, `${name}.png`), sheet(film).png); } };
  for (const s of wanted) {
    try {
      const scene = s === "standing" ? standing : readFileSync(join(folder, "scenes", `${s}.js`), "utf8");
      const reviewReading = s === "reading" || s === "book";
      const film = await bake({ character, scene, given: { dir: 1 }, reviewReading });
      if (reviewReading) checkReading(film);
      if (s === "running" || s === "penning") await checkMotion(character, scene, s, shot, film);
      // Each scene says what it shows, and a scene of its own the moments it suits (the app's moods have theirs in required.json).
      if (s !== "standing" && !film.about) throw new Error("scene.about is empty: one line, what it shows");
      if (s !== "standing" && !film.occasions && !moods.includes(s)) throw new Error("scene.occasions is empty: one line, the moments it suits");
      if (s !== "standing") report.scenes.push(s);
      shot(s, film);
      if (s !== "standing") onScene?.(s, film);
    } catch (e) { report.failed[`scenes/${s}.js`] = e.message; }
  }
  // Runtime playback tolerates a broken accessory. The creator needs to
  // surface that failure, including when a body point moves during travel.
  for (const w of worn) {
    try {
      const item = readFileSync(join(folder, "worn", `${w}.js`), "utf8");
      const render = (scene, dir) => bake({ character, scene, worn:[item], strict:true, given:{[w]:1, dir} });
      shot(`worn-${w}`, await render(standing, 1));
      if (report.scenes.includes("running")) {
        const run = readFileSync(join(folder, "scenes", "running.js"), "utf8");
        for (const dir of [-1,1]) shot(`worn-${w}-run-${dir < 0 ? "left" : "right"}`, await render(run, dir));
      }
      report.worn.push(w);
    }
    catch (e) { report.failed[`worn/${w}.js`] = e.message; }
  }
  const needed = required();
  report.missing = needed.map(r => r.name).filter(n => !all.includes(n));
  // The expression of a reply is set from outside: every character must take the app's words for eyes and mouth without breaking.
  const expressions = [];
  for (const [eyes, mouth] of [["happy", "smile"], ["wide", "o"], ["sad", "frown"], ["wink", "grin"], ["cross", "open"]]) {
    try {
      const film = await bake({ character, scene: standing, given: { eyes, mouth } });
      expressions.push(film.frames);
      shot(`expression-${eyes}-${mouth}`, film);
    } catch (e) { report.failed["character.js"] = `with eyes "${eyes}" and mouth "${mouth}": ${e.message}`; break; }
  }
  if (expressions.length === 5 && !expressions.slice(1).some(frames =>
      frames.some((frame,i) => !picture(frame).equals(picture(expressions[0][i]))))) {
    report.failed["character.js"] = "All expression probes look identical. Show a visible change for the supplied eyes or mouth controls.";
  }
  if (!worn.includes("hat")) report.notes.push("no worn/hat.js: it will go without the winter cap");
  report.ok = !only?.length && !report.missing.length && !Object.keys(report.failed).length;
  return report;
}

// Every scene as a GIF that loops, and one page that shows them all, for the user to agree the scenes on: the ones
// the app needs first, each with what it is for, then its own; then each thing to wear on it as it idles or talks.
// Writes <folder>/look/<name>.gif and <folder>/look/scenes.html; what failed is in the report, as for look.
export async function review(folder) {
  // Bake once. Encode immediately so we never keep the whole pack in memory.
  const ready = new Map(), pictures = join(folder, "look");
  const checks = await inspect(folder, { pictures, onScene(name, film) {
    writeFileSync(join(pictures, name + ".gif"), gif(film, { scale: 9 }));
    ready.set(name, film.about);
  } });
  const preview = await page(folder, ready);
  return { ...checks, page: preview.page, films: preview.films, failed: { ...checks.failed, ...preview.failed },
    ok: checks.ok && !Object.keys(preview.failed).length };
}

export async function page(folder, ready = new Map()) {
  const out = join(folder, "look"), report = { pictures: out, page: join(out, "scenes.html"), films: [], failed: {} };
  let character;
  try { character = readFileSync(join(folder, "character.js"), "utf8"); } catch { report.failed["character.js"] = "there is no character.js"; return report; }
  mkdirSync(out, { recursive: true });
  const needed = required(), all = scripts(folder, "scenes"), worn = scripts(folder, "worn");
  const films = [...needed.filter(r => all.includes(r.name)).map(r => ({ name: r.name, scene: r.name, about: r.about, part: "Scenes the app needs" })),
    ...all.filter(s => !needed.some(r => r.name === s)).map(s => ({ name: s, scene: s, about: "", part: "Its own scenes" })),
    ...(all.includes("penning") ? [{ name: "drawing-steps", scene: "penning", about: "drawing steps, looking left then right, tip held still", given: { grip: 1, stride: 1 }, part: "Scenes the app needs" }] : []),
    ...(all.includes("running") ? [{ name: "running-left", scene: "running", about: "running the other way", given: { dir: -1 }, part: "Scenes the app needs" }] : []),
    ...worn.map(w => ({ name: `worn-${w}`, scene: all.includes(w === "umbrella" ? "talking" : "idle") ? (w === "umbrella" ? "talking" : "idle") : null, about: "", worn: [w], given: { [w]: 1, sign: "heart" }, part: "Things it wears" }))];
  const esc = s => String(s).replace(/[&<>"]/g, c => ({ "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;" })[c]);
  for (const f of films) {
    try {
      if (f.name === f.scene && ready.has(f.name)) {
        report.films.push(f.name); f.about ||= ready.get(f.name);
        continue;
      }
      const film = await bake({ character, scene: f.scene ? readFileSync(join(folder, "scenes", `${f.scene}.js`), "utf8") : standing, worn: (f.worn ?? []).map(w => readFileSync(join(folder, "worn", `${w}.js`), "utf8")), given: { dir: 1, ...f.given } });
      if (f.given?.stride) {
        // Slow down the four poses so the direction and contact can be inspected.
        film.frames = film.frames.slice(0,4).flatMap(frame => Array(6).fill(frame));
      }
      writeFileSync(join(out, `${f.name}.gif`), gif(film, { scale: 9 }));
      report.films.push(f.name); f.about ||= film.about || (f.worn ? `with ${f.worn[0]} on` : "");
    } catch (e) { report.failed[f.name] = e.message; f.failed = e.message; }
  }
  let name = folder; try { name = (await manualOf(character)).name || folder; } catch { /* the report says why */ }
  const parts = [...new Set(films.map(f => f.part))].map(part => `<h2>${esc(part)}</h2><div class="grid">${films.filter(f => f.part === part).map(f =>
    `<figure>${f.failed ? `<div class="bad">${esc(f.failed)}</div>` : `<img src="${esc(f.name)}.gif" alt="${esc(f.name)}">`}<figcaption><b>${esc(f.name)}</b> ${esc(f.about)}</figcaption></figure>`).join("")}</div>`).join("");
  writeFileSync(report.page, `<!DOCTYPE html><html><head><meta charset="utf-8"><title>${esc(name)}: every scene</title><style>
body{font:14px -apple-system,sans-serif;margin:24px;background:#f6f5f2;color:#222}h1{font-size:20px}h2{font-size:16px;margin-top:28px}
.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(272px,1fr));gap:14px}figure{margin:0;background:#fff;border-radius:10px;padding:10px}
img{width:252px;max-width:100%;image-rendering:pixelated;border-radius:6px}figcaption{font-size:12px;color:#555;margin-top:6px}.bad{color:#b00;font-size:12px;padding:20px}
</style></head><body><h1>${esc(name)}: every scene, playing</h1>
<p>${films.length} films. Say which to change, and how.</p>${parts}</body></html>`);
  return report;
}

// What a character folder may hold, and how much: anything else in it (pictures from look, notes) is not copied.
const most = { scenes: 300, worn: 40, text: 16000 };
const files = folder => {
  const kept = [], plain = f => { const st = lstatSync(join(folder, f)); if (st.isSymbolicLink() || !st.isFile()) throw new Error(`${f} is not a plain file`); return st.size; };
  if (plain("character.json") > 4000) throw new Error("character.json is too long"); kept.push("character.json");
  if (plain("character.js") > limits.script) throw new Error("character.js is too long"); kept.push("character.js");
  for (const f of ["character.md", "LICENSE", "LICENSE.md", "LICENSE.txt", "README.md"]) if (existsSync(join(folder, f)) || isLink(join(folder, f))) { if (plain(f) > most.text) throw new Error(`${f} is too long`); kept.push(f); }
  for (const kind of ["scenes", "worn"]) {
    if (!existsSync(join(folder, kind))) continue;
    if (lstatSync(join(folder, kind)).isSymbolicLink()) throw new Error(`${kind} is a link`);
    const names = scripts(folder, kind);
    if (names.length > most[kind]) throw new Error(`more than ${most[kind]} ${kind}`);
    for (const n of names) { if (plain(`${kind}/${n}.js`) > limits.script) throw new Error(`${kind}/${n}.js is too long`); kept.push(`${kind}/${n}.js`); }
  }
  return kept;
};
const isLink = f => { try { return lstatSync(f).isSymbolicLink(); } catch { return false; } };

const plainText = (v, most) => (typeof v === "string" ? v.replace(/[^\p{L}\p{N} ,.'()-]/gu, "").trim().slice(0, most) : "");
const placeable = (folder, player) => {
  if (isLink(folder)) throw new Error("the folder is a link");
  const m = manifest(folder);
  if (!m) throw new Error('character.json is missing, or isn\'t {"format": 1, "id": "<lower-case letters, digits and hyphens, 2 to 30 long>"}');
  if (player.characters().some(c => c.id === m.id && !c.own)) throw new Error(`"${m.id}" is already a character there: change the id in its character.json`);
  files(folder);
  return m;
};

// What the app shows before it installs a folder dropped on the mascot (the user's click puts it in place): who it
// is, how much it has, whether it replaces one of the user's own, or what is wrong with it. Nothing is copied.
export async function offer(folder, { player = playerFor(userFolder) } = {}) {
  folder = resolve(folder);
  try {
    const m = placeable(folder, player), report = await inspect(folder), title = plainText(m.title, 30) || plainText(report.name, 30) || m.id;
    const said = { id: m.id, title, titleUk: plainText(m.titleUk, 30) || title,
      about: plainText(report.about, 200), scenes: report.scenes.length, worn: report.worn.length, replaces: player.characters().some(c => c.id === m.id && c.own) };
    // Only names go to the card, never a script's own error text.
    const broken = Object.keys(report.failed).slice(0, 3);
    return report.ok ? { ok: true, ...said } : { ok: false, ...said, why: "it isn't a whole character yet" + (report.missing.length ? `: no ${report.missing.slice(0, 5).join(", ")}` : "") + (broken.length ? `; ${broken.join(", ")} failed` : "") };
  } catch (e) { return { ok: false, why: String(e.message).slice(0, 200) }; }
}

// Puts a whole character in place: checked, then its folder copied whole into the app's data folder
// (characters/<id>/), replacing one put there before. Its id is its manifest's (character.json); one that ships, or
// that comes from the user's own folders, can't be replaced. Its scripts are someone else's code: they only ever run
// in the shut-away player, and only plain files of the kinds above, within the sizes above, are copied.
// "expect": the id the user was shown; a folder whose character.json now names another is refused.
export async function install(folder, { into = storage(userFolder, "characters"), player = playerFor(userFolder), expect = null } = {}) {
  folder = resolve(folder);
  const id = placeable(folder, player).id;
  if (expect !== null && id !== expect) throw new Error("its character.json changed since it was looked at: drop it again");
  // Copied first, then the copy is what is checked and put in place: the folder can't change between the two.
  const fresh = join(into, "." + id + "." + randomUUID()), there = join(into, id);
  let report;
  try {
    for (const f of files(folder)) {
      mkdirSync(join(fresh, dirname(f)), { recursive: true });
      copyFileSync(join(folder, f), join(fresh, f));
    }
    files(fresh); if (manifest(fresh, id) === null) throw new Error("character.json changed while it was copied");
    report = await inspect(fresh);
    if (!report.ok) throw new Error("it isn't a whole character yet: " + JSON.stringify({ missing: report.missing, failed: report.failed }));
    if (existsSync(there) && into === storage(userFolder, "characters")) {
      const backup = join(userFolder, "Backups", "Characters", id + "-" + randomUUID());
      mkdirSync(backup, { recursive: true, mode: 0o700 });
      for (const f of files(there)) {
        mkdirSync(join(backup, dirname(f)), { recursive: true });
        copyFileSync(join(there, f), join(backup, f));
      }
    }
    publishCharacter(fresh, there);
  } finally { rmSync(fresh, { recursive: true, force: true }); }
  return { id, name: report.name, scenes: report.scenes.length, worn: report.worn, into: there };
}

// Keep the previous version intact until the validated directory has its final name.
export function publishCharacter(fresh, there) {
  if (!existsSync(there)) return renameSync(fresh, there);
  const old = fresh + ".previous";
  renameSync(there, old);
  try { renameSync(fresh, there); }
  catch (error) {
    if (!existsSync(there)) renameSync(old, there);
    throw error;
  }
  rmSync(old, { recursive: true, force: true });
}

// A character's folder, as it is, into <out>/<id>.buddy/ for sharing: the user's own changes from Settings and
// everything it learned stay out (they live elsewhere in the data folder).
export function exportCharacter(id, out, { player = playerFor(userFolder) } = {}) {
  const at = player.folder(id);
  if (!at) throw new Error(`there is no character "${id}"`);
  const to = join(out, `${id}.buddy`);
  if (existsSync(to)) throw new Error(`${to} is there already`);
  for (const f of files(at)) { mkdirSync(join(to, dirname(f)), { recursive: true }); copyFileSync(join(at, f), join(to, f)); }
  return { id, to };
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const [job, folder, ...rest] = process.argv.slice(2);
  try {
    if (job === "export") { console.log(JSON.stringify(exportCharacter(folder, rest[0] ?? "."), null, 1)); process.exit(0); }
    if (!folder || !existsSync(folder)) throw new Error("usage: node sketch.mjs look|page|review|check|install <folder> ... (or export <id> <folder>)");
    if (job === "look") console.log(JSON.stringify({ ...await inspect(folder, { pictures: join(folder, "look"), only: rest }), pictures: join(folder, "look"), limits: { seconds: limits.seconds, shapesPerFrame: limits.perFrame } }, null, 1));
    else if (job === "review") { const r = await review(folder); console.log(JSON.stringify(r, null, 1)); process.exitCode = r.ok ? 0 : 1; }
    else if (job === "page") { const r = await page(folder); console.log(JSON.stringify(r, null, 1)); process.exit(Object.keys(r.failed).length ? 1 : 0); }
    else if (job === "check") { const r = await inspect(folder); console.log(JSON.stringify(r, null, 1)); process.exit(r.ok ? 0 : 1); }
    else if (job === "install") console.log(JSON.stringify(await install(folder), null, 1));
    else throw new Error("usage: node sketch.mjs look|page|review|check|install <folder> ...");
  } catch (e) { console.error(e.message); process.exit(1); }
}
