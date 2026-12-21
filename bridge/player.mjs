// The player: turns a scene script into a film, which is plain data the app can show. A character and
// each of its scenes are small scripts (assistant/characters/<id>/), written by a model; they run in a separate
// process that can touch nothing (player-run.mjs), and what comes back is checked here before it goes
// anywhere. The app never runs a script: it plays frames.
import { storage } from "./storage.mjs";
import { createHash } from "node:crypto";
import { spawn } from "node:child_process";
import { readFileSync, readdirSync, mkdirSync, writeFileSync, renameSync, existsSync, lstatSync } from "node:fs";
import { join, resolve } from "node:path";
import { expand, loadConfig } from "./config.mjs";
import { fileURLToPath } from "node:url";

export const limits = { seconds: 12, fps: 15, perFrame: 400, points: 40, ms: 6000, bytes: 6_000_000, script: 60_000 };
// The room a film may draw in, in grid units: the creature stands at x 0 to 16 on the ground at y 9.
export const room = { x0: -8, x1: 24, y0: -11, y1: 11 };
const runner = fileURLToPath(new URL("./player-run.mjs", import.meta.url));
const renderer = createHash("sha256").update(readFileSync(runner)).update(readFileSync(fileURLToPath(import.meta.url))).digest("hex");
// The child's whole allowance: reading its own file. No writing, no network, no processes, no workers, no add-ons.
// And no making code from strings anywhere in it, so that even its own Function, if a script ever came by it, makes nothing.
export const childArgs = () => ["--permission", `--allow-fs-read=${runner}`, "--disallow-code-generation-from-strings", "--max-old-space-size=96", "--disable-warning=ExperimentalWarning", runner];

const colour = c => (typeof c === "string" && /^#[0-9a-fA-F]{6}$/.test(c) ? c.toLowerCase() : null);
const round = v => Math.round(v * 100) / 100;
const within = (v, a, b) => typeof v === "number" && Number.isFinite(v) && v >= a && v <= b;

// What a script drew, checked: anything out of form is dropped, and a film with nothing left is refused.
export function checkFilm(raw) {
  if (!raw || typeof raw !== "object" || !Array.isArray(raw.frames)) throw new Error("not a film");
  const fps = raw.fps === limits.fps ? limits.fps : null, seconds = raw.seconds;
  if (!fps || !within(seconds, 1, limits.seconds) || raw.frames.length !== Math.round(seconds * fps)) throw new Error("the film's length is wrong");
  let drawn = 0;
  const frames = raw.frames.map(f => (Array.isArray(f) ? f : []).slice(0, limits.perFrame + 1).flatMap(c => {
    if (!Array.isArray(c)) return [];
    if (c[0] === "s" && c.length === 2) return within(c[1], 0, 1) ? [["s", round(c[1])]] : [];      // how much of its shadow shows
    if ((c[0] === "r" || c[0] === "e") && c.length === 7) {
      const [op, x, y, w, h, col, a] = c, k = colour(col);
      if (!k || ![x, y].every(v => within(v, -64, 64)) || !within(w, 0.01, 40) || !within(h, 0.01, 40) || !within(a, 0, 1)) return [];
      if (x + w < room.x0 || x > room.x1 || y + h < room.y0 || y > room.y1 || a === 0) return [];     // off the stage, or not there at all
      return [[op, round(x), round(y), round(w), round(h), k, round(a)]];
    }
    if (c[0] === "l" && c.length === 4 && Array.isArray(c[1])) {
      const pts = c[1].slice(0, limits.points).filter(p => Array.isArray(p) && within(p[0], -64, 64) && within(p[1], -64, 64)).map(p => [round(p[0]), round(p[1])]), k = colour(c[2]);
      if (!k || pts.length < 2 || !within(c[3], 0.05, 2)) return [];
      return [["l", pts, k, round(c[3])]];
    }
    return [];
  }));
  for (const f of frames) drawn += f.filter(c => c[0] !== "s").length;
  if (!drawn) throw new Error("the film shows nothing");
  const plain = (v, most) => String(v ?? "").replace(/[^\p{L}\p{N} ,.;:!?'()-]/gu, " ").replace(/\s+/g, " ").trim().slice(0, most);
  // An entry and an exit only where both fit and leave a body of a second at least; otherwise the whole film is the body.
  const enter = Number.isFinite(raw.enter) && raw.enter >= 0 ? round(raw.enter) : 0, exit = Number.isFinite(raw.exit) && raw.exit >= 0 ? round(raw.exit) : 0;
  const staged = enter + exit > 0 && seconds - enter - exit >= 1;
  const tip = raw.penTip;
  const contact = Array.isArray(tip) && within(tip[0], room.x0, room.x1) && within(tip[1], room.y0, room.y1)
    ? { penTip: tip.slice(0, 2) } : {};
  return { ...contact, fps, seconds, loop: raw.loop === true, enter: staged ? enter : 0, exit: staged ? exit : 0, name: plain(raw.name, 40), about: plain(raw.about, 200), when: plain(raw.when, 60), occasions: plain(raw.occasions, 200), looksAround: raw.looksAround === true, frames };
}

// Starts the shut-away process with this input and gives what it printed. Rejects on any error, a script that runs long, or too much output.
function run(input, { node = process.execPath, ms = limits.ms } = {}) {
  return new Promise((resolve, reject) => {
    const child = spawn(node, childArgs(), { stdio: ["pipe", "pipe", "pipe"], env: {}, cwd: "/" });
    let out = "", err = "", done = false;
    const finish = (e, v) => { if (done) return; done = true; clearTimeout(timer); child.kill("SIGKILL"); e ? reject(e) : resolve(v); };
    const timer = setTimeout(() => finish(new Error("the script took too long")), ms);
    child.stdout.on("data", b => { out += b; if (out.length > limits.bytes) finish(new Error("the script drew too much")); });
    child.stderr.on("data", b => { if (err.length < 2000) err += b; });
    child.on("error", e => finish(e));
    child.on("close", code => {
      if (code !== 0) return finish(new Error("the script failed: " + (err.split("\n").find(l => /^(?:[A-Za-z]+)?Error(?: \[\w+\])?:/.test(l)) ?? `exit ${code}`).slice(0, 200)));
      try { finish(null, JSON.parse(out)); } catch (e) { finish(e); }
    });
    child.stdin.on("error", () => {});
    child.stdin.end(JSON.stringify(input));
  });
}

// Is the child really shut in? The borders are this Node's own (its permission system and a V8 flag), and an
// older Node knows some of them only in part (no network border) or not at all. So before the first script
// runs, a child with the same allowance tries to read a file, open a connection and make code from a string,
// and no script is run unless all three were refused.
const probe = `const out = []; const no = e => e && e.code === "ERR_ACCESS_DENIED";
try { require("fs").readFileSync("/etc/hosts"); out.push("file"); } catch (e) { if (!no(e)) out.push("file?"); }
try { Function("return 1")(); out.push("code"); } catch (e) {}
try { require("child_process").execFileSync("/bin/echo", ["x"]); out.push("process"); } catch (e) { if (!no(e)) out.push("process?"); }
const done = w => { if (w) out.push(w); console.log(out.length ? "open: " + out.join(" ") : "shut"); process.exit(0); };
try { const s = require("net").connect(9, "127.0.0.1"); s.on("error", e => done(no(e) ? "" : "network")); s.on("connect", () => done("network")); } catch (e) { done(no(e) ? "" : "network?"); }
setTimeout(() => done("network?"), 1500);`;
let shut = null;
export function shutIn(node = process.execPath) {
  return shut ??= new Promise(resolve => {
    const child = spawn(node, [...childArgs().slice(0, -1), "-e", probe], { stdio: ["ignore", "pipe", "ignore"], env: {}, cwd: "/" });
    let out = ""; child.stdout.on("data", b => { out += b; });
    const timer = setTimeout(() => child.kill("SIGKILL"), 5000);
    child.on("error", () => { clearTimeout(timer); resolve("can't be started"); });
    child.on("close", () => { clearTimeout(timer); resolve(out.trim() === "shut" ? "" : out.trim() || "gave no answer"); });
  });
}

// Runs the scripts, shut away, and gives the checked film.
export async function bake({ character, scene, worn = [], given = {}, strict = false, reviewReading = false }, options) {
  const open = await shutIn(options?.node);
  if (open) throw new Error(`this Node (${process.version}) can't shut a script away (${open}): a newer Node is needed`);
  if (![character, scene, ...worn].every(s => typeof s === "string" && s.length <= limits.script)) throw new Error("a script is missing or too long");
  const plain = Object.fromEntries(Object.entries(given ?? {}).filter(([k, v]) => /^[a-z]{1,12}$/.test(k) && (Number.isFinite(v) || (typeof v === "string" && /^[a-z]{0,20}$/.test(v)))).slice(0, 8));
  const raw = await run({ character, scene, worn, given: plain, fps: limits.fps, most: limits.seconds, perFrame: limits.perFrame, strict: strict === true, reviewReading: reviewReading === true }, options);
  const film = checkFilm(raw);
  if (reviewReading) {
    const gaze = JSON.parse(raw.gaze || "[]");
    film.gaze = Array.isArray(gaze) ? gaze.slice(0,film.frames.length).filter(Number.isFinite) : [];
  }
  return film;
}

// A character's own manual (who it is, its controls), as plain text for the scene writer.
export async function manualOf(character, options) {
  if (typeof character !== "string" || character.length > limits.script) throw new Error("a script is missing or too long");
  const open = await shutIn(options?.node);
  if (open) throw new Error(`this Node (${process.version}) can't shut a script away (${open}): a newer Node is needed`);
  const m = await run({ character, scene: "", manual: true }, options), text = (v, most) => String(v ?? "").replace(/[\u0000-\u0008\u000b-\u001f]/g, " ").slice(0, most);
  return { name: text(m.name, 60), about: text(m.about, 400), controls: text(m.controls, 12000) };
}

// Characters are folders, each one whole: <id>/character.json (its manifest: format 1 and its id), character.js,
// character.md (who it is, in words), scenes/<scene>.js and worn/<thing>.js. They are looked for in several places,
// in order, and the first that has an id wins: those that ship (assistant/characters/), then the user's own folders
// (`extra`, such as a private repository's, from config charactersPath), then the ones put in place for them
// (`own`, the app's data folder). One that ships can't be replaced or added to from a later place.
const name = s => typeof s === "string" && /^[a-zA-Z][a-zA-Z0-9-]{0,39}$/.test(s);
export const characterId = s => typeof s === "string" && /^[a-z][a-z0-9-]{1,29}$/.test(s);
export const shippedCharacters = fileURLToPath(new URL("../assistant/characters", import.meta.url));
const scriptsFolder = fileURLToPath(new URL("../assistant/scripts", import.meta.url));
// The scenes every character must have, because the app shows them by name: [{ name, about, loop }].
export const required = () => JSON.parse(readFileSync(`${scriptsFolder}/required.json`, "utf8"));
// A folder's manifest, if it is one of format 1 that names this id; null otherwise.
export function manifest(folder, id) {
  try {
    if (lstatSync(folder).isSymbolicLink()) return null;
    const m = JSON.parse(readFileSync(join(folder, "character.json"), "utf8"));
    return m && m.format === 1 && characterId(m.id) && (id === undefined || m.id === id) ? m : null;
  } catch { return null; }
}
// The player as the app has it, for this data folder: besides those that ship, the user's own folders (charactersPath
// in the settings file: one or a list, such as a private repository's), then those put in place in the data folder.
export const playerFor = (folder, config = loadConfig()) => createPlayer({
  extra: [config.charactersPath ?? []].flat().filter(p => typeof p === "string" && p.trim()).map(p => resolve(expand(p))),
  own: storage(folder, "characters"), made: id => storage(folder, "made-worn", id) });
// "made": where things to wear made for a character are kept, apart from those it has, which
// they never replace: <made>/<character>/<name>.js. The app lists that folder in Settings, where the user can remove one.
export function createPlayer({ shipped = shippedCharacters, extra = [], own = null, made = null, options } = {}) {
  const roots = [shipped, ...extra, own].filter(r => typeof r === "string" && r);
  const replays = new Map(), sources = new WeakMap();
  let lastManual;
  const ids = root => { try { return readdirSync(root).filter(d => characterId(d) && manifest(join(root, d), d)).sort(); } catch { return []; } };
  const where = character => { for (const r of roots) if (ids(r).includes(character)) return join(r, character); return null; };
  // A script is read only as a plain file of its own: a link could hand the scene writer any file on the Mac.
  const plainScript = f => { const st = lstatSync(f); if (st.isSymbolicLink() || !st.isFile()) throw new Error("a script isn't a plain file"); if (st.size > limits.script * 4) throw new Error("a script is too long");
    const text = readFileSync(f, "utf8"); if (text.length > limits.script) throw new Error("a script is too long"); return text; };
  const read = (character, p) => { const at = where(character); if (!at) throw new Error("no such character"); return plainScript(join(at, p)); };
  const list = (character, kind) => { const at = where(character); if (!at) return []; try { return readdirSync(join(at, kind)).filter(f => f.endsWith(".js")).map(f => f.slice(0, -3)).filter(name).sort(); } catch { return []; } };
  const madeFolder = character => (typeof made === "function" ? made(character) : made ? join(made, character) : null);
  const madeNames = character => { const f = madeFolder(character); if (!f) return []; try { return readdirSync(f).filter(x => x.endsWith(".js")).map(x => x.slice(0, -3)).filter(name).sort(); } catch { return []; } };
  const wornNames = character => { const has = list(character, "worn"); return [...has, ...madeNames(character).filter(w => !has.includes(w))]; };
  const wornScript = (character, w) => {
    if (list(character, "worn").includes(w)) return read(character, `worn/${w}.js`);
    return plainScript(`${madeFolder(character)}/${w}.js`);
  };
  const wornOf = (character, worn) => { const has = wornNames(character); return worn.filter(w => has.includes(w)).slice(0, 4).map(w => wornScript(character, w)); };
  return {
    // "worn": the names of things it has on (worn/<name>.js in its folder), drawn in every scene. One it has no script for is left out.
    async film(character, scene, given = {}, worn = [], previous = null) {
      if (!name(character) || !name(scene) || !Array.isArray(worn) || !worn.every(name)) throw new Error("no such scene");
      const input = { character: read(character, "character.js"), scene: read(character, "scenes/" + scene + ".js"),
        given: scene === "penning" ? { ...given, grip: 1 } : given, worn: wornOf(character, worn) };
      const source = createHash("sha256").update(renderer).update(JSON.stringify({ ...input, given: Object.entries(input.given).sort(([a],[b]) => a.localeCompare(b)) })).digest("hex");
      if (previous === source) return null;
      const film = { ...await bake(input, options), name: scene };
      sources.set(film, source);
      return film;
    },
    scenes(character) { return name(character) ? list(character, "scenes") : []; },
    worn(character) { return name(character) ? wornNames(character) : []; },
    wornText(character, w) { if (!name(character) || !name(w) || !wornNames(character).includes(w)) throw new Error("no such thing"); return wornScript(character, w); },
    // A thing to wear just written: run strictly in a few scenes that move the body most (an error in any fails it, so
    // the writer hears why), and include those poses in the review alongside idle.
    async tryWorn(character, script) {
      if (!name(character) || typeof script !== "string") throw new Error("no such character");
      const body = read(character, "character.js"), scenes = list(character, "scenes");
      const poses = [];
      for (const s of ["dancing", "running", "celebrating"].filter(s => scenes.includes(s))) {
        const moving = await bake({ character: body, scene: read(character, "scenes/" + s + ".js"), worn: [script], strict: true }, options);
        poses.push(moving.frames);
      }
      const idle = await bake({ character: body, scene: read(character, "scenes/idle.js"), worn: [script], strict: true }, options);
      return { ...idle, poses };
    },
    // Kept for good under a name of its own: never one it has already.
    keepWorn(character, wanted, script) {
      const f = madeFolder(character);
      if (!f || !name(character) || typeof script !== "string" || script.length > limits.script) throw new Error("it can't be kept");
      const base = String(wanted ?? "").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-+|-+$/g, "").replace(/^[^a-z]+/, "").slice(0, 30) || "costume";
      const has = new Set(wornNames(character)); let w = base;
      for (let i = 2; has.has(w) || existsSync(`${f}/${w}.js`); i++) w = `${base}-${i}`;
      mkdirSync(f, { recursive: true }); writeFileSync(`${f}/${w}.js.tmp`, script, { mode: 0o600 }); renameSync(`${f}/${w}.js.tmp`, `${f}/${w}.js`);
      return w;
    },
    // Every character there is, each once, in the order of the places: own is true for one put in the app's data folder.
    characters() { const seen = new Set(); return roots.flatMap(r => ids(r).filter(id => !seen.has(id) && seen.add(id)).map(id => ({ id, own: r === own, shipped: r === shipped, folder: join(r, id) }))); },
    folder(character) { return characterId(character) ? where(character) : null; },
    // A scene that isn't one of the shipped ones (written for the user and kept by the app): its script comes with the request.
    // Identify the exact sources that produced this film, even after an edit
    // under the same character or costume name. Nothing is added to the film.
    sourceOf(film) { return sources.get(film); },
    async filmOf(character, script, given = {}, worn = []) {
      if (!name(character) || !Array.isArray(worn) || !worn.every(name)) throw new Error("no such scene");
      const input = { character: read(character, "character.js"), scene: script, given, worn: wornOf(character, worn) };
      // The exact sources include costume edits under the same name. Keep only a few recent films.
      const key = JSON.stringify(input);
      const hit = replays.get(key);
      if (hit) return hit;
      // Two callers can arrive before the same sandbox render finishes.
      // Identical inputs share the work. A failure is evicted immediately.
      const pending = bake(input, options).then(film => {
        sources.set(film, createHash("sha256").update(key).digest("hex"));
        return film;
      });
      if (replays.size >= 4) replays.delete(replays.keys().next().value);
      replays.set(key, pending);
      try { return await pending; }
      catch (error) {
        if (replays.get(key) === pending) replays.delete(key);
        throw error;
      }
    },
    // What every scene of a character says about itself: for the app, which finds its pastimes this way
    // (a scene the app doesn't call by name is one), with when each fits and how long it lasts.
    async describe(character) {
      if (!name(character)) throw new Error("no such character");
      const all = list(character, "scenes").slice(0, 300), sources = Object.fromEntries(all.map(s => [s, read(character, `scenes/${s}.js`)]));
      const open = await shutIn(options?.node);
      if (open) throw new Error(`this Node (${process.version}) can't shut a script away (${open}): a newer Node is needed`);
      const said = await run({ describe: sources }, options), moments = Object.fromEntries(required().map(r => [r.name, r.about]));
      const plain = (v, most) => String(v ?? "").replace(/[^\p{L}\p{N} ,.;:!?'()-]/gu, " ").replace(/\s+/g, " ").trim().slice(0, most);
      return all.map(s => { const d = Array.isArray(said?.[s]) ? said[s] : []; return { name: s, about: plain(d[0], 200), when: plain(d[1], 60).toLowerCase(), seconds: within(d[2], 1, limits.seconds) ? d[2] : 0, loop: d[3] === true, occasions: plain(d[4], 200), ...(moments[s] ? { moment: plain(moments[s], 200) } : {}) }; });
    },
    async manual(character) {
      if (!name(character)) throw new Error("no such character");
      // Check the actual file on each use. Only the last successful, immutable manual stays in memory.
      const source = read(character, "character.js");
      if (lastManual?.source === source) return lastManual.value;
      const value = Object.freeze(await manualOf(source, options));
      lastManual = { source, value };
      return value;
    },
    script(character, scene) { return name(character) && name(scene) ? read(character, `scenes/${scene}.js`) : ""; },
  };
}
