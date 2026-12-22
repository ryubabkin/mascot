// Two weeks of Buddy's days, simulated minute by minute in about a second: what its body passes the time with, as
// now (fitted to the real looks) and with the boredom design. The model's choice is stood in for by a chooser built
// from what the real looks did (usage log, 11–16 Dec 2026: the set playing is kept at about 90% of looks, and the
// best fit wins most of the rest, with a taste of its own). How well each scene fits a moment is judged here by hand,
// once, from its suits line. A simulated user with tastes the assistant doesn't know strokes and shakes it.
// Run: node tools/boredom-sim.mjs [--seeds 5] [--days 14] [--grow 1.5] [--json]
//
// The design (vault: "Why it knits, and boredom"):
// - boredom per scene, 0..1: +grow a minute while it plays; once it stops, B(t) = B0 · (1 − (t/recover)²), 0 after recover;
// - a look picks a set of scenes (three here, up to eight in the app); a scene at 100% hands over to the next fresh one of its set, and only a
//   set used up brings a look;
// - while=: a scene the look ties to a sensed fact (sound playing, the user away) tires 4 times slower while it holds;
// - the user's strokes and shakes: per scene, a learned liking the looks see (fades 5% a day); once a day the growth
//   and recovery are tuned from what the shakes came after, within borders (0.5–3 %/min, 2–12 h, ±15% a day);
// - all the scenes that fit the moment bored: it draws a new one (at most one a week, 10 in all).

const arg = (k, d) => { const i = process.argv.indexOf(`--${k}`); return i > 0 ? Number(process.argv[i + 1]) : d; };
const SEEDS = arg("seeds", 5), DAYS = arg("days", 14), START_GROW = arg("grow", 1.5) / 100, JSON_OUT = process.argv.includes("--json");
const LOOK_EVERY = 45, STAY = 0.9, TEMP = 0.1, START_RECOVER = arg("recover", 360), TIED_SLOWER = 4;
const EXP = (process.env.EXP ?? "").split(",").filter(Boolean);      // what-if changes to the environment, after the fit

function rng(seed) { let s = seed >>> 0; return () => { s = (s + 0x6D2B79F5) >>> 0; let t = s; t = Math.imul(t ^ (t >>> 15), t | 1); t ^= t + Math.imul(t ^ (t >>> 7), t | 61); return ((t ^ (t >>> 14)) >>> 0) / 4294967296; }; }

// How well each scene fits a moment (0..1), from its suits line. Gestures (talking, nodding...) are not pastimes.
const baseFits = {
  idle: w => 0.5, sitting: w => 0.5,
  knitting: w => w.music ? 0.2 : w.part === "evening" || w.part === "late" ? 0.8 : 0.6,
  reading: w => w.music ? 0.2 : 0.7, book: w => w.music ? 0.2 : 0.6,
  "rubiks-cube": w => w.music ? 0.2 : w.coding ? 0.7 : 0.6,
  coffee: w => w.part === "morning" ? 0.9 : 0.3, tea: w => w.part === "evening" ? 0.5 : 0.4,
  stargazing: w => w.part === "late" ? 0.9 : w.part === "evening" ? 0.5 : 0.05,
  yawning: w => w.part === "late" ? 0.6 : w.part === "morning" ? 0.5 : 0.1, tired: w => w.part === "late" ? 0.4 : 0.05,
  sleeping: w => w.quiet ? 1 : w.away ? 0.8 : w.part === "late" ? 0.4 : 0.05,
  snowman: w => w.weather === "snow" ? 1 : w.weather === "cold" ? 0.6 : 0.2, puddle: w => w.weather === "rain" ? 1 : 0.02,
  kite: w => w.weather === "wind" ? 0.9 : w.weekend ? 0.4 : 0.1, butterfly: w => w.weather === "sunny" ? 0.4 : 0.05,
  glasses: w => w.weather === "sunny" ? 0.5 : 0.2, gardening: w => 0.1, sandcastle: w => 0.02,
  dancing: w => w.music ? 1 : 0.05,
  jumpRope: w => w.part === "day" || w.part === "morning" ? 0.4 : 0.15, exercising: w => w.coding ? 0.45 : w.part === "day" ? 0.4 : 0.15,
  juggling: w => w.coding && !w.weekend ? 0.5 : 0.3, yoyo: w => 0.45, bubbles: w => 0.45, fishing: w => 0.4, drawing: w => 0.4,
  paperPlane: w => 0.3, penning: w => 0.3,
  coding: w => w.coding ? 0.9 : 0.05, working: w => w.coding ? 0.8 : 0.05, writing: w => w.coding ? 0.5 : 0.1, browsing: w => w.part === "day" ? 0.4 : 0.2,
};
const BASE = Object.keys(baseFits);
// What the real looks did, as time in each scene; the chooser's taste is fitted so the run as now matches it.
const REAL = { knitting: 32.9, idle: 28, reading: 12.8, sleeping: 12.1, stargazing: 6.7, coffee: 2, dancing: 1.4, coding: 1.3, snowman: 1.1, sitting: 1 };
const taste = Object.fromEntries(BASE.map(s => [s, 0]));
// The simulated user's own tastes, unknown to the assistant: -1 (dislikes) .. 1 (likes); the rest a little either way.
const HIDDEN = { dancing: 0.8, stargazing: 0.5, coffee: 0.5, snowman: 0.4, coding: 0.3, juggling: 0.3, knitting: -0.6, idle: -0.2, sleeping: -0.3 };
const IDEAL_RUN = 30;      // minutes the simulated user likes one scene to go on, about

function makeDay(r, dayIndex) {
  const weekend = dayIndex % 7 >= 5;
  const wake = 7 * 60 + 30 + Math.floor(r() * (weekend ? 150 : 90)), sleep = 23 * 60 + Math.floor(r() * 90);
  const weathers = ["snow", "cold", "rain", "cloudy", "wind", "sunny"], wW = [0.25, 0.25, 0.15, 0.2, 0.1, 0.05];
  const pick = () => { let x = r(), i = 0; while (x > wW[i]) { x -= wW[i]; i++; } return weathers[i]; };
  const weather = [pick()], change = 10 * 60 + Math.floor(r() * 8 * 60); if (r() < 0.5) weather.push(pick());
  const busy = (from, to) => { const a = from + Math.floor(r() * (to - from)); return [a, a + 20 + Math.floor(r() * 70)]; };
  const music = Array.from({ length: Math.floor(r() * (weekend ? 4 : 3) * (EXP.includes("music") ? 2 : 1)) }, () => busy(Math.max(wake, 17 * 60) - (r() < 0.4 ? 8 * 60 : 0), sleep - 30));
  const away = Array.from({ length: 1 + Math.floor(r() * 2) }, () => busy(wake + 60, sleep - 60));
  const coding = weekend ? (r() < 0.3 ? [busy(11 * 60, 17 * 60)] : []) : [[9 * 60 + Math.floor(r() * 60), 13 * 60], [14 * 60, 18 * 60 + Math.floor(r() * 90)]];
  const questions = Array.from({ length: 4 + Math.floor(r() * 7) }, () => wake + 15 + Math.floor(r() * (sleep - wake - 30))).sort((a, b) => a - b);
  const macOff = sleep + 30 + Math.floor(r() * 150);      // the Mac stays on a while after the user goes to bed (quiet hours)
  return { weekend, wake, sleep, macOff, weather, change, music, away, coding, questions };
}
const inAny = (spans, m) => spans.some(([a, b]) => m >= a && m < b);
const partOf = m => m < 6 * 60 ? "night" : m < 10 * 60 ? "morning" : m < 17 * 60 ? "day" : m < 22 * 60 ? "evening" : "late";
const PARTS = ["morning", "day", "evening", "late", "night"];
let prevOff = 0;

function simulate(seed, design) {
  const r = rng(seed), fits = { ...baseFits }, hidden = {}, stats = {}, perPart = {}, runs = [], daily = [], growLog = [], shakesByDay = [];
  for (const s of BASE) hidden[s] = HIDDEN[s] ?? (r() - 0.5) * 0.4;
  let lastDrawn = -1e9;
  let grow = START_GROW, recover = START_RECOVER, drawn = 0, looks = 0, handovers = 0;
  const B = {}, liked = {};
  const bs = s => (B[s] ??= { b: 0, stoppedAt: null, b0: 0 });
  const level = (s, t) => { const x = bs(s); if (x.stoppedAt === null) return x.b; return x.b0 * Math.max(0, 1 - ((t - x.stoppedAt) / recover) ** 2); };
  let set = [], idx = 0, scene = null, runStart = 0, sceneEnds = 0, nextLook = 0, prevWorld = "", tied = {}, lastChange = -999;
  const day = { long: 0, short: 0, afterRound: 0, shakes: 0, strokes: 0 }; const minutesLog = [];
  const stop = t => { if (!scene) return; const x = bs(scene); x.b0 = x.b; x.stoppedAt = t; runs.push(t - runStart); scene = null; };
  let minutes = 20, cause = "look";      // minutes: how long the looks give each scene of a set (their choice, told the user's shakes)
  const start = (s, t, why = "look") => { const x = bs(s); x.b = level(s, t); x.stoppedAt = null; scene = s; runStart = t; lastChange = t; cause = why; sceneEnds = t + Math.round(minutes * (0.75 + r() * 0.5)); };
  const names = () => Object.keys(fits);
  // A condition a scene can be tied to (while=): one the app senses. The stand-in model ties a scene to one when the
  // scene fits far better with it than without it, as the model would say "dancing while the music plays".
  const conditionOf = (s, w) => { for (const c of ["music", "away", "quiet"]) if (w[c] && fits[s](w) - fits[s]({ ...w, [c]: false }) >= 0.5) return c; return null; };
  function weightOf(s, w, t) {
    let x = Math.exp(fits[s](w) / TEMP + (taste[s] ?? 0) + (design ? (liked[s] ?? 0) : 0));
    if (design) x *= (1 - level(s, t)) ** 2;
    return x;
  }
  function pickFrom(pool, w, t) {
    const ws = pool.map(s => weightOf(s, w, t)), sum = ws.reduce((a, b) => a + b, 0); if (sum <= 0) return null;
    let x = r() * sum; for (let i = 0; i < pool.length; i++) { x -= ws[i]; if (x <= 0) return pool[i]; } return pool.at(-1);
  }
  function look(w, t) {
    looks++;
    // All that fits bored: draw something new for moments like this (the stand-in for scene="new").
    if (design && t - lastDrawn >= 7 * 1440 && drawn < 10) {      // at most one a week
      const best = names().sort((a, b) => fits[b](w) + (taste[b] ?? 0) / 10 - fits[a](w) - (taste[a] ?? 0) / 10).slice(0, 5);
      if (best.every(s => level(s, t) >= 0.8)) {
        const name = `new-${++drawn}`, part = w.part, weather = w.weather; lastDrawn = t;
        fits[name] = v => v.part === part && v.weather === weather ? 0.85 : 0.2; taste[name] = 0;      // drawn for moments like this one
      }
    }
    const meanBored = set.length ? set.reduce((a, s) => a + level(s, t), 0) / set.length : 1;
    const fitNow = set.length ? Math.max(...set.map(s => fits[s](w))) : 0;
    const stay = (design ? STAY * (1 - meanBored) : STAY) * (fitNow >= 0.3 ? 1 : 0.2);
    if (set.length && r() < stay) return;
    const pool = names(), chosen = [];
    const k = 1 + (r() < 0.6 ? 1 : 0) + (r() < 0.3 ? 1 : 0);
    while (chosen.length < k) {
      const s = pickFrom(pool.filter(p => !chosen.includes(p) && (chosen.length === 0 || fits[p](w) >= 0.3)), w, t);
      if (!s) break; chosen.push(s);
    }
    set = chosen; idx = 0; tied = Object.fromEntries(set.map(s => [s, design ? conditionOf(s, w) : null]));
    if (set[0] !== scene) { stop(t); start(set[0], t); }
  }
  for (let d = 0; d < DAYS; d++) {
    const dd = makeDay(r, d), today = {}; Object.assign(day, { long: 0, short: 0, afterRound: 0, shakes: 0, strokes: 0 });
    for (let m = 0; m < 1440; m++) {
      const t = d * 1440 + m;
      if (m < dd.wake || m >= Math.min(1440, dd.macOff)) { stop(t); set = []; continue; }      // the Mac asleep
      const quiet = m >= dd.sleep || m < dd.wake;
      const talking = !quiet && dd.questions.some(q => m >= q && m < q + 2) || (m >= dd.wake && m < dd.wake + 3);
      const w = { part: partOf(m), weekend: dd.weekend, weather: m < dd.change ? dd.weather[0] : dd.weather.at(-1),
        music: !quiet && inAny(dd.music, m), away: !quiet && inAny(dd.away, m), coding: !quiet && inAny(dd.coding, m), quiet };
      const key = `${w.weather}|${w.music}|${w.away}|${w.coding}|${quiet}`;
      if (talking) { stop(t); set = []; nextLook = t + 2; continue; }
      if (key !== prevWorld) { prevWorld = key; nextLook = t; }
      if (t >= nextLook) { look(w, t); nextLook = t + LOOK_EVERY; }
      // Its set goes round: a scene's minutes over, or bored out, it hands over to the next fresh one; a set used up
      // brings a look.
      if (scene && (t >= sceneEnds || (design && level(scene, t) >= 1))) {
        const bored = design && level(scene, t) >= 1;
        const fresh = set.filter(s => s !== scene && (!design || level(s, t) < 0.9));
        if (fresh.length) { const s = fresh[idx++ % fresh.length]; stop(t); start(s, t, bored ? "bored" : "round"); if (bored) handovers++; }
        else if (bored) { stop(t); set = []; look(w, t); nextLook = t + LOOK_EVERY; if (scene) cause = "bored"; }
        else sceneEnds = t + Math.round(minutes * (0.75 + r() * 0.5));
      }
      if (!scene) continue;
      const cond = tied[scene], holds = cond && w[cond];
      const x = bs(scene); x.b = Math.min(1, x.b + (holds ? grow / TIED_SLOWER : grow));
      stats[scene] = (stats[scene] ?? 0) + 1; today[scene] = 1; (perPart[w.part] ??= {})[scene] = (perPart[w.part][scene] ?? 0) + 1;
      // The simulated user, when at the Mac: strokes what they like, shakes what they don't, and shakes a run that
      // goes on far past what they like, or a scene changed again too soon.
      if (!w.away && !w.quiet) {
        const like = hidden[scene] ?? 0, run = t - runStart;
        if (r() < 0.004 * Math.max(0, like)) { day.strokes++; if (design) liked[scene] = (liked[scene] ?? 0) + 0.15; }
        let shake = 0.004 * Math.max(0, -like);
        const longOne = run > 2 * IDEAL_RUN; if (longOne) shake += 0.003;
        if (run < 3 && t - lastChange < 3 && runs.length && runs.at(-1) < IDEAL_RUN / 3) shake += 0.02;
        if (r() < shake) {
          day.shakes++;
          // What the shake came after: a long run; a change boredom made; a change of its set going round. A shake
          // with neither is about the scene itself.
          if (longOne) day.long++; else if (run < 3 && cause === "bored") day.short++; else if (run < 3 && cause === "round") day.afterRound++;
          else if (design) liked[scene] = (liked[scene] ?? 0) - 0.2;
        }
      }
    }
    stop((d + 1) * 1440 - 1); set = []; prevOff = dd.macOff;
    daily.push(Object.keys(today).length); shakesByDay.push(day.shakes);
    if (design) {
      for (const s in liked) liked[s] *= 0.95;      // what it learned fades, a little each day
      // The daily tuning, each shake to what it came after: shakes in long runs make boredom grow sooner, shakes
      // right after a change boredom made make it grow later (within 0.5–3 %/min, 2–12 h, ±15% a day); shakes right
      // after its set went round are told to the looks, which then give each scene longer (10–60 min).
      const n = day.long + day.short;
      if (n) { const f = Math.max(0.85, Math.min(1.15, 1 + 0.15 * (day.long - day.short) / n)); grow = Math.max(0.005, Math.min(0.03, grow * f)); recover = Math.max(120, Math.min(720, recover * (2 - f))); }
      if (day.afterRound) minutes = Math.min(60, minutes * 1.15); else if (day.long) minutes = Math.max(10, minutes * 0.9);
    }
    growLog.push(+(grow * 100).toFixed(2)); minutesLog.push(Math.round(minutes));
  }
  const corr = (() => { const ks = BASE.filter(s => s in liked); if (ks.length < 3) return null; const a = ks.map(s => liked[s]), b = ks.map(s => hidden[s]); const ma = a.reduce((x, y) => x + y) / a.length, mb = b.reduce((x, y) => x + y) / b.length; let n = 0, da = 0, db = 0; for (let i = 0; i < a.length; i++) { n += (a[i] - ma) * (b[i] - mb); da += (a[i] - ma) ** 2; db += (b[i] - mb) ** 2; } return n / Math.sqrt(da * db); })();
  return { stats, perPart, runs, daily, looks, handovers, drawn, growLog, minutesLog, shakesByDay, corr, recover };
}

function summary(design) {
  const total = {}, part = {}; let runs = [], daily = [], looks = 0, handovers = 0, drawn = 0; const grow = [], shakes = [], corr = [], rec = [], mins = [], dailyRuns = [];
  for (let s = 1; s <= SEEDS; s++) {
    const o = simulate(1000 + s, design);
    for (const [k, v] of Object.entries(o.stats)) total[k] = (total[k] ?? 0) + v;
    for (const [p, m] of Object.entries(o.perPart)) for (const [k, v] of Object.entries(m)) (part[p] ??= {})[k] = (part[p][k] ?? 0) + v;
    runs = runs.concat(o.runs); daily = daily.concat(o.daily); looks += o.looks; handovers += o.handovers; drawn += o.drawn;
    grow.push(o.growLog); mins.push(o.minutesLog); shakes.push(o.shakesByDay); dailyRuns.push(o.daily); if (o.corr !== null) corr.push(o.corr); rec.push(o.recover);
  }
  const sum = Object.values(total).reduce((a, b) => a + b, 0);
  const share = Object.fromEntries(Object.entries(total).sort((a, b) => b[1] - a[1]).map(([k, v]) => [k, +(100 * v / sum).toFixed(1)]));
  const top = Object.fromEntries(PARTS.filter(p => part[p]).map(p => { const m = part[p], n = Object.values(m).reduce((a, b) => a + b, 0), [k, v] = Object.entries(m).sort((a, b) => b[1] - a[1])[0]; return [p, `${k} ${(100 * v / n).toFixed(0)}%`]; }));
  runs.sort((a, b) => a - b);
  const avgDay = arr => arr[0].map((_, i) => +(arr.reduce((a, x) => a + x[i], 0) / arr.length).toFixed(2));
  const sh = avgDay(shakes), half = Math.floor(DAYS / 2);
  return { share, scenesUsed: Object.keys(total).length, perDay: +(daily.reduce((a, b) => a + b, 0) / daily.length).toFixed(1),
    longestRun: runs.at(-1), medianRun: runs[Math.floor(runs.length / 2)], runP90: runs[Math.floor(runs.length * 0.9)],
    topByPart: top, looksPerDay: Math.round(looks / SEEDS / DAYS), handoversPerDay: +(handovers / SEEDS / DAYS).toFixed(1),
    drawn: +(drawn / SEEDS).toFixed(1), growByDay: avgDay(grow), minutesByDay: avgDay(mins), shakesByDay: sh, varietyByDay: avgDay(dailyRuns), recoverEnd: Math.round(rec.reduce((a, b) => a + b) / rec.length),
    shakesWeek1: +(sh.slice(0, half).reduce((a, b) => a + b, 0) / half).toFixed(1), shakesWeek2: +(sh.slice(half).reduce((a, b) => a + b, 0) / (DAYS - half)).toFixed(1),
    learnedVsHidden: corr.length ? +(corr.reduce((a, b) => a + b) / corr.length).toFixed(2) : null, danceMinutesPerDay: Math.round((total.dancing ?? 0) / SEEDS / DAYS) };
}

// Fit the chooser's taste so the run as now matches the real looks.
let fitError = 0;
for (let round = 0; round < 120; round++) {
  const sim = summary(false).share; fitError = 0;
  for (const sc of BASE) { const want = REAL[sc] ?? 0, got = sim[sc] ?? 0; fitError += Math.abs(want - got) / 2; taste[sc] = Math.min(8, Math.max(-8, taste[sc] + 0.3 * Math.log((want + 0.3) / (got + 0.3)))); }
}
// What-if: knitting fits fewer moments; no taste of the model's own for it; three more scenes for calm evenings.
if (EXP.includes("narrow")) baseFits.knitting = w => w.music ? 0.1 : w.part === "evening" || w.part === "late" ? 0.5 : 0.3;
if (EXP.includes("notaste")) taste.knitting = 0;
if (EXP.includes("more")) for (const n of ["evening-a", "evening-b", "evening-c"]) { baseFits[n] = w => w.part === "evening" || w.part === "late" ? 0.75 : 0.3; taste[n] = 0; BASE.push(n); }
const out = { days: DAYS, seeds: SEEDS, startGrow: START_GROW * 100, asNowOffRealBy: +fitError.toFixed(1), asNow: summary(false), design: summary(true) };
if (JSON_OUT) console.log(JSON.stringify(out));
else {
  console.log(`as now, fitted to the real looks: ${fitError.toFixed(1)}% of the time placed differently`);
  for (const k of ["asNow", "design"]) {
    const o = out[k];
    console.log(`\n== ${k} (${DAYS} days × ${SEEDS} runs) ==`);
    console.log(`scenes used ${o.scenesUsed}; a day ${o.perDay}; runs: median ${o.medianRun} min, 90% under ${o.runP90}, longest ${o.longestRun}; looks a day ${o.looksPerDay}; hand-overs a day ${o.handoversPerDay}; new scenes drawn ${o.drawn}; dancing ${o.danceMinutesPerDay} min a day`);
    console.log(`shakes a day: week 1 ${o.shakesWeek1}, week 2 ${o.shakesWeek2}; learned liking vs the user's hidden taste: r = ${o.learnedVsHidden}; growth by day: ${o.growByDay.join(" ")} %/min; recovery at the end ${o.recoverEnd} min; minutes a scene by day: ${o.minutesByDay.join(" ")}`);
    console.log(`top by time of day: ${Object.entries(o.topByPart).map(([p, v]) => `${p} ${v}`).join("; ")}`);
    console.log(Object.entries(o.share).slice(0, 16).map(([s, v]) => `${s} ${v}%`).join(", "));
  }
}
