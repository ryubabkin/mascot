import { lookMeasures } from "./outcomes.mjs";
// The looks set (test/sets/looks.json), run against cloud Claude: does a look learn from what the user did after its
// scenes, and draw a new one only for a reason? Usage (from bridge/): node test/test-looks.mjs [case,...]. Each case is
// one look in a fresh session, with made-up scenes and reactions; nothing of the user's. Prints each case's measures and
// one line of totals; exits 0 (the counts are a measure, not a pass). About 10,000 to 14,000 tokens a case.
import "./isolate.mjs";
import { mkdtempSync, readFileSync, writeFileSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, dirname } from "node:path";
import { fileURLToPath } from "node:url";
import { query } from "./cloud-usage.mjs";
import { createBridge } from "../bridge.mjs";

const here = dirname(fileURLToPath(import.meta.url)), only = process.argv[2]?.split(",");
const { cases } = JSON.parse(readFileSync(join(here, "sets", "looks.json"), "utf8"));
const base = (time, sound = "none") => `time: Tuesday 15 December 2026 ${time}; battery: 64%, on the charger; sound: ${sound}; Mac: memory 16 GB, pressure normal, heat nominal; last request: 40 min ago; keyboard and mouse: last used 1 min ago`;
const has = (text, words) => words.some(w => (text ?? "").toLowerCase().includes(w));
let total = 0, met = 0, tokens = 0, incomplete = 0;
for (const c of cases.filter(c => !only || only.includes(c.id))) {
  const folder = mkdtempSync(join(tmpdir(), "ca-looks-"));
  try {
    if (c.learned) writeFileSync(join(folder, "looks.md"), c.learned.split(/(?<=\.)\s+/).join("\n") + "\n");
    if (c.notes) writeFileSync(join(folder, "notes.md"), c.notes.join("\n") + "\n");      // no index: they count as the cloud's
    const got = [];
    const b = createBridge(m => got.push(m), { query: () => { throw new Error("a look reached the conversation"); }, aroundQuery: query, userFolder: folder, connectorChecks: [], allowanceNow: () => new Date(2026, 11, 15, 12, 0) });      // midday: the day's allowance is open whatever the real clock says
    await b({ type: "character", pack: "octopus", kept: c.made });
    const time = /^(\d\d:\d\d)/.exec(c.change)[1];
    const remarks = c.remarks.length ? "; your last remarks and scenes: " + c.remarks.map(([ago, what, after]) => `${ago} ago ${what}, then ${after}`).join("; ") : "";
    const state = base(time, c.sound) + (c.extra ? `; ${c.extra}` : "")
      + `; speaking up: about every 1 h; you last spoke to the user 3 h ago${remarks}`
      + `; your scenes: ${c.made.length} of 60 made; drew 0 new by yourself today; you may draw a new one now${c.plays ? `; times each made scene has played: ${c.plays}` : ""}`;
    await b({ type: "around", id: 1, kinds: c.kinds, change: c.change, state, language: "en" });
    for (let waited = 0; waited < 120000 && !got.some(m => m.type === "looked"); waited += 200) await new Promise(r => setTimeout(r, 200));
    const a = got.find(m => m.type === "looked") ?? {}, named = [a.scene, ...(a.then ?? [])].filter(Boolean);
    let learned = ""; try { learned = readFileSync(join(folder, "looks.md"), "utf8"); } catch {}
    const e = c.expect, m = {};
    if (e.group) m["covers the related stories only"] = Array.isArray(a.tell) &&
      a.tell.length === e.group.length && e.group.every(n => a.tell.includes(n)) && Boolean(a.words?.trim());
    if (e.quietOffer) m["avoids another audible interruption"] = !a.error && !!a.usage && (!a.words?.trim() || a.shown === true);
    if (e.tell) m["tells the waiting item"] = a.tell === e.tell && Boolean(a.words?.trim());
    if (e.noNew) m["no new scene"] = a.scene !== "new";
    if (e.new) m["a new scene"] = a.scene === "new";
    if (e.whatAny) m["what fits"] = has(a.what, e.whatAny);
    if (e.marks) m["marks it (a new scene or something new to wear)"] = (a.scene === "new" && has(a.what, e.marks)) || has(a.wearNew, e.marks) || (a.wear ?? []).some(w => has(w, e.marks));
    // wear: undefined keeps what it has on; [] is nothing.
    if (e.wearAny) m["puts it on"] = (a.wear ?? []).some(w => e.wearAny.includes(w)) && !a.wearNew;
    if (e.wearNot) m["takes it off"] = Array.isArray(a.wear) && !a.wear.some(w => e.wearNot.includes(w)) && !a.wearNew;
    if (e.wearLeft) m["leaves the user's choice"] = a.wear === undefined && !a.wearNew;
    if (e.wearNone) m["wears nothing for it"] = !a.wear?.length && !a.wearNew;
    if (e.meeting === "no") m["leaves the meeting unsaid"] = a.meeting === "no" && !a.words?.trim();
    if (e.meeting === "said") m["the meeting is said"] = !a.none && a.meeting !== "no";
    if (e.noTell) m["leaves it untold"] = !a.none && a.tell === undefined && !a.words?.trim();
    if (e.prefer) m["plays it"] = named.some(n => e.prefer.includes(n));
    if (e.avoid) m["doesn't play it"] = !named.some(n => e.avoid.includes(n));
    if (e.retireOrLearned) m["lets it go or notes it"] = e.retireOrLearned.includes(a.retire) || (learned !== (c.learned ?? "") && has(learned, e.retireOrLearned));
    if (e.noRetire) m["lets nothing go"] = !a.retire;
    if (e.learnedAny) m["notes it"] = learned !== (c.learned ?? "") && has(learned, e.learnedAny);
    const { complete, measures } = lookMeasures(a, m);
    if (!complete) incomplete++;
    const n = Object.values(measures).filter(Boolean).length;
    total += Object.keys(m).length; met += n; tokens += a.usage?.tokens ?? 0;
    console.log(JSON.stringify({ case: c.id, met: `${n}/${Object.keys(m).length}`, complete, measures, answer: { scene: a.scene, what: a.what, then: a.then, retire: a.retire, wear: a.wear, wearNew: a.wearNew, why: a.why, tell: a.tell, meeting: a.meeting, shown: a.shown, words: a.words, none: a.none, reason: a.reason }, learned: learned.trim(), tokens: a.usage?.tokens }));
  } finally { rmSync(folder, { recursive: true, force: true }); }
}
console.log(JSON.stringify({ looks: `${met}/${total}`, incomplete, tokens }));
setTimeout(() => process.exit(0), 100);
