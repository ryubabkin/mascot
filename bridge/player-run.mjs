// Runs one scene script and prints what it drew, frame by frame. Started by player.mjs as a process of
// its own with Node's permission system on: it can read this file and nothing else, has no network,
// can't start processes or workers, and is killed if it takes too long. The scripts are written by a
// model, so nothing they do is trusted: they get the language's own Math and the drawing calls, and what
// comes out is text, checked again by the caller.
import vm from "node:vm";

let input = "";
for await (const chunk of process.stdin) input += chunk;
const { character, scene, worn = [], given = {}, fps = 15, most = 12, perFrame = 400, manual = false, describe = null, strict = false, reviewReading = false } = JSON.parse(input);

// What each of many scenes says about itself (what it shows, when it fits, how long it is, the occasions it suits), without drawing
// any of them: each in a world of its own, and only text comes back.
if (describe) {
  const said = {};
  for (const [name, source] of Object.entries(describe).slice(0, 300)) {
    try {
      const own = vm.createContext(Object.create(null), { codeGeneration: { strings: false, wasm: false } });
      vm.runInContext("var scene = null;", own);
      vm.runInContext(String(source), own, { timeout: 300 });
      const v = vm.runInContext('JSON.stringify([String(scene.about ?? ""), String(scene.when ?? ""), +scene.seconds, scene.loop === true, String(scene.occasions ?? "")])', own, { timeout: 100 });
      if (typeof v === "string" && v.length < 2000) said[name] = JSON.parse(v);
    } catch { /* a scene that can't be read says nothing */ }
  }
  process.stdout.write(JSON.stringify(said)); process.exit(0);
}

// A world of its own: no require, no process, no timers, and no making code from strings. Nothing of
// this process is handed in, not even Math or the drawing calls: an object from outside carries the
// outside's Function with it, and that makes code from a string here, where process is. So the drawing
// calls are defined inside, from this text, and only numbers and text come back out.
const box = vm.createContext(Object.create(null), { codeGeneration: { strings: false, wasm: false } });
vm.runInContext(`"use strict";
var character = null, scene = null, worn = null, worns = [], given = null, pose = null, strictWorn = false;
const { d, __frame, __missed } = (() => {
  const perFrame = ${Math.max(1, Math.min(2000, Math.round(+perFrame) || 400))};
  const cmds = []; let shade = 1, secondsIntoScene = 0, contactNumber = 0;
  const misses = Object.create(null), values = Object.values;      // by contact, over the whole film: the writer mends them all at once
  const num = v => (Number.isFinite(+v) ? +v : 0);
  const add = c => { if (cmds.length < perFrame) cmds.push(c); };
  const d = {
    px: (x, y, w, h, c, a) => add(["r", num(x), num(y), num(w), num(h), String(c), a === undefined ? 1 : num(a)]),
    box: (x, y, w, h, c, th = 0.25) => { for (const r of [[x, y, w, th], [x, y + h - th, w, th], [x, y, th, h], [x + w - th, y, th, h]]) add(["r", ...r.map(num), String(c), 1]); },
    oval: (x, y, w, h, c, a) => add(["e", num(x), num(y), num(w), num(h), String(c), a === undefined ? 1 : num(a)]),
    line: (pts, c, width = 0.25) => add(["l", Array.from(pts ?? []).slice(0, 40).map(p => [num(p?.[0]), num(p?.[1])]), String(c), num(width)]),
    // How much of its shadow shows on the ground: 1 by default, less as it sinks into it.
    // Check the points actually used by a scene during a contact phase.
    // This runs inside the same restricted context as the drawing code.
    contact: (hand, target) => {
      const coords = [hand?.[0], hand?.[1], target?.[0], target?.[1]];
      if (!coords.every(Number.isFinite)) throw Error("contact needs two finite [x,y] points");
      contactNumber++;
      const dx = coords[2] - coords[0], dy = coords[3] - coords[1];
      if (Math.hypot(dx,dy) <= 0.5) return;
      const miss = misses[contactNumber] ??= { frames: 0, x: [dx, dx], y: [dy, dy], first: "target minus tip (" + dx.toFixed(2) + "," + dy.toFixed(2) +
        ") at t=" + secondsIntoScene.toFixed(3) + "s, contact " + contactNumber +
        ", tip (" + coords[0].toFixed(2) + "," + coords[1].toFixed(2) +
        "), target (" + coords[2].toFixed(2) + "," + coords[3].toFixed(2) + ")" };
      miss.frames++;
      miss.x = [Math.min(miss.x[0], dx), Math.max(miss.x[1], dx)]; miss.y = [Math.min(miss.y[0], dy), Math.max(miss.y[1], dy)];
    },
    shadow: k => { shade = Math.max(0, Math.min(1, num(k))); },
    step: (t, perSecond) => Math.floor(num(t) * num(perSecond)),
    between: (a, b, k) => num(a) + (num(b) - num(a)) * Math.max(0, Math.min(1, num(k))),
  };
  // One frame: what the scene drew at this moment, as text.
  const frame = (t, k, step) => { cmds.length = 0; shade = 1; secondsIntoScene = t; contactNumber = 0; scene.draw(t, k, d, c => pose(t, c, step), given); return JSON.stringify([["s", shade], ...cmds]); };
  const range = v => v.map(n => n.toFixed(2)).join(" to ");
  const missed = () => values(misses).slice(0, 3).map(m => "contact missed: " + m.first + (m.frames > 1 ? "; in " + m.frames + " frames, x off by " + range(m.x) + ", y by " + range(m.y) : "")).join(". Also ");
  return { d, __frame: frame, __missed: missed };
})();`, box);
// Only text and numbers cross back: a value of another kind is the script's own object, and is not touched here.
const text = (code, ms = 200) => { try { const v = vm.runInContext(code, box, { timeout: ms }); return typeof v === "string" ? v : ""; } catch { return ""; } };
const words = code => text(`String(${code} ?? "")`);
// Things worn first, each on its own (one that fails is left out), so none can replace the creature, which comes after.
// strict: a thing worn being tried (a costume just written) fails the film instead, so the writer hears why.
for (const w of worn.slice(0, 4)) { try { vm.runInContext("worn = null;\n" + String(w) + "\nif (worn) worns.push(worn);", box, { timeout: 1000 }); } catch (e) { if (strict) throw e; } }
vm.runInContext(`strictWorn = ${strict === true}`, box);
vm.runInContext(String(character), box, { timeout: 1000 });
// The character's own manual, for whoever writes its scenes: text only.
if (manual) { process.stdout.write(JSON.stringify({ name: words("character.name"), about: words("character.about"), controls: words("character.controls") })); process.exit(0); }
vm.runInContext(String(scene), box, { timeout: 1000 });
// What the app knows that a scene may use (which way it is running): plain numbers and short words, checked by the caller.
vm.runInContext("given = " + JSON.stringify(given), box);
// Things worn are drawn right after the creature, at the points it reports for that frame.
// A thing worn may also set controls (an umbrella held up), and a reply's expression sets the eyes and the mouth.
// Each thing worn goes on a spot of the body (its "on": head, eyes, hand), and a scene names the spots it uses itself
// ("covers": its own cap, shut eyes, a hand holding a cup): a thing worn there is left off in that scene.
vm.runInContext(`{
  const covers = scene && Array.isArray(scene.covers) ? scene.covers.map(String) : [];
  worns = worns.filter(w => !(w && typeof w.on === "string" && covers.includes(w.on)));
  // One thing a spot: the last named wins (a costume's own hat over the woolly one).
  worns = worns.filter((w, i) => !(w && typeof w.on === "string" && worns.slice(i + 1).some(o => o && o.on === w.on)));
  // What is on the head first: it reports its own top (over), so what comes after (a sign, an umbrella) sits over it.
  worns.sort((a, b) => (b && b.on === "head") - (a && a.on === "head"));
}`, box, { timeout: 200 });
// Creator only. Collect the horizontal look in the scene's own context.
// Nothing from the host crosses into the script, and normal films do no tracing.
if (reviewReading) vm.runInContext("const __readingGaze = [];", box);
vm.runInContext(`pose = (t, c, step) => {
  c = Object.assign({}, c || {});
  for (const w of worns) Object.assign(c, w.controls || {});
  // Desktop tools hold frame zero. The normal blink also starts at zero.
  if (t === 0 && given.grip === 1 && c.blink == null) c.blink = false;
  if (given.eyes) c.eyes = given.eyes;
  // Following the pointer: only where the scene leaves the eyes alone, so a sip keeps them shut.
  else if (given.gaze && c.eyes == null && c.look == null && c.watch == null) c.eyes = given.gaze;
  if (given.mouth) c.mouth = given.mouth;
  // Freeze the scene's grip and all props. Only the character advances its feet.
  // Walk in place so a profile character never swaps the side holding the pen.
  if (step != null) {
    c.legs = "walk"; c.dir = 0; c.travelStep = step % 2; c.blink = false;
    c.watch = null; c.eyes = "open"; c.look = [step < 2 ? -0.9 : 0.9, 0];
  }
  ${reviewReading ? "if (__readingGaze.length < 180) __readingGaze.push(c.watch ? c.watch[0] - 8 : c.look?.[0] ?? null);" : ""}
  const bodyTime = step == null ? t : (step % 2) * 0.13;
  const p = Object.assign({}, character.draw(d, bodyTime, c));
  // over: the top of whatever is on its head, where a sign floats and thinking dots rise; its head's top until a hat
  // says otherwise. top stays the head itself, which glasses and a held umbrella go by.
  if (p.top && Number.isFinite(+p.top.x) && Number.isFinite(+p.top.y)) p.over = { x: +p.top.x, y: +p.top.y };
  // A thing worn may return points of its own ({ over } at the top of a hat): the things after it and the scene get those.
  for (const w of worns) {
    try {
      const more = w.draw(d, t, p, c, given);
      if (more && typeof more === "object") for (const [name, at] of Object.entries(more)) if (p[name] && at && Number.isFinite(+at.x) && Number.isFinite(+at.y)) p[name] = { x: +at.x, y: +at.y };
    } catch (e) { if (strictWorn) throw e; /* else left off this frame */ }
  }
  return p;
}`, box);
const stride = given.grip === 1 && given.stride === 1;
const length = Number(text("String(+scene.seconds)")), seconds = stride ? 1 : Math.max(1, Math.min(most, Number.isFinite(length) ? length : 0)), frames = [];
for (let i = 0; i < Math.round(seconds * fps); i++) {
  const t = i / fps, frame = vm.runInContext(stride ? `__frame(0, 0, ${i % 4})` : `__frame(${t}, ${t / seconds})`, box, { timeout: 200 });
  if (typeof frame !== "string") throw new Error("a frame is not text");
  frames.push(frame);
}
// Not through words(): a script that breaks the report must not pass for one with no misses.
const missed = vm.runInContext("__missed()", box, { timeout: 200 });
if (typeof missed !== "string") throw new Error("the contact check failed");
if (missed) throw new Error(missed);
// Stages: seconds of entry at the start and of exit at the end; what is between is the body that goes round.
const stage = part => +text(`String(+(scene.stages && scene.stages.${part}) || 0)`) || 0;
const penTip = [0, 1].map(i => Number(text("String(scene.penTip?.[" + i + "])") || "NaN"));
const gaze = reviewReading ? text("JSON.stringify(__readingGaze)") : undefined;
const head = JSON.stringify({ gaze, penTip, fps, seconds, loop: text("String(scene.loop === true)") === "true", enter: stage("enter"), exit: stage("exit"), name: words("scene.name"), about: words("scene.about"), when: words("scene.when"), occasions: words("scene.occasions"), looksAround: text("String(scene.looksAround === true)") === "true" });
process.stdout.write(head.slice(0, -1) + ',"frames":[' + frames.join(",") + "]}");
