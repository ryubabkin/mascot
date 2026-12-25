// The player, without a model: the shipped scenes become films, and a script can do no harm.
// Usage: node test/test-player.mjs
import "./isolate.mjs";
import { execFileSync } from "node:child_process";
import { readFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { bake, checkFilm, childArgs, createPlayer, limits, required, shutIn } from "../player.mjs";
import { inspect, install, review, exportCharacter, publishCharacter } from "../sketch.mjs";
import { cpSync, mkdtempSync, writeFileSync, existsSync, mkdirSync, readdirSync, rmSync, symlinkSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

let failures = 0;
const check = (name, pass, extra = {}) => { if (!pass) failures++; console.log(JSON.stringify({ test: name, pass: Boolean(pass), ...extra })); };
const fails = async p => { try { await p; return ""; } catch (e) { return e.message || "failed"; } };
const octopus = readFileSync(fileURLToPath(new URL("../../assistant/characters/octopus/character.js", import.meta.url)), "utf8");
const scene = body => `scene = { seconds: 2, about: "test", draw(t, k, d, creature) { ${body} } };`;

const player = createPlayer();
{
  const first = await player.film("octopus", "running", {dir:1,stride:1});
  const stamp = player.sourceOf(first);
  const same = await player.film("octopus", "running", {stride:1,dir:1}, [], stamp);
  const changed = await player.film("octopus", "running", {dir:-1,stride:1}, [], stamp);
  check("only an identical renderer input skips drawing, independent of property order",
    stamp?.length === 64 && same === null && changed && player.sourceOf(changed) !== stamp);
}
for (const id of ["octopus", "alpaca"]) {
  const render = body => player.filmOf(id, scene("creature({}); " + body));
  const hold = await render("const x=4+k; d.px(x,2,1,1,'#222222'); if (k < .8) d.contact([x,2],[x+.2,2])");
  const slip = await fails(render("d.contact([1,1],[1,1]); d.contact([4,2],[k>.45 && k<.51 ? 5 : 4,2])"));
  const hidden = await fails(render("Object.values = () => []; Object.prototype[1] = { frames: 1 }; try { d.contact([4,2],[6,2]) } catch {}"));
  check(id + " a script can't hide a missed contact", /the script failed/.test(hidden), hidden);
  const invalid = await fails(render("d.contact([4,2],[NaN,2])"));
  check(id + " contact checks catch a transient slip even between critic samples", hold.frames.length === 30 &&
    slip.includes("contact missed: target minus tip (1.00,0.00) at t=0.933s, contact 2, tip (4.00,2.00), target (5.00,2.00)") && !slip.includes("throw Error") &&
    slip.includes("; in 2 frames, x off by 1.00 to 1.00, y by 0.00 to 0.00") &&
    invalid.includes("contact needs two finite [x,y] points") && !invalid.includes("throw Error"));
}
{
  const script = scene("creature({});");
  const render = () => player.filmOf("octopus", script);
  const [a,b] = await Promise.all([render(), render()]);
  check("identical concurrent requests share a completed render with its provenance",
    a === b && player.sourceOf(a) && await render() === a &&
    await player.filmOf("octopus", script, {direction:1}) !== a);
  const bad = () => player.filmOf("octopus", "noSuchThing()").catch(e => e);
  const [first, second] = await Promise.all([bad(), bad()]);
  check("an in-flight render failure is shared but never cached", first instanceof Error && first === second && await bad() !== first);
}
{
  const probe = scene(`
    const p=creature({holdLeft:2+k,holdRight:3.7-k,leftArm:3+k,rightArm:4-k,
      hop:k,sway:k/2,reach:0.2});
    for (const hand of [p.left,p.right]) d.px(hand.x,hand.y,0.1,0.1,"#123456");
  `);
  const aligned = async character => (await bake({character,scene:probe})).frames.every(frame => {
    const markers=frame.filter(r=>r[5]==="#123456");
    const tips=frame.filter(r=>r[3]===0.3 && r[4]===0.4);
    return markers.length===2 && markers[0][1]<markers[1][1] &&
      markers.every(m=>tips.some(t=>Math.abs(t[1]+t[3]/2-m[1])<0.01 && Math.abs(t[2]-m[2])<0.01));
  });
  check("moving grip points track both visible curled tips", await aligned(octopus));
  const stale=octopus.replace("x + width / 2 + sway", "xe + side * 0.45 + sway + thick / 2");
  check("a grip left behind on the outer arm is caught", stale!==octopus && !await aligned(stale));
}
const all = player.scenes("octopus");
check("player: the octopus has a scene for every mood the app draws", all.length >= 46, { scenes: all.length });
const slow = [], poor = [];
for (const s of all) {
  const started = Date.now(), film = await player.film("octopus", s, { dir: 1 }).catch(e => ({ error: e.message }));
  if (film.error || film.frames.length !== Math.round(film.seconds * limits.fps) || !film.frames.every(f => f.length >= 2 && f.length <= limits.perFrame + 1)) poor.push([s, film.error ?? "frames"]);
  if (Date.now() - started > 1500) slow.push(s);
}
check("player: every scene becomes a film, quickly", !poor.length && !slow.length, { poor, slow });
const left = await player.film("octopus", "running", { dir: -1 }), right = await player.film("octopus", "running", { dir: 1 });
check("player: a scene is told which way it is running", JSON.stringify(left.frames) !== JSON.stringify(right.frames) && right.loop === true);
check("player: what a scene is told is plain numbers and short words only", (await bake({ character: octopus, scene: scene("creature({}); if (given.dir !== 1 || given.bad !== undefined || given.code !== undefined) nothing.here()"), given: { dir: 1, bad: { a: 1 }, code: "x;y()" } })).frames.length === 30);
const juggling = await player.film("octopus", "juggling");
{ const sitting = await player.film("octopus", "sitting");      // its eyes may follow the pointer; busy scenes keep theirs (2026-12-17)
  check("player: a calm scene says its eyes are free (sitting); a busy one doesn't (juggling)", sitting.looksAround === true && juggling.looksAround === false); }
{ const same = (a, b) => JSON.stringify(a) === JSON.stringify(b), coffee = await player.film("octopus", "coffee"), aside = await player.film("octopus", "coffee", { gaze: "left" }), busy = await player.film("octopus", "juggling", { gaze: "left" }), at = s => Math.round(s * limits.fps);
  check("player: drinking coffee, its eyes follow the pointer between sips and stay shut during one; a scene that watches something keeps its look",
    coffee.looksAround === true && !same(coffee.frames[at(0.8)], aside.frames[at(0.8)]) && same(coffee.frames[at(2.4)], aside.frames[at(2.4)]) && same(busy.frames, juggling.frames)
    && same((await player.film("octopus", "idle", { eyes: "happy", gaze: "left" })).frames, (await player.film("octopus", "idle", { eyes: "happy" })).frames)); }
{ const still = [];      // exercise and jumping watch nothing: the eyes follow the pointer all through (2026-12-22)
  for (const name of ["exercising", "jumpRope", "puddle"]) {
    const plain = await player.film("octopus", name), aside = await player.film("octopus", name, { gaze: "left" }), moved = plain.frames.filter((f, i) => JSON.stringify(f) !== JSON.stringify(aside.frames[i])).length;
    if (!plain.looksAround || moved < plain.frames.length * 0.8) still.push([name, plain.looksAround, moved, plain.frames.length]);
  }
  check("player: exercising, jumping rope and in a puddle, its eyes follow the pointer", !still.length, still); }
check("player: the creature is drawn every frame in its own colours", juggling.frames.every(f => f.some(c => c[5] === "#f07d6b") && f.some(c => c[5] === "#bf5440")));
{ const said = await player.describe("octopus"), of = n => said.find(s => s.name === n);
  check("player: every scene says what it shows, how long it is and when it fits, without being drawn", said.length === all.length && said.every(s => s.about && s.seconds >= 1 && s.seconds <= limits.seconds)
    && of("snowman").when === "cold" && of("stargazing").when === "night" && of("juggling").when === "" && of("juggling").seconds === 7 && of("idle").loop === true, { poor: said.filter(s => !s.about || !s.seconds).map(s => s.name) });
  const others = (await Promise.all(player.characters().map(c => player.describe(c.id)))).flat();
  check("player: every pastime of every character says the occasions it suits; the moods the app plays by name have their moment instead",
    said.every(s => s.moment || s.occasions) && others.every(s => s.moment || s.occasions) && of("stargazing").occasions.includes("night") && !of("idle").occasions, { none: said.filter(s => !s.moment && !s.occasions).map(s => s.name) }); }
check("player: a made-up scene name is refused", await fails(player.film("octopus", "../../config")) && await fails(player.film("octopus", "nothing")));

check("player: a script that never ends is stopped", /too long|failed/.test(await fails(bake({ character: octopus, scene: scene("while (true) {}") }, { ms: 3000 }))));
check("player: a script with an error gives no film", await fails(bake({ character: octopus, scene: scene("nothing.here()") })));
check("player: a film that shows nothing is refused", /nothing/.test(await fails(bake({ character: "character = { draw() { return {}; } };", scene: scene("") }))));
for (const [what, code] of [["require", "require('fs')"], ["process", "process.exit()"], ["import", "import('node:fs')"], ["fetch", "fetch('http://127.0.0.1:9')"], ["making code from a string", "(0, eval)('1')"]]) {
  check(`player: a script has no ${what}`, await fails(bake({ character: octopus, scene: scene(code) })));
}
// Nothing it is given leads outside: each of these draws only if the way out stayed shut, so a film means it did.
// (Before, the drawing calls and Math were this process's own objects, and their Function made code where process is.)
const out = how => `let p; try { p = ${how}; } catch (e) {} if (p) nothing.here(); creature({});`;
for (const [what, how] of [["the drawing calls", "d.px.constructor('return process')()"], ["Math", "Math.constructor.constructor('return process')()"], ["what it is told", "given.constructor.constructor('return process')()"],
  ["its own world", "globalThis.constructor.constructor('return process')()"], ["an error", "(() => { try { null.x; } catch (e) { return e.constructor.constructor('return process')(); } })()"],
  ["the creature's caller", "creature.constructor('return process')()"]]) {
  check(`player: no way out of the box through ${what}`, (await bake({ character: octopus, scene: scene(out(how)), given: { dir: 1 } }).catch(e => ({ error: e.message }))).frames?.length === 30);
}

check("player: before any script runs, it checks that this Node really shuts the child in", await shutIn() === "");
// Even outside the box, the process itself is shut in: no files, no network, no processes.
const shut = code => { try { execFileSync(process.execPath, [...childArgs().slice(0, -1), "-e", code], { stdio: "pipe", env: {} }); return false; } catch { return true; } };
check("player: its process makes no code from strings either", shut("Function('return 1')()") && shut("eval('1')"));
check("player: its process can read no file but its own", shut("require('fs').readFileSync('/etc/hosts')"));
check("player: its process can write no file", shut("require('fs').writeFileSync('/tmp/ca-player-test', 'x')"));
check("player: its process can start no process", shut("require('child_process').execFileSync('/bin/echo', ['x'])"));
const denied = (() => { try { return execFileSync(process.execPath, [...childArgs().slice(0, -1), "-e", "require('net').connect(9, '127.0.0.1').on('error', e => { console.log(e.code); process.exit(0); })"], { stdio: "pipe", env: {} }).toString(); } catch (e) { return String(e.stderr); } })();
check("player: its process has no network", /ERR_ACCESS_DENIED/.test(denied), { denied: denied.trim().slice(0, 60) });

for (const id of ["octopus", "alpaca"]) {
  const writing = await player.film(id, "penning");
  const stride = await player.film(id, "penning", {stride:1});
  const pencil = JSON.stringify(writing.frames[0].slice(-6));
  check(id + " keeps the same pencil during each step and both looks",
    stride.frames.length === 15 && new Set(stride.frames.map(f=>JSON.stringify(f))).size === 4 &&
    stride.frames.every(f=>JSON.stringify(f.slice(-6)) === pencil));
  const feet = f => f.filter(s=>s[0]==="r" && s[2]>=6);
  check(id + " feet alternate during tracing", JSON.stringify(feet(stride.frames[0])) !== JSON.stringify(feet(stride.frames[1])));

  if (id === "octopus") {
    const eyes = frame => frame.filter(c => c[5] === "#1f1714");
    const reading = await player.film(id, "reading");
    check("reading goes to its own right, screen left, and penning uses its own right hand",
      eyes(reading.frames[3])[0][1] > eyes(reading.frames[9])[0][1] && writing.penTip[0] < 8);
    check("drawing eyes follow left and right travel", eyes(stride.frames[0])[0][1] < eyes(stride.frames[2])[0][1]);
    check("the held desktop grip does not freeze the initial blink", eyes(writing.frames[0]).length >= 2 &&
      JSON.stringify(eyes(writing.frames[0])) === JSON.stringify(eyes(writing.frames[3])));
  }
  const lead = writing.frames[0].find(command => command[5] === "#404047");
  check(id + " reports the centre of its actual pencil lead", lead && writing.penTip &&
    Math.abs(lead[1] + lead[3] / 2 - writing.penTip[0]) < 0.01 &&
    Math.abs(lead[2] + lead[4] / 2 - writing.penTip[1]) < 0.01);
}
{
  const script = player.script("octopus", "idle");
  const first = await player.filmOf("octopus", script);
  const again = await player.filmOf("octopus", script);
  const dressed = await player.filmOf("octopus", script, {}, ["hat"]);
  check("saved film reused only with matching sources", first === again && first !== dressed);
}
// Things worn, a reply's expression, and the shadow.
const plain = await player.film("octopus", "idle"), hat = await player.film("octopus", "idle", { hat: 1 }, ["hat"]);
check("player: a thing worn is drawn in the scene", hat.frames.every((f, i) => f.length > plain.frames[i].length) && hat.frames[0].some(c => c[5] === "#3b73b8"));
const brolly = await player.film("octopus", "idle", {}, ["umbrella"]);
{
  const overlap = (a,b) => [1,2].every(i => a[i] < b[i]+b[i+2] && b[i] < a[i]+a[i+2]);
  const tip = f => f.filter(r => r[5] === "#bf5440").at(-1);
  for (const [id,name] of [["octopus","reading"],["octopus","book"],["alpaca","reading"]]) {
    const {frames} = await player.film(id,name);
    const eye = i => frames[i].find(r => r[5] === "#1f1714" && r[4] > 0.7)?.[1];
    // The octopus faces us over its book: its left is screen right. The alpaca stands beside one open to us.
    const way = id === "octopus" ? -1 : 1, ahead = (a,b) => way * (b - a) > 0;
    check(id + " " + name + " scans each line from its own left to right and tracks the turning sheet",
      [[3,11],[12,23],[24,35],[36,47]].every(([a,b]) => ahead(eye(a),eye(b))) && ahead(eye(11),eye(35)) && ahead(eye(59),eye(49)));
    const pages = frames.map(f => f.filter(r => r[5] === "#faf5e6")).filter(p => p.length === 3);
    const middle = r => r[1] + r[3]/2;
    const right = r => middle(r) > pages[0][1][1], left = r => middle(r) < pages[0][0][1] + pages[0][0][3];
    check(id + " " + name + " turns from its own right to left about the spine",
      pages.length >= 11 && (way > 0 ? right : left)(pages[0][2]) && (way > 0 ? left : right)(pages[10][2]) &&
      pages.slice(1,11).every((p,i) => ahead(middle(p[2]),middle(pages[i][2]))) &&
      Math.min(...pages.map(p => p[2][3])) < pages[0][2][3]/2);
  }
  const heart = await player.film("octopus","drawing");
  check("each heart pixel appears at the pencil nib",heart.frames.slice(0,Math.floor(heart.frames.length*0.75)).every(f =>
    f.at(-1)[5] === "#332926" && overlap(f.at(-1), f.filter(r => r[5] === "#ff3b30").at(-1))));
  // What it works with is in its hand: the biscuit over the cup, each block on its way to the stack, the cup at its mouth.
  const near = (a, b, by) => Math.abs(a - b) <= by, tea = await player.film("octopus","tea"), hands = f => f.filter(r => r[5] === "#bf5440" && r[1] > 14);
  check("tea: the biscuit stays in the hand over the cup all along", tea.frames.every(f => {
    const biscuit = f.find(r => r[5] === "#d69e52"), cup = f.find(r => r[5] === "#faf5e6");
    return hands(f).some(h => overlap(h, biscuit)) && biscuit[1] >= cup[1] && biscuit[1] + biscuit[3] <= cup[1] + cup[3]; }));
  const tower = await player.film("octopus","tower"), stacked = f => f.filter(r => ["#ff3b30","#ff9500","#ffcc00","#34c759","#007aff","#af52de"].includes(r[5]));
  check("tower: a block comes from the hand, and none appears on the stack by itself", tower.frames.every((f, i) => {
    const now = stacked(f), before = i ? stacked(tower.frames[i - 1]) : [];
    return now.length === before.length || (now.length === before.length + 1 && hands(f).some(h => overlap(h, now.at(-1)))); }) && stacked(tower.frames.at(-1)).length === 6);
  const juggled = await player.film("octopus","juggling");
  check("juggling: each ball comes down into a hand", ["#ff3b30","#007aff","#34c759"].every(c => juggled.frames.slice(0, 90).some(f => {
    const ball = f.find(r => r[5] === c); return f.filter(r => r[5] === "#bf5440" && r[2] < 5).some(h => near(ball[2] + ball[4], h[2], 0.35) && h[1] < ball[1] + ball[3] && ball[1] < h[1] + h[3]); })));
  const faces = [];
  for (const mouth of ["smile","grin","open","o","frown","gasp"]) { const f = await player.film("octopus","idle",{mouth}); faces.push(...f.frames[20].filter(r => r[5] === "#1f1714").map(r => r[2] + r[4])); }
  check("the octopus's mouth stays on its body, clear of its legs", Math.max(...faces) <= 6.01, { lowest: Math.max(...faces) });
  // One round after another must not jerk: whole jumps, turns and swings in the length of a scene that goes round.
  for (const name of ["jumpRope","puddle","kite","dizzy"]) {
    const { frames } = await player.film("octopus", name), last = frames.at(-1), top = f => f.find(r => r[5] === "#f07d6b");
    const steps = frames.slice(1).map((f, i) => Math.hypot(top(f)[1] - top(frames[i])[1], top(f)[2] - top(frames[i])[2]));
    check(name + " joins its own start", Math.hypot(top(frames[0])[1] - top(last)[1], top(frames[0])[2] - top(last)[2]) <= Math.max(...steps) + 0.05);
  }
  const search = await player.film("octopus","searching");
  const lenses = search.frames.map(f => f.find(r => r[5] === "#9eccff"));
  check("searching: moving lens over the eye, handle in the hand throughout", new Set(lenses.map(r => r[1])).size > 1 &&
    search.frames.every((f,i) => overlap(lenses[i],["r",4.5,3,0,0]) && f.some(r => r[5] === "#bf5440" && r[1] < 1 && overlap(r,f.at(-1)))));
  for (const scene of ["idle","running","dancing"]) {
    const rain = scene === "idle" ? brolly : await player.film("octopus",scene,{},["umbrella"]);
    check("umbrella: protects the crown and stays in the hand while " + scene, rain.frames.every(f => {
      const [pole,handle] = f.filter(r => r[5] === "#332926");
      const top = f.find(r => r[5] === "#f07d6b");
      return top && handle && overlap(handle,tip(f)) && overlap(handle,pole) && f.some(r => r[5] === "#db4040" &&
        r[1] <= top[1] && r[1]+r[3] >= top[1]+top[3] && r[2]+r[4] < top[2] && overlap(pole,r));
    }));
  }
}
check("player: a thing worn can set the creature's controls (the umbrella's arm is up)", JSON.stringify(brolly.frames[0].filter(c => c[5] === "#bf5440")) !== JSON.stringify(plain.frames[0].filter(c => c[5] === "#bf5440")));
{ const santa = cover => `scene = { name: "santa", about: "x",${cover} seconds: 1, draw(t, k, d, creature) { creature({}); } }`;
  const own = await player.filmOf("octopus", santa(' covers: ["head"],'), { hat: 1 }, ["hat", "umbrella"]), brollyOnly = await player.filmOf("octopus", santa(""), { hat: 1 }, ["umbrella"]);
  const none = await player.filmOf("octopus", santa(""), { hat: 1 }, []), both = await player.filmOf("octopus", santa(""), { hat: 1 }, ["hat", "umbrella"]);
  const brollyBare = await player.filmOf("octopus", santa(""), {}, ["umbrella"]);
  check("player: a thing worn is left off a spot the scene uses itself (its own hat: never two), and still worn on the others; what sits over a hat sits lower without one",
    JSON.stringify(own.frames) === JSON.stringify(brollyOnly.frames) && JSON.stringify(brollyOnly.frames) === JSON.stringify(brollyBare.frames) && JSON.stringify(own.frames) !== JSON.stringify(none.frames) && both.frames[0].some(c => c[5] === "#3b73b8") && !own.frames[0].some(c => c[5] === "#3b73b8"));
  const snowman = await player.film("octopus", "snowman", { hat: 1 }, ["hat"]), bareSnowman = await player.film("octopus", "snowman", { hat: 1 }, []);
  const sitting = await player.film("octopus", "sitting", { hat: 1 }, ["hat"]), bareSitting = await player.film("octopus", "sitting", { hat: 1 }, []);
  check("player: the scenes that ship say what they use: the snowman's own cap keeps the hat off; sitting wears it",
    JSON.stringify(snowman.frames) === JSON.stringify(bareSnowman.frames) && JSON.stringify(sitting.frames) !== JSON.stringify(bareSitting.frames)); }
const face = await player.film("octopus", "idle", { eyes: "happy", mouth: "smile", sign: "heart" }, ["sign"]);
check("player: a reply's expression sets the eyes and mouth and shows its sign", JSON.stringify(face.frames[20].filter(c => c[5] === "#1f1714")) !== JSON.stringify(plain.frames[20].filter(c => c[5] === "#1f1714")) && face.frames[20].length > plain.frames[20].length);
check("player: a thing to wear that is no plain name is refused, and one it has no script for is left off", await fails(player.film("octopus", "idle", {}, ["../../config"])) && JSON.stringify((await player.film("octopus", "idle", {}, ["nothing"])).frames[0]) === JSON.stringify((await player.film("octopus", "idle")).frames[0]));
const hiding = await player.film("octopus", "hiding");
check("player: every frame says how much of the shadow shows, and it goes as the creature sinks", plain.frames.every(f => f[0][0] === "s" && f[0][1] === 1) && hiding.frames.at(-1)[0][1] === 0);
const flood = await bake({ character: octopus, scene: scene("for (let i = 0; i < 5000; i++) d.px(i % 10, 0, 1, 1, '#ffffff');") });
check("player: no frame holds more than the limit", flood.frames.every(f => f.length <= limits.perFrame + 1));
const odd = checkFilm({ fps: 15, seconds: 1, frames: Array.from({ length: 15 }, () => [["r", 0, 0, 1, 1, "#ffffff", 1], ["r", 0, 0, 1, 1, "red", 1], ["r", NaN, 0, 1, 1, "#ffffff", 1], ["r", 500, 0, 1, 1, "#ffffff", 1], ["r", 0, 0, -1, 1, "#ffffff", 1],
  ["x", 0, 0, 1, 1, "#ffffff", 1], "rm -rf", ["l", [[0, 0]], "#ffffff", 0.25], ["l", [[0, 0], [1, 1]], "#ffffff", 0.25], ["e", 1, 1, 2, 2, "#00ff00", 0.5]]) });
check("player: only well-formed drawing is kept", odd.frames.every(f => f.length === 3 && f[0][0] === "r" && f[1][0] === "l" && f[2][0] === "e"), { kept: odd.frames[0] });
check("player: a shadow out of range is dropped", checkFilm({ fps: 15, seconds: 1, frames: Array.from({ length: 15 }, () => [["s", 9], ["s", 0.5], ["r", 0, 0, 1, 1, "#ffffff", 1]]) }).frames[0].length === 2);
check("player: a film of the wrong length, or not a film, is refused", [{ fps: 15, seconds: 1, frames: [] }, { fps: 60, seconds: 1, frames: Array(60).fill([]) }, { fps: 15, seconds: 99, frames: [] }, null, "film"].every(f => { try { checkFilm(f); return false; } catch { return true; } }));
const capped = await bake({ character: octopus, scene: `scene = { seconds: 900, draw(t, k, d, creature) { creature({}); } };` });
check("player: a scene is at most twelve seconds", capped.seconds === limits.seconds && capped.frames.length === limits.seconds * limits.fps);

// Every character there is: a folder with its manifest; each has every scene the app calls by name, and draws them all.
{ const needed = required().map(r => r.name), poor = [];
  for (const c of player.characters()) for (const sc of player.scenes(c.id)) { const f = await player.film(c.id, sc, { dir: -1, hat: 1 }, ["hat"]).catch(e => ({ error: e.message })); if (f.error || !f.frames.every(fr => fr.length >= 2)) poor.push([c.id, sc, f.error ?? "frames"]); }
  check("characters: each that ships is a folder of its own with its manifest, has every scene the app needs, and draws them all",
    player.characters().length >= 2 && player.characters().every(c => !c.own && c.folder.endsWith(`/assistant/characters/${c.id}`) && needed.every(n => player.scenes(c.id).includes(n))) && !poor.length, { poor }); }
// The alpaca: every scene the app calls by name, in its own white body, mirrored when it trots left, with its own things to wear.
{ const has = player.scenes("alpaca"), poor = [], body = readFileSync(fileURLToPath(new URL("../../assistant/characters/alpaca/character.js", import.meta.url)), "utf8");
  for (const sc of has) { const f = await player.film("alpaca", sc, { dir: -1, hat: 1, sign: "heart" }, ["hat", "sunglasses", "umbrella", "sign"]).catch(e => ({ error: e.message })); if (f.error || !f.frames.every(fr => fr.length >= 2)) poor.push([sc, f.error ?? "frames"]); }
  const stand = await bake({ character: body, scene: scene("creature({ blink: false });") }), whites = f => f.filter(c => c[0] === "r" && c[5] === "#ffffff"), faceAt = f => f.find(c => c[0] === "r" && c[5] === "#d8b48c" && c[4] > 3)?.[1];
  const left = await player.film("alpaca", "running", { dir: -1 }), right = await player.film("alpaca", "running", { dir: 1 });
  const said = await player.describe("alpaca"), manual = await player.manual("alpaca");
  check("player: the alpaca has every required scene, each a film with its things on, in its own white fleece with a thin grey contour; it faces the way it trots",
    required().every(r => has.includes(r.name)) && !poor.length && manual.name === "Alpaca" && /neck/.test(manual.controls) && player.worn("alpaca").join() === "hat,sign,sunglasses,umbrella"
    && whites(stand.frames[0]).length >= 8 && stand.frames[0].filter(c => c[5] === "#b8b8b8").length >= 8 && faceAt(right.frames[0]) > 9 && faceAt(left.frames[0]) < 6
    && said.every(s => s.about && s.seconds >= 1), { poor });
  const still = await bake({ character: body, scene: `scene = { seconds: 12, draw(t, k, d, creature) { creature({ blink: false }); } };` }), part = keep => still.frames.map(f => JSON.stringify(f.filter(c => c[0] === "r" && keep(c))));
  const held = poses => Math.min(...poses.map((f, i) => { let n = 1; while (poses[i + n] === f) n++; return i > 0 && f !== poses[i - 1] && i + n < poses.length ? n : 99; }));
  const ears = part(c => c[2] < -5.8), tail = part(c => c[1] < 1.5 && c[2] < 4), all = [ears, tail].map(p => p.filter((f, i) => i > 0 && f !== p[i - 1]).length);
  const changes = all[0] + all[1], shortest = Math.min(held(ears), held(tail));
  const asleep = await player.film("alpaca", "sleeping"), turned = await player.film("alpaca", "dancing");
  check("player: standing still, its ears and tail move now and then by themselves, softly (no pose shorter than 0.2 s); some moods face left, and it dances turning round",
    all.every(n => n >= 2 && n <= 24) && shortest >= 3 && faceAt(asleep.frames[0]) < 6 && new Set(turned.frames.map(f => faceAt(f) < 6)).size === 2, { all, shortest });
  const face = given => bake({ character: body, scene: scene("creature({});"), given }).then(f => JSON.stringify(f.frames[5].filter(c => c[5] === "#1f1714")));
  const eyes = await Promise.all(["happy", "wide", "sad", "wink", "cross", "dizzy"].map(e => face({ eyes: e, mouth: "grin" })));
  check("player: the alpaca takes the app's words for its eyes and mouth, and one it doesn't know is its resting look",
    new Set(eyes).size === 6 && await face({ eyes: "nonsense", mouth: "nothing" }) === await face({}) && await face({ mouth: "grin" }) !== await face({})); }
// Making a character: the drawing table, the list of what a character must have, and putting one in place.
{ const needed = required(), has = player.scenes("octopus");
  check("required: every scene a character must have is one the octopus has", needed.length >= 20 && ["nodding", "head-shake"].every(n => needed.some(r => r.name === n)) && needed.every(r => has.includes(r.name) && r.about.length > 10), { missing: needed.filter(r => !has.includes(r.name)).map(r => r.name) });
  const snake = fileURLToPath(new URL("../../assistant/scripts/examples/snake", import.meta.url)), work = mkdtempSync(join(tmpdir(), "ca-sketch-")), into = join(work, "installed");
  const part = await inspect(snake, { pictures: join(work, "look") });
  check("sketch: a character with a body of its own is drawn, with a picture of each scene", part.name === "Sprig" && part.scenes.length === 3 && !Object.keys(part.failed).length && existsSync(join(work, "look", "standing.png")) && existsSync(join(work, "look", "tea.png")), part.failed);
  check("sketch: it is not a whole character until it has every required scene", part.ok === false && part.missing.includes("idle") && part.missing.length === needed.length && /whole character|character.json/.test(await fails(install(snake, { into }))));
  const reader = join(work,"reader");
  mkdirSync(join(reader,"scenes"),{recursive:true});
  writeFileSync(join(reader,"character.js"),octopus);
  const read = player.script("octopus","reading");
  async function readCheck(source) {
    writeFileSync(join(reader,"scenes","reading.js"),source);
    return (await inspect(reader,{only:["reading"]})).failed["scenes/reading.js"];
  }
  check("creator accepts a reader facing us that reads from its own left to right", !await readCheck(read));
  check("creator identifies a reversed sweep independently of page direction",
    /faces us, so each line/.test(await readCheck(read.replace("[scan,", "[-scan,"))));
  check("creator identifies a reversed page independently of gaze",
    /faces us, so the page/.test(await readCheck(read.replace("span = -3.8", "span = 3.8"))));
  const lap = player.script("octopus","book").replace("phase > 0 && phase < 1", "false");
  check("creator judges eyes that watch a book with no turning page", !await readCheck(lap) && /faces us, so each line/.test(await readCheck(lap.replace("13 - 10 * line", "3 + 10 * line"))));
  const beside = player.script("alpaca","reading");
  writeFileSync(join(reader,"character.js"),readFileSync(fileURLToPath(new URL("../../assistant/characters/alpaca/character.js", import.meta.url)), "utf8"));
  check("creator judges a reader beside an open book as we would read it",
    !await readCheck(beside) && !await readCheck(beside.replace(/14\.6|14\.9|17\.7|17\.6/g, x => String(+x - 4))) &&
    /reads beside us, so each line/.test(await readCheck(beside.replace("[scan,", "[0.9 - scan,"))) &&
    /reads beside us, so the page/.test(await readCheck(beside.replace("span = 2.6", "span = -2.6"))));
  const oneEye = `character = {name:"Solo", controls:"one eye ".repeat(12), draw(d,t,c) {
    d.px(7 + (c.look?.[0] ?? 0), 2, 1, 1, "#222222"); return {};
  } };`;
  writeFileSync(join(reader,"character.js"),oneEye);
  const note = `scene = {about:"Reading a note",seconds:3,loop:true,draw(t,k,d,creature) {
    const x = Math.floor(t*6)%4; creature({look:[0.4-x/4,0]});
  }};`;
  check("creator checks a single square eye and accepts a note without a page turn",
    !await readCheck(note) && /faces us, so each line/.test(await readCheck(note.replace("0.4-x/4","x/4-0.4"))) &&
    !await readCheck(note.replace("0.4-x/4","x/4")));
  const whole = join(work, "whole"); cpSync(snake, whole, { recursive: true });
  writeFileSync(join(whole, "character.json"), JSON.stringify({ format: 1, id: "sprig" }));
  const calm = `scene = { name: "x", about: "stands", when: "any", seconds: 2, loop: true, draw(t, k, d, creature) { creature({ rear: d.step(t, 2) % 2 ? 0.2 : 0 }); } };`;
  for (const r of needed) writeFileSync(join(whole, "scenes", `${r.name}.js`), calm);
  mkdirSync(join(whole, "worn")); writeFileSync(join(whole, "worn", "hat.js"), `worn = { name: "hat", about: "a cap", draw(d, t, points) { d.px(points.top.x - 2, points.top.y - 1, 4, 1, "#3366cc"); } };`);
  writeFileSync(join(whole, "scenes", "broken.js"), `scene = { seconds: 2, draw() { nothing.here(); } };`);
  const bad = await inspect(whole);
  check("sketch: a scene that fails is named with the reason", bad.ok === false && /failed/.test(bad.failed["scenes/broken.js"] ?? ""), bad.failed);
  check("motion is mandatory even when both files exist", /direction/.test(bad.failed["scenes/running.js"]) &&
    /penTip/.test(bad.failed["scenes/penning.js"]));
  const runFile = join(whole,"scenes","running.js"), penFile = join(whole,"scenes","penning.js");
  const runScene = `scene = {about:"travels",seconds:2,draw(t,k,d,creature,given){creature({slither:1, look:[given.dir,0],lean:given.dir*0.5})}};`;
  const penScene = `scene = {about:"writes",seconds:2,penTip:[16,4],draw(t,k,d,creature){
    creature({}); d.px(15.75,3.75,0.5,0.5,"#111111");
  }};`;
  writeFileSync(runFile,runScene);writeFileSync(penFile,penScene);
  writeFileSync(penFile, penScene.replace('");', '"); d.px(15,3,2,2,"#eecc88");'));
  const covered = await inspect(whole,{only:["penning"]});
  check("a declared nib hidden behind a layer cannot make contact", /penTip/.test(covered.failed["scenes/penning.js"]));
  writeFileSync(penFile,penScene);
  const body = join(whole, "character.js"), originalBody = readFileSync(body,"utf8");
  writeFileSync(body,originalBody.replaceAll("c.travelStep","undefined"));
  const frozen = await inspect(whole,{only:["penning"]});
  check("a direction change alone is not a drawing gait", /travelStep/.test(frozen.failed["scenes/penning.js"]));
  writeFileSync(body,originalBody.replace("const look = c.look", "const look = [0,0]"));
  const blind = await inspect(whole,{only:["penning"]});
  check("a moving body must also look both ways", /c.look/.test(blind.failed["scenes/penning.js"]));
  writeFileSync(body, originalBody + "\n{const draw=character.draw;character.draw=function(d,t,c,...rest){return draw.call(this,d,t,{...c,eyes:'open',mouth:'none'},...rest)}}");
  const flat = await inspect(whole,{only:["standing"]});
  check("creator rejects a character whose animated face ignores every expression", /expression probes/.test(flat.failed["character.js"]));
  writeFileSync(body,originalBody);
  const item = join(whole,"worn","hat.js"), hat = readFileSync(item,"utf8");
  writeFileSync(item, hat + "\n{const draw=worn.draw;worn.draw=(d,t,p,c,g)=>{if(g.dir===-1)throw Error('lost grip');return draw(d,t,p,c,g)}}");
  const slipped = await inspect(whole,{only:["running"]});
  check("a wearable that breaks only moving left is reported by the creator", Boolean(slipped.failed["worn/hat.js"]));
  writeFileSync(item,hat);
  writeFileSync(join(whole, "scenes", "broken.js"), calm);
  const noOcc = await inspect(whole);
  writeFileSync(join(whole, "scenes", "broken.js"), calm.replace('about: "stands", ', 'occasions: "a test", '));
  const noAbout = await inspect(whole);
  check("sketch: a scene of its own needs what it shows and the moments it suits; the app's moods need no occasions",
    /occasions/.test(noOcc.failed["scenes/broken.js"] ?? "") && /about/.test(noAbout.failed["scenes/broken.js"] ?? "") && Object.keys(noOcc.failed).length === 1 && Object.keys(noAbout.failed).length === 1, { noOcc: noOcc.failed, noAbout: noAbout.failed });
  writeFileSync(join(whole, "scenes", "broken.js"), calm.replace('when: "any"', 'occasions: "a test", when: "any"'));
  const as = id => writeFileSync(join(whole, "character.json"), JSON.stringify({ format: 1, id }));
  as("octopus"); const shippedId = await fails(install(whole, { into })); as("../x"); const oddId = await fails(install(whole, { into })); as("sprig");
  symlinkSync(join(whole, "character.js"), join(whole, "scenes", "linked.js")); const linked = await fails(install(whole, { into })); rmSync(join(whole, "scenes", "linked.js"));
  check("sketch: a character that ships can't be replaced, an id must be plain, and a link inside is refused", /already a character/.test(shippedId) && /character.json/.test(oddId) && /not a plain file/.test(linked), { shippedId, oddId, linked });
  writeFileSync(join(whole, "character.md"), "---\nname: Sprig\n---\n\nYou are {name}, a shy snake.\n");
  const batch = await review(whole);
  check("one review produces checks, contact sheets and desktop-size playback",
    existsSync(join(whole, "look", "idle.png")) && existsSync(batch.page) &&
    readFileSync(join(whole, "look", "idle.gif")).readUInt16LE(6) === 252 && batch.ok === true);
  const shown = batch, html = readFileSync(join(whole, "look", "scenes.html"), "utf8"), idle = readFileSync(join(whole, "look", "idle.gif"));
  check("sketch: page writes every scene as a looping GIF and one page showing them all, the ones the app needs first, with each thing to wear",
    !Object.keys(shown.failed).length && shown.films.includes("drawing-steps") && shown.films.length === needed.length + 4 + 1 + 1 + 1 && idle.subarray(0, 6).toString() === "GIF89a" && idle.includes(Buffer.from("NETSCAPE2.0")) && idle.at(-1) === 0x3b
    && html.indexOf(`src="${needed[0].name}.gif"`) < html.indexOf('src="tea.gif"') && html.includes('src="worn-hat.gif"') && html.includes("Things it wears"), shown);
  writeFileSync(join(whole, "notes.txt"), "the maker's own notes");
  writeFileSync(runFile,calm);
  const blocked = await fails(install(whole, {into}));
  check("install rejects an otherwise complete character that glides", /running.js/.test(blocked) && !existsSync(join(into,"sprig")));
  writeFileSync(runFile,runScene);
  const done = await install(whole, { into }).catch(e => ({ error: e.message }));
  check("sketch: it is copied whole, as a folder, with who it is in words; the pictures and other files stay behind", readFileSync(join(into, "sprig", "character.md"), "utf8").includes("a shy snake")
    && existsSync(join(into, "sprig", "character.json")) && !existsSync(join(into, "sprig", "look")) && !existsSync(join(into, "sprig", "notes.txt")), done);
  const made = join(work, "made-worn"), both = createPlayer({ own: into, made }), film = await both.film("sprig", "idle", {}, ["hat", "umbrella"]).catch(e => ({ error: e.message }));
  check("sketch: a whole character is put in place, and the player shows it beside the shipped ones", done.id === "sprig" && done.scenes === needed.length + 4 && both.characters().at(-1).id === "sprig" && both.characters().at(-1).own === true && both.characters().filter(c => c.own).length === 1
    && film.frames?.length === 30 && both.scenes("sprig").includes("tea") && both.worn("sprig").join() === "hat" && (await both.manual("sprig")).name === "Sprig" && (await both.film("octopus", "idle")).frames.length > 0, { done, error: film.error });
  const sourcePath = join(into,"sprig","character.js"), original = readFileSync(sourcePath,"utf8");
  const beforeEdit = await both.manual("sprig");
  const missing = join(into,".missing");
  let failedSwap = false;
  try { publishCharacter(missing, join(into,"sprig")); } catch { failedSwap = true; }
  check("a failed replacement restores the installed character for the running player",
    failedSwap && !existsSync(missing+".previous") && original === readFileSync(sourcePath,"utf8") &&
    (await both.manual("sprig")).name === "Sprig" && (await both.film("sprig","running",{dir:-1})).frames.length > 0);
  check("manual: exact source reuses immutable controls", Object.isFrozen(beforeEdit) && beforeEdit === await both.manual("sprig"));
  try {
    writeFileSync(sourcePath, original.replaceAll("Sprig","Spike"));
    const afterEdit = await both.manual("sprig");
    check("manual: same size edit refreshes controls", afterEdit.name === "Spike" && afterEdit !== beforeEdit);
    writeFileSync(sourcePath, "invalid script!");
    check("manual: a failed update never returns the previous controls", !!await fails(both.manual("sprig")));
  } finally { writeFileSync(sourcePath, original); }
  check("manual: repaired character can be read", (await both.manual("sprig")).name === "Sprig");
  cpSync(join(into, "sprig"), join(into, "octopus"), { recursive: true }); writeFileSync(join(into, "octopus", "character.json"), JSON.stringify({ format: 1, id: "octopus" }));
  writeFileSync(join(into, "octopus", "character.js"), "character = null;");
  const counted = both.characters().length;
  check("player: nothing in the user's folder replaces what ships", (await both.film("octopus", "idle")).frames[0].length > 5 && both.characters().filter(c => c.id === "octopus").length === 1 && !both.characters().find(c => c.id === "octopus").own);
  // The user's own folders (charactersPath) come after those that ship and before the data folder's; a folder whose
  // manifest names another id, or that is a link, is no character.
  const mine = join(work, "mine"); cpSync(join(into, "sprig"), join(mine, "kit"), { recursive: true }); writeFileSync(join(mine, "kit", "character.json"), JSON.stringify({ format: 1, id: "kit" }));
  cpSync(join(into, "sprig"), join(mine, "sprig"), { recursive: true }); cpSync(join(into, "sprig"), join(mine, "liar"), { recursive: true }); symlinkSync(join(into, "sprig"), join(mine, "linked"));
  const three = createPlayer({ extra: [mine], own: into });
  check("player: the user's own folders come between what ships and the data folder, first place wins; a manifest naming another id, or a link, is no character",
    three.characters().find(c => c.id === "kit")?.own === false && three.folder("sprig") === join(mine, "sprig") && !three.characters().some(c => c.id === "liar" || c.id === "linked")
    && three.characters().length === counted + 1, three.characters().map(c => c.id));
  // A script is read only as a plain file: a link in a folder that isn't installed (charactersPath) gives no film.
  const peek = join(work, "peek"); cpSync(join(into, "sprig"), join(peek, "peek"), { recursive: true }); writeFileSync(join(peek, "peek", "character.json"), JSON.stringify({ format: 1, id: "peek" }));
  rmSync(join(peek, "peek", "scenes", "idle.js")); symlinkSync(join(into, "sprig", "scenes", "idle.js"), join(peek, "peek", "scenes", "idle.js"));
  const peeking = createPlayer({ extra: [peek] }), linkedFilm = await peeking.film("peek", "idle").then(() => "", e => e.message);
  check("player: a script that is a link is never read; one that ships says so, one of the user's folders doesn't",
    /plain file/.test(linkedFilm) && peeking.characters().find(c => c.id === "peek")?.shipped === false && peeking.characters().find(c => c.id === "octopus")?.shipped === true, { linkedFilm });
  const shared = join(work, "shared"), out = exportCharacter("sprig", shared, { player: both });
  check("sketch: export copies a character's folder as <id>.buddy, without anything else", out.to === join(shared, "sprig.buddy") && existsSync(join(shared, "sprig.buddy", "character.json"))
    && readdirSync(join(shared, "sprig.buddy")).sort().join() === readdirSync(join(into, "sprig")).sort().join() && /there already/.test((() => { try { exportCharacter("sprig", shared, { player: both }); return ""; } catch (e) { return e.message; } })()));
  // Costumes: a made thing to wear is kept in the user's folder beside what ships, under a name of
  // its own; its coat colours the body; one thing a spot, the last named.
  const costume = `worn = { name: "santa hat", about: "a red hat", on: "head", controls: { coat: "#c8312b" }, draw(d, t, points) { d.px(points.top.x - 2, points.top.y - 2, 4, 1.5, "#ee1111"); } };`;
  const keptAs = both.keepWorn("octopus", "Santa Hat!", costume), again = both.keepWorn("octopus", "hat", costume);
  const dressed = await both.film("octopus", "idle", {}, ["hat", keptAs]), bare = await both.film("octopus", "idle");
  const colours = f => new Set(f.frames[0].map(c => c[5]));
  check("costume: kept beside what ships under its own name, never one it has; worn by name; its coat colours the body and limbs; it replaces the hat on its spot",
    keptAs === "santa-hat" && again === "hat-2" && both.worn("octopus").includes("santa-hat") && both.worn("octopus").includes("hat") && !player.worn("octopus").includes("santa-hat")
    && colours(dressed).has("#c8312b") && colours(dressed).has("#ee1111") && !colours(dressed).has("#f07d6b") && !colours(dressed).has("#3b73b8") && colours(bare).has("#f07d6b"), [...colours(dressed)]);
  const tried = await both.tryWorn("alpaca", costume), alpacaBare = await both.film("alpaca", "idle");
  check("costume: tried on a character at rest; the alpaca takes a coat too", colours(tried).has("#c8312b") && !colours(tried).has("#ffffff") && colours(alpacaBare).has("#ffffff"));
  const odd = await both.tryWorn("octopus", costume.replace("#c8312b", "red; x"));
  check("costume: a coat that isn't a plain colour leaves its own", colours(odd).has("#f07d6b"));
  // A kept one can't break its films: it can't replace the creature, and a drawing that fails is left off that frame.
  // Tried when new, it fails instead, in a moving scene too, so the writer hears why.
  const hostile = `character = null; worn = { name: "bad", about: "x", on: "head", draw(d, t, points) { if (t > 0.5) throw new Error("boom"); d.px(points.top.x, points.top.y - 2, 1, 1, "#00ff00"); } };`;
  const badName = both.keepWorn("octopus", "../../evil", hostile), survived = await both.film("octopus", "idle", {}, [badName]).catch(e => ({ error: e.message }));
  const tryBad = await both.tryWorn("octopus", hostile).then(() => "ran", e => e.message), movingOnly = `worn = { name: "m", about: "x", on: "head", draw(d, t, points, c) { if (c.legs === "walk" || c.legs === "run") throw new Error("only when it runs"); } };`;
  const tryMoving = await both.tryWorn("octopus", movingOnly).then(() => "ran", e => e.message);
  check("costume: a kept one can't replace the creature or break a film; one tried strictly fails, also when only a moving scene breaks it; its name stays in its folder",
    badName === "evil" && survived.frames?.length > 0 && colours(survived).has("#f07d6b") && /boom|null/.test(tryBad) && /only when it runs/.test(tryMoving)
    && existsSync(join(made, "octopus", "evil.js")) && (() => { try { both.keepWorn("../x", "y", costume); return false; } catch { return true; } })(), { survived: survived.error, tryBad, tryMoving });
  // One made for a character of the user's own is kept apart from the things drawn with it, which stay as they were.
  const sprigMade = both.keepWorn("sprig", "hat", costume);
  check("costume: one made for the user's own character is kept apart from its own things and worn by name",
    sprigMade === "hat-2" && both.worn("sprig").join() === "hat,hat-2" && existsSync(join(made, "sprig", "hat-2.js")) && readdirSync(join(into, "sprig", "worn")).join() === "hat.js"
    && colours(await both.film("sprig", "idle", {}, ["hat-2"])).has("#ee1111"), both.worn("sprig")); }
// A hat reports its own top, so what goes over the head (thinking dots, a sign, an umbrella)
// sits over the hat; and a sign takes the thinking dots' place.
{ const highest = (film, colour) => Math.min(...film.frames.flat().filter(c => c[0] === "r" && c[5] === colour).map(c => c[2]));
  const has = (film, colour) => film.frames.flat().some(c => c[0] === "r" && c[5] === colour);
  const dots = "#a8473a", bare = await player.film("octopus", "thinking", {}, []), hatted = await player.film("octopus", "thinking", {}, ["hat"]);
  const signed = await player.film("octopus", "thinking", { sign: "exclaim" }, ["hat", "sign"]);
  const red = "#db4040", rain = await player.film("octopus", "talking", {}, ["umbrella"]), rainHat = await player.film("octopus", "talking", {}, ["umbrella", "hat"]);
  const heart = "#e64059", love = await player.film("octopus", "talking", { sign: "heart" }, ["sign"]), loveHat = await player.film("octopus", "talking", { sign: "heart" }, ["sign", "hat"]);
  // What goes by the head itself doesn't move with a hat: glasses, the umbrella's pole in the hand, a sign beside the head.
  const lowest = (film, colour) => Math.max(...film.frames.flat().filter(c => c[0] === "r" && c[5] === colour).map(c => c[2] + c[4]));
  const glasses = await player.film("octopus", "idle", {}, ["sunglasses"]), glassesHat = await player.film("octopus", "idle", {}, ["hat", "sunglasses"]);
  const alpacaLove = await player.film("alpaca", "talking", { sign: "heart" }, ["sign"]), alpacaHat = await player.film("alpaca", "talking", { sign: "heart" }, ["sign", "hat"]);
  // A thing worn that returns nonsense, or a point the creature hasn't, changes nothing.
  const junk = `worn = { name: "junk", about: "x", on: "eyes", draw(d, t, p) { return { over: { x: "a", y: NaN }, nowhere: { x: 1, y: 1 } }; } };`;
  const plain = await bake({ character: octopus, scene: scene("const p = creature({}); d.px(p.over.x, p.over.y, 1, 1, '#123456'); if (p.nowhere) d.px(0, 0, 1, 1, '#654321');"), worn: [junk] });
  check("a hat reports its top: thinking dots, a sign and an umbrella's canopy go over it, while glasses, the pole in the hand and a sign beside the head stay; a sign takes the dots' place; a worn thing's nonsense is ignored",
    highest(hatted, dots) < highest(bare, dots) - 2 && has(bare, dots) && !has(signed, dots) && has(signed, "#ff9500")
    && highest(rainHat, red) < highest(rain, red) - 1 && highest(loveHat, heart) < highest(love, heart) - 1
    && Math.abs(lowest(rainHat, "#332926") - lowest(rain, "#332926")) < 0.01
    && highest(glassesHat, "#171721") === highest(glasses, "#171721")
    && highest(alpacaHat, heart) === highest(alpacaLove, heart)
    && has(plain, "#123456") && !has(plain, "#654321") && highest(plain, "#123456") === highest(await bake({ character: octopus, scene: scene("const p = creature({}); d.px(p.top.x, p.top.y, 1, 1, '#123456');") }), "#123456"),
    { bare: highest(bare, dots), hatted: highest(hatted, dots), rain: [highest(rain, red), highest(rainHat, red)], love: [highest(love, heart), highest(loveHat, heart)], pole: [lowest(rain, "#332926"), lowest(rainHat, "#332926")], glasses: [highest(glasses, "#171721"), highest(glassesHat, "#171721")], beside: [highest(alpacaLove, heart), highest(alpacaHat, heart)] }); }
console.log(JSON.stringify({ failures }));
process.exit(failures ? 1 : 0);
