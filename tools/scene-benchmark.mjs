// Optional cloud experiment. Use only shipped characters and synthetic briefs.
// A fresh session per cell keeps the previous attempt out of the next prompt.
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import assert from "node:assert/strict";

const briefs = [
  ["octopus", "strums a small guitar, then bows"],
  ["alpaca", "jumps a turning skipping rope"],
  ["octopus", "blows a soap bubble that rises and pops"]
];
// Paired briefs keep character and task difficulty separate from model comparisons.
const complex = ["octopus", "alpaca"].flatMap(character => [
  [character, "Toss a blue ball over your head, catch it on the other side, then hold it still."],
  [character, "Blow two soap bubbles of different sizes. Let them drift apart, pop only the larger one and watch the other float away."]
]);
const arms = ["sonnet", "opus", "sonnet-low"];
function schedule() {
  return briefs.flatMap((_, i) => arms.map((_, j) => [i, arms[(i+j)%arms.length]]));
}
function strategy(arm, params) {
  if (arm !== "sonnet-low" || !params.options.systemPrompt.startsWith("You write small animation scripts")) return params;
  return {...params, options:{...params.options, effort:"low"}};
}
async function coverage() {
  const {createPlayer} = await import("../bridge/player.mjs");
  const {reviewFrames, reviewPlan, framePng} = await import("../bridge/frames.mjs");
  const player = createPlayer();
  const pictures = rows => new Set(rows.map(f => framePng(f, {scale:8, background:228}).toString("base64")));
  let checked = 0, improved = 0;
  for (const character of new Set(briefs.map(([name]) => name))) {
    for (const scene of player.scenes(character)) {
      const film = await player.film(character, scene, {dir:1});
      const initial = reviewFrames(film), {samples, policy} = reviewPlan(film);
      const before = pictures(initial), after = pictures(samples);
      const index = f => film.frames.indexOf(f);
      assert.equal(samples.length, initial.length);
      assert.equal(samples[0], initial[0]);
      assert.equal(samples.at(-1), initial.at(-1));
      assert(samples.every((f,i) => !i || index(f) > index(samples[i-1])));
      for (const picture of before) assert(after.has(picture), "lost a sampled image");
      for (let i=1; i<initial.length; i++) {
        if (index(initial[i]) === index(initial[i-1])+1)
          assert(samples.includes(initial[i-1]) && samples.includes(initial[i]), "lost a transition");
      }
      assert.equal(policy === String(reviewFrames), initial.every((f,i) => f === samples[i]));
      checked++;
      if (after.size > before.size) improved++;
    }
  }
  assert(checked > 0);
  console.log({checked, improved});
}

async function run(paired = false) {
  const dir = mkdtempSync(join(tmpdir(), "buddy-scenes-"));
  process.env.CA_USER_FOLDER = dir;
  process.env.CA_CLAUDE_SETTINGS = join(dir, "settings.json");
  const { createWriter } = await import("../bridge/writer.mjs");
  const { createPlayer } = await import("../bridge/player.mjs");
  const { sheet, reviewPlan } = await import("../bridge/frames.mjs");
  const { findProgram, loadConfig } = await import("../bridge/config.mjs");
  const { query } = await import("../bridge/test/cloud-usage.mjs");
  const models = loadConfig().builder.models;
  assert(models.sonnet && models.opus);
  const cleanEnv = () => Object.fromEntries(["HOME","USER","LOGNAME","SHELL","LANG","TMPDIR","PATH"]
    .filter(k => process.env[k]).map(k => [k, process.env[k]]));
  console.log("Approved contact sheets", dir);
  const cases = paired ? complex : briefs;
  const trials = paired ? cases.map((_, i) => [i, "sonnet"]) : schedule();
  for (const [i, arm] of trials) {
    const [character, wanted] = cases[i];
    let lowRequested = false;
    const writer = createWriter({query: params => {
      const chosen = strategy(arm, params);
      if (chosen !== params) lowRequested = true;
      return query(chosen);
    }, models, effort: paired ? undefined : null,      // the arms set their own; the paired trial is the writer as it ships
      cleanEnv, claude:findProgram("claude") ?? "claude", player:createPlayer()});
    try {
      const start = performance.now();
      const r = await writer.write({character, wanted, model:arm === "opus" ? "opus" : "sonnet"});
      const total = Math.round(performance.now() - start);
      assert.equal(lowRequested, arm === "sonnet-low", "Check the writer prompt before comparing effort settings");
      const row = {i, character, arm, total, approved:!!r.film, ...r.timing, writerTokens:r.tokens, criticTokens:r.criticTokens};
      if (r.film) {
        const t = performance.now();
        const selected = reviewPlan(r.film).samples;
        const picture = sheet({frames:selected});
        row.sheetMs = +(performance.now()-t).toFixed(2);
        row.indices = selected.map(f=>r.film.frames.indexOf(f));
        writeFileSync(join(dir, i+"-"+arm+"-critic.png"),picture.png);
        writeFileSync(join(dir, i+"-"+arm+".png"),sheet(r.film,{count:15,across:5,scale:5}).png);
      }
      console.log("SCENE", JSON.stringify(row));
    } finally { writer.close(); }
  }
}
if (process.argv[2] === "--cloud") await run();
else if (process.argv[2] === "--complex-cloud") await run(true);
else if (process.argv[2] === "--coverage") await coverage();
else if (process.argv[2] === "--selftest") {
  assert.equal(complex.length, 4);
  assert.equal(new Set(complex.map(([id]) => id)).size, 2);
  assert.deepEqual(complex.slice(0,2).map(c=>c[1]), complex.slice(2).map(c=>c[1]));
  const plan = schedule();
  for (let i=0; i<arms.length; i++) {
    assert.deepEqual(new Set(plan.filter(([b])=>b===i).map(([,a])=>a)), new Set(arms));
    assert.equal(new Set(plan.filter((_,n)=>n%arms.length===i).map(([,a])=>a)).size, arms.length);
  }
  const critic = {options:{systemPrompt:"You check scenes"}}, writer = {options:{systemPrompt:"You write small animation scripts for Buddy"}};
  assert.equal(strategy("sonnet-low",writer).options.effort,"low");
  for (const arm of arms) assert.equal(strategy(arm,critic),critic);
  const other = {options:{systemPrompt:"An unfamiliar task"}};
  assert.equal(strategy("sonnet-low",other),other);
  assert.equal(strategy("sonnet",writer),writer);
  assert.equal(strategy("opus",writer),writer);
} else console.log("Use --selftest, --coverage or --complex-cloud (four paid paired trials) or --cloud (nine paid scene attempts).");
