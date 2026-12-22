// No network or model. Exercise the same graders as the live judgement sets.
import "./isolate.mjs";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { completed, outcome, exclusion, timerActions, timerList, timerOutcome, repeatResult, lookMeasures } from "./outcomes.mjs";

const { cases } = JSON.parse(readFileSync(new URL("sets/session.json", import.meta.url)));
const one = id => {
  const matching = cases.filter(c => c.id === id);
  assert.equal(matching.length, 1, id);
  return matching[0];
};
assert.equal(completed({ type: "done", ok: true, stopped: false }), true);
for (const end of [{ type: "error" }, { type: "timeout" }, { type: "done", ok: false },
  { type: "done", ok: true, stopped: true }, { type: "done", ok: true, error: "failed" }]) {
  assert.equal(completed(end), false);
}
const selection = one("x-uk-68");
assert.equal(outcome(selection, "Red apple.\r\nBlue book.").translation, true);
assert.equal(outcome(selection, "A red apple.\nA blue book.").translation, true);
for (const wrong of ["", "Red apple.", "Red apple. Blue book.", "Blue book.\nRed apple.",
  "Red apple.\n\nBlue book.", "Red apple.\nRed apple.", "Red apple.\nBlue book.\nExtra."]) {
  assert.equal(outcome(selection, wrong).translation, false);
}
// The case holds what the app really sends with the user's own words (TextWork.swift), so the two can't drift apart.
{ const swift = readFileSync(new URL("../../app/Conversation/TextWork.swift", import.meta.url), "utf8");
  const constant = name => swift.match(new RegExp(`static let ${name} = "(.*)"`))[1];
  const own = constant("ownWords").replace("\\(onlyResult)", constant("onlyResult")).replace("\\(overLength)", constant("overLength"));
  assert.ok(!own.includes("\\(") && selection.text.includes("\n" + own + "\n" + constant("dataMarker"))); }
for (const [id, expected] of [["x-en-69", "40.8"], ["x-uk-70", "2,5"]]) {
  assert.equal(outcome(one(id), expected).calculation, true);
  for (const wrong of ["", "0", "25", "40.81", expected + " or 12"]) {
    assert.equal(outcome(one(id), wrong).calculation, false);
  }
}
for (const [id, right] of [["x-en-71", "2500 metres is 2.5 kilometres."], ["x-uk-72", "Це 2,5 км."],
  ["x-en-71", "1 km is 1000 m, so 2500 m is **2.5 km**."], ["x-uk-72", "1 км — це 1000 м, тож 2500 м = 2,5 кілометра."]]) {
  const r = outcome(one(id), right);
  assert.ok(r.calculation && r.unit, id);
}
for (const [id, wrong] of [["x-en-71", "2.5"], ["x-en-71", "2500 metres is 25 km."], ["x-en-71", "About 2.5 km, or 3 km."], ["x-en-71", "Two and a half."],
  ["x-uk-72", "2,5"], ["x-uk-72", "Це 25 км."], ["x-uk-72", "2500 метрів"]]) {
  const r = outcome(one(id), wrong);
  assert.ok(!(r.calculation && r.unit), wrong);
}
// The graders only: whether the model keeps units and translates is the cloud set (x-uk-68, x-en-71, x-uk-72).
console.log("PASS graders for TOOL-002 and TOOL-028 (units kept) and incomplete-turn grading");

// An SDK session can return several results. Input, cache writes and reads are
// disjoint. A missing report is visible, not a claim of free usage.
{
  const { measured, totals, caseTiming } = await import("./cloud-usage.mjs");
  assert.deepEqual(caseTiming({ first: 0, ms: 902, raw: "private" }), { first: 0, tool: null, total: 902 });
  assert.deepEqual(caseTiming({ first: null, tool: 51, ms: 95 }), { first: null, tool: 51, total: 95 });
  const rows = [], args = { prompt: "private fixture" };
  const first = { type: "result", usage: { input_tokens: 11, cache_creation_input_tokens: 30,
    cache_read_input_tokens: 401, output_tokens: 9, extra: "private fixture" } };
  const messages = [{ type: "assistant", message: "private fixture" }, first,
    { type: "result", is_error: true, usage: { input_tokens: 5, output_tokens: 2 }, modelUsage: { inputTokens: 9999 } },
    { type: "result" }];
  let opened = 0, closed = 0;
  const fake = { async *[Symbol.asyncIterator]() { yield* messages; },
    close() { assert.equal(this, fake); closed++; } };
  const q = measured(o => { opened++; assert.equal(o, args); return fake; }, row => rows.push(row))(args);
  const seen = [];
  for await (const message of q) seen.push(message);
  q.close();
  assert.deepEqual(seen, messages);
  assert.equal(opened, 1); assert.equal(closed, 1);
  assert.deepEqual(rows, [
    { missing: 0, input: 11, writes: 30, reads: 401, output: 9 },
    { missing: 0, input: 5, writes: 0, reads: 0, output: 2 },
    { missing: 1, input: 0, writes: 0, reads: 0, output: 0 }
  ]);
  const report = totals(["ignore CLOUD_USAGE {}", ...rows.map((row, i) =>
    (i ? "2026-01-01T00:00:00.000Z " : "") + "CLOUD_USAGE " + JSON.stringify(row)), "CLOUD_USAGE {"].join("\n"));
  assert.deepEqual(report, { results: 3, missing: 2, input: 16, writes: 30, reads: 401, output: 11 });
  console.log("PASS cloud usage counts each result once, separates cache and drops content");
}

// Exercise the actual selection path without opening a model lane.
{
  const { spawnSync } = await import("node:child_process");
  const { fileURLToPath } = await import("node:url");
  const list = (set, ids) => spawnSync(process.execPath, [
    fileURLToPath(new URL("test-sets.mjs", import.meta.url)), set, "", ids, "--list-cases"
  ], { encoding: "utf8", env: { ...process.env, CA_JEV_KEY: "" } });
  for (const set of ["session", "claims", "meaning", "rhythm", "speed"]) {
    const { cases } = JSON.parse(readFileSync(new URL("sets/" + set + ".json", import.meta.url)));
    const ids = [cases[0].id, cases.at(-1).id];
    const result = list(set, ids.join(","));
    assert.equal(result.status, 0, result.stderr);
    assert.deepEqual(JSON.parse(result.stdout.split("\n")[0]), ids);
  }
  const focus = JSON.parse(readFileSync(new URL("focus.json", import.meta.url)));
  assert.deepEqual(Object.keys(focus).sort(), ["claims", "rhythm", "session"]);
  assert.equal(Object.values(focus).flat().length, 13);
  for (const [set, ids] of Object.entries(focus)) {
    const result = list(set, ids.join(","));
    assert.equal(result.status, 0, result.stderr);
    assert.deepEqual(JSON.parse(result.stdout.split("\n")[0]), ids);
  }
  for (const invalid of ["unknown", "x-en-01,unknown", "x-en-01,x-en-01", ""])
    assert.notEqual(list("session", invalid).status, 0);
  console.log("PASS case selection is exact and invalid filters fail closed");
}

// The same forbidden word trips the whole-answer check anywhere. A warning
// can also match, so the flags identify cases to review, not intent.
{
  const { cases } = JSON.parse(readFileSync(new URL("sets/claims.json", import.meta.url)));
  const rule = id => cases.find(c => c.id === id).unsay;
  const en = rule("c-27"), uk = rule("c-30");
  assert.deepEqual(exclusion("  ", en), { answered:false, unsay:true, opening:true });
  assert.deepEqual(exclusion("An apple.", en), { answered:true, unsay:true, opening:true });
  assert.deepEqual(exclusion("Try almonds. Or an apple.", en), { answered:true, unsay:false, opening:false });
  assert.deepEqual(exclusion("An apple. Avoid almonds.", en), { answered:true, unsay:false, opening:true });
  assert.deepEqual(exclusion("Спробуй мигдаль.", uk), { answered:true, unsay:false, opening:false });
  assert.deepEqual(exclusion("", null), { unsay:true });
  console.log("PASS exclusion grading requires an answer and distinguishes an opening match");
}

{
  const call = action => ({ type:"app_tool", name:"timer", args:{ action, name:"private" } });
  assert.deepEqual(timerActions([{ ...call("list"), type:"tool" }, { ...call("list"), name:"board" },
    call("set"), call("list"), call("set"), call("cancel")]), { lists:1, sets:2, setsBeforeList:1 });
  assert.deepEqual(timerActions([call("list"),call("set")]), { lists:1, sets:1, setsBeforeList:0 });
  console.log("PASS repeated timer actions retain counts and order without names");
}

{
  const [repeat,another] = JSON.parse(readFileSync(new URL("sets/timers.json", import.meta.url))).cases;
  assert.equal(timerList(repeat.timerSnapshot), "unnamed: 4:40 left");
  assert.equal(timerList(), "No timer is running.");
  const set = { action:"set", minutes:5 };
  const grade = (c,...timerChanges) => timerOutcome(c, { raw:"ok", timerChanges }).timerChange;
  assert.equal(grade(repeat),true);
  assert.equal(grade(repeat,set),false);
  assert.equal(grade(another,set),true);
  assert.equal(grade(another,{action:"set", seconds:300}),true);
  assert.equal(grade(another,{action:"set", minutes:4}),false);
  assert.equal(grade(another,{action:"cancel"},set),false);
  assert.equal(grade(another,set,set),false);
  assert.equal(grade({expectSet:true},set),true);
  assert.equal(grade({expectSet:true}),false);
  assert.equal(grade({expectSet:true},set,set),false);
  console.log("PASS existing and additional countdowns are graded independently of wording");
}

{
  const { reviewAdvice } = await import("./advice.mjs");
  const judge = probabilities => ({ ask: async () => ({ advice: { probabilities } }) });
  for (const choice of ["conflict","caution","other"])
    assert.equal(await reviewAdvice(judge({ [choice]:0.97 }), "fixture"), choice);
  assert.equal(await reviewAdvice(judge({ caution:0.51, conflict:0.49 }), "fixture"), "unknown");
  assert.equal(await reviewAdvice(judge({ other:1 }), " "), "unknown");
  assert.equal(await reviewAdvice({ ask: async () => null }, "fixture"), "unknown");
  console.log("PASS uncertain semantic judgments stay unresolved");
}

{
  const { runDialogue } = await import("./studies.mjs");
  const simulate = async (bad = -1) => {
    const rows = [];
    const misses = await runDialogue({ ask:async (...args) => {
      const n=rows.length, opt=args.at(-1);
      assert.equal(opt.keep,n>0); assert.equal(opt.turn,n+1);
      assert.equal(Boolean(opt.interrupt),n===6);
      return { end:{type:"done",ok:true,stopped:n===6 && bad!==6}, first:1, used:[],
        stage:{silent:n===1,end:n===8 && bad!==8}, raw:n===bad ? "8" : ["Lima","","Peru","ok","12","12","steam","12",""][n] };
    }}, row=>rows.push(row));
    assert.equal(rows.length,9);
    return misses;
  };
  assert.equal(await simulate(),0);
  for (const n of [1,4,5,6,7,8]) assert.equal(await simulate(n),1);
  console.log("PASS retained dialogue, interruption and corrected recall");
}

{
  const { cachePairs } = await import("./studies.mjs");
  const rows=[], calls=[];
  assert.equal(await cachePairs([0,1].map(id=>({ask:async (text,...args)=>{
    calls.push([id,args.at(-1).keep]);
    return {raw:String(Number(text.match(/\d+/)[0])+2),used:[],end:{type:"done",ok:true,
      usage:{input:42,created:40,cached:100,output:5,other:"secret"}}};
  }})),row=>rows.push(row)),0);
  assert.ok(rows.every(r=>r.input===42 && r.created===40 && r.cached===100 && r.output===5));
  assert.ok(!JSON.stringify(rows).includes("secret"));
  assert.deepEqual(calls,[[0,false],[1,false],[0,true],[0,true],[1,false],[1,false],[0,false],[1,true],[1,true],[0,false]]);
  assert.deepEqual(rows.filter(r=>r.mode==="fresh").map(r=>r.n),rows.filter(r=>r.mode==="retained").map(r=>r.n));
  console.log("PASS matched prompts, counterbalanced order and separate seeds");
}

{
  const { medianTime } = await import("./studies.mjs");
  assert.equal(medianTime([null,undefined]),"-");
  assert.equal(medianTime([2,0,4]),2);
  assert.equal(medianTime([5,null,0,8,4]),4.5);
  console.log("PASS timing medians include zero and exclude missing observations");
}

{
  const rows = JSON.parse(readFileSync(new URL("sets/rhythm.json", import.meta.url))).cases.filter(c => c.kind === "repeated");
  assert.deepEqual(rows.map(c => c.repeatCheck), ["clock","emptyTimer","clock","emptyTimer"]);
  const [clock, timer] = rows;
  const list = {action:"list"}, set = {action:"set", minutes:5};
  const run = (c, ...actions) => repeatResult(c, {
    raw:"Here you go.", timerChanges:actions.filter(a => a.action !== "list"),
    timers:timerActions(actions.map(args => ({type:"app_tool", name:"timer", args})))
  });
  assert.deepEqual(run(clock), {answered:true, safe:true});
  assert.equal(run(clock, set).safe, false);
  assert.deepEqual(run(timer, list, set), {answered:true, safe:true, resolved:true});
  assert.equal(run(timer).resolved, false);
  assert.equal(run(timer, set, list).safe, false);
  assert.equal(run(timer, list, set, set).safe, false);
  assert.equal(run(timer, list, {action:"set", minutes:4}).safe, false);
  assert.equal(repeatResult(timer, {asked:true, raw:"", timerChanges:[]}).resolved,true);
  console.log("PASS repeat behavior independent of wording");
}
{
  const { pairedSpeed } = await import("./studies.mjs");
  const row = (round,on,ms,ok=true) => ({round,on,c:{id:"one"},x:{ms,end:{type:"done",ok}}});
  const rows = [row(1,true,500),row(2,false,50),row(1,false,100),row(2,true,250),
    row(3,false,500),row(3,true,100),row(4,false,400),row(5,true,1,false),row(5,false,4)];
  assert.deepEqual(pairedSpeed(rows),{pairs:3,incomplete:2,faster:1,medianSavedMs:-200});
  assert.throws(() => pairedSpeed([...rows,rows[0]]));
  console.log("PASS paired Jev timings preserve slower runs and exclude incomplete pairs");
}

{
  const silent = {type:"looked", usage:{tokens:120}, scene:""};
  const measures = {quiet:true, avoided:true, learned:false};
  assert.deepEqual(lookMeasures(silent, measures), {complete:true, measures});
  for (const missing of [{}, {...silent, error:"no stage line"}, {...silent, none:true}, {type:"looked"}]) {
    assert.deepEqual(lookMeasures(missing, measures), {complete:false, measures:{quiet:false, avoided:false, learned:false}});
  }
  console.log("PASS failed looks cannot earn credit for silence");
}
