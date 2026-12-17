// No network or model. Exercise the same graders as the live judgement sets.
import "./isolate.mjs";
import assert from "node:assert/strict";
import { readFileSync } from "node:fs";
import { completed, outcome } from "./outcomes.mjs";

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
