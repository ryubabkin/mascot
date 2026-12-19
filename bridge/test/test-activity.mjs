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
        yield result('<stage silent="yes" then="kite" scene="new" what="rain" retire="kite" learned="Likes rain."/>');
      } else yield result('<stage silent="yes" then="???"/>');
    }
  }
});
const look = id => around.look({ id, kinds: ["sound"], change: "10:00 sound", state: "quiet" });
writeFileSync(lookNotesFile(folder), "Likes rain.");
const first = look(1);
look(2);
await first;
assert.equal(answers[0].error, "timeout");
assert.deepEqual(answers[1].then, ["kite"]);
assert.equal(answers[1].noted, false);
assert.ok(!answers[1].scene && !answers[1].retire && !answers[1].what);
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
// Both the bridge log and the app receive a category only, even for SDK result errors.
for (const [message, category] of [
  ["429 rate_limit_error", "rate limit"], ["529 overloaded_error", "overloaded"],
  ["Not logged in", "auth"], ["fetch failed", "network"], ["unknown", "other"],
  ["", "session ended"], ["missing stage", "no stage line"]
]) {
  const logs = [], stderr = console.error;
  const failed = createAround({
    folder, system: () => "test", options: () => ({}), answer: a => answers.push(a),
    allowance: { left: () => 100, dayLeft: () => 100, spend: () => 0 },
    query: async function* () {
      if (!message) return;
      if (message === "missing stage") yield result("private answer");
      else yield { type: "result", subtype: "error_during_execution", is_error: true, result: "", errors: [message + " private text"] };
    }
  });
  try {
    console.error = (...args) => logs.push(args.join(" "));
    await failed.look({ id: 7, kinds: ["sound"], change: "10:00 sound", state: "quiet" });
  } finally { console.error = stderr; failed.close(); }
  assert.equal(answers.at(-1).error, category);
  assert.deepEqual(logs, ["look failed: " + category]);
}

// An open SDK session costs no model turn until a request actually arrives.
// Measure a quiet helper separately from the SDK process and the native app.
{
  const { createBridge } = await import("../bridge.mjs");
  let sessions = 0, requests = 0;
  const bridge = createBridge(() => {}, {
    userFolder: removeOnExit(mkdtempSync(join(tmpdir(), "buddy-idle-"))),
    instructions: "test", connectorChecks: [], player:{describe:async () => [], worn:() => []},
    query: ({prompt}) => {
      sessions++;
      return {
        async *[Symbol.asyncIterator]() { for await (const message of prompt) requests++; },
        close() {}, mcpServerStatus:async () => []
      };
    }
  });
  await bridge({type:"warm"});
  await bridge({type:"warm"});
  const start = performance.now(), cpu = process.cpuUsage();
  await new Promise(resolve => setTimeout(resolve, 5000));
  const elapsed = performance.now() - start, used = process.cpuUsage(cpu);
  console.log("IDLE_HELPER", JSON.stringify({sessions, requests, elapsed,
    cpuPercent:(used.user + used.system) / (elapsed * 10), residentBytes:process.memoryUsage.rss()}));
  assert.equal(sessions,1);
  assert.equal(requests,0);
  await bridge({type:"new"});
}
console.log("Activity checks passed");
