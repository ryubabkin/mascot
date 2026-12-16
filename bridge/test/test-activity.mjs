// No model or local server. Simulate an unresponsive SDK and a concurrent Settings edit.
import { removeOnExit } from "./isolate.mjs";
import assert from "node:assert/strict";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createAround, lookNotesFile, readLookNotes } from "../around.mjs";

import { splitLook } from "../stage-filter.mjs";

const plan = text => splitLook(`<stage silent="yes" then="${text}"/>`).then;
for (const invalid of ["???", "new", " , new, ???"]) assert.equal(plan(invalid), undefined);
for (const rest of ["", "   "]) assert.deepEqual(plan(rest), []);
assert.deepEqual(plan("new, kite 5, ???"), ["kite"]);
assert.equal(splitLook('<stage silent="yes"/>').then, undefined);

const folder = removeOnExit(mkdtempSync(join(tmpdir(), "buddy-activity-")));
const answers = [], inputs = [];
let opened = 0, release;
const result = text => ({ type: "result", subtype: "success", result: text });
const around = createAround({
  folder, patience: 50, system: () => "test", options: () => ({}),
  allowance: { left: () => 100, dayLeft: () => 100, spend: () => 1 },
  answer: answer => answers.push(answer), scenes: () => ["kite"],
  query: async function* ({ prompt }) {
    const id = ++opened;
    for await (const message of prompt) {
      inputs.push(message.message.content);
      if (id === 1 || id === 4) yield await new Promise(resolve => { release = resolve; });
      else if (id === 2) {
        writeFileSync(lookNotesFile(folder), "");
        yield result('<stage silent="yes" then="kite" learned="Likes rain."/>');
      } else yield result('<stage silent="yes" then="???"/>');
    }
  }
});
const look = id => around.look({ id, kinds: ["sound"], change: "10:00 sound", state: "quiet" });
writeFileSync(lookNotesFile(folder), "Likes rain.");
const first = look(1);
look(2);
await first;
assert.equal(answers[0].error, "look timed out");
assert.deepEqual(answers[1].then, ["kite"]);
assert.equal(answers[1].noted, false);
assert.equal(readLookNotes(folder), "");
release(result('<stage learned="Late result."/>'));
await look(3);
assert.equal(opened, 3);
assert.equal(inputs.at(-1).includes("Likes rain."), false);
assert.equal(answers[2].then, undefined);
assert.equal(readLookNotes(folder), "");
around.close();
const cancelled = look(4);
await new Promise(resolve => setImmediate(resolve));
around.close();
await cancelled;
release(result('<stage then="kite"/>'));
await look(5);
assert.deepEqual(answers.map(a => a.id), [1, 2, 3, 5]);
await around.look({ id: 6, kinds: ["shook"], change: "10:00 " + "а".repeat(21000) + "; 11:00 latest shake", state: "quiet" });
assert.ok(inputs.at(-1).includes("What changed: 11:00 latest shake."));
around.close();
console.log("Activity checks passed");
