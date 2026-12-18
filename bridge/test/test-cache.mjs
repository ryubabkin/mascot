// Replay a changing inventory with an in-memory model and a temporary allowance.
import "./isolate.mjs";
import assert from "node:assert/strict";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createAround } from "../around.mjs";

const folder = mkdtempSync(join(tmpdir(), "buddy-cache-"));
const prompts = [], results = [], systems = [];
let rules = "rules", scenes = "- dancing", clothing = "hat", large = false;
const around = createAround({
  folder, system: () => rules, inventory: () => ({ scenes, clothing }),
  options: system => ({ system }), answer: m => results.push(m),
  query({ prompt, options }) {
    systems.push(options.system);
    return (async function* () {
      for await (const m of prompt) {
        prompts.push(m.message.content);
        yield { type: "result", subtype: "success", result: '<stage silent="yes" look="30"/>',
          usage: { input_tokens: 20, cache_creation_input_tokens: 60,
            cache_read_input_tokens: large ? 20000 : 100, output_tokens: 10 } };
      }
    })();
  },
});
async function step(reason) {
  await around.look({ id: results.length + 1, kinds: ["own"], change: "10:05 awake", state: "quiet" });
  const m = results.at(-1);
  assert.equal(m.none, undefined);
  assert.equal(m.usage.session, reason);
  return prompts.at(-1);
}
try {
  const first = await step("start");
  assert.ok(first.includes("- dancing") && first.includes("hat"));
  const { ms, ...counts } = results[0].usage;
  assert.deepEqual(counts, { tokens: 100, session: "start", input: 80, created: 60, cached: 100, output: 10 });
  assert.doesNotMatch(await step("reuse"), /Current scenes|Current clothing/);
  scenes = "- waving";
  const changed = await step("reuse");
  assert.ok(changed.includes("- waving") && !changed.includes("dancing") && !changed.includes("Current clothing"));
  clothing = "none";
  const empty = await step("reuse");
  assert.match(empty, /Current clothing.*\nnone/);
  assert.ok(!empty.includes("Current scenes"));
  large = true;
  await step("reuse");
  large = false;
  assert.match(await step("size"), /- waving[\s\S]+Current clothing/);
  rules = "new rules";
  assert.match(await step("instructions"), /- waving[\s\S]+Current clothing/);
  assert.deepEqual(systems, ["rules", "rules", "new rules"]);
  around.close();
  assert.match(await step("start"), /- waving[\s\S]+Current clothing/);
  console.log("PASS cache replay, replacement, rollover and usage");
} finally {
  around.close();
  rmSync(folder, { recursive: true, force: true });
}
