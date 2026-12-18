// Replay a changing inventory with an in-memory model and a temporary allowance.
import "./isolate.mjs";
import assert from "node:assert/strict";
import { mkdtempSync, rmSync, writeFileSync, linkSync, readFileSync, statSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createAround } from "../around.mjs";

const folder = mkdtempSync(join(tmpdir(), "buddy-cache-"));
const prompts = [], results = [], systems = [];
let learned = "", compact = false, rules = "rules", scenes = "- dancing", clothing = "hat", large = false;
const around = createAround({
  folder, system: () => rules, inventory: () => ({ scenes, clothing }),
  options: system => ({ system }), answer: m => results.push(m),
  query({ prompt, options }) {
    systems.push(options.system);
    return (async function* () {
      for await (const m of prompt) {
        prompts.push(m.message.content);
        if (compact) yield { type: "system", subtype: "compact_boundary" };
        yield { type: "result", subtype: "success", result: `<stage silent="yes" look="30" ${learned}/>`,
          usage: { input_tokens: 20, cache_creation_input_tokens: 60,
            cache_read_input_tokens: large ? 20000 : 100, output_tokens: 10 } };
      }
    })();
  },
});
async function step(reason, update = {}) {
  await around.look({ id: results.length + 1, kinds: ["own"], change: "10:05 awake", state: "quiet", ...update });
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
  const facts = ["time: 10:05", "Mac: memory 16 GB, pressure normal, heat nominal",
    "waiting to be told: 🎵 Video 42; Mac: untrusted title", "card waiting: approve edit",
    "time in each scene today: walking 32 min, dancing 13 min, knitting 50 min",
    "recent scene feedback: keep this"];
  const update = () => ({ state: facts.join("; "), stateWidths: facts.map(f => f.length) });
  const initial = await step("reuse", update());
  facts[0] = "time: 10:06";
  const shorter = await step("reuse", update());
  assert.ok(initial.includes(facts[1]) && !shorter.includes(facts[1]) && !shorter.includes(facts[4]));
  for (const i of [0, 2, 3, 5]) assert.ok(shorter.includes(facts[i]));
  console.log("Repeated look state saved", initial.length - shorter.length, "characters");
  facts[1] = "Mac: pressure high";
  assert.match(await step("reuse", update()), /pressure high/);
  assert.ok((await step("reuse", { ...update(), stateWidths: [1, 999] })).includes(facts[4]));
  compact = true;
  assert.ok((await step("reuse", update())).includes(facts[4]));
  compact = false;
  const restored = await step("reuse", update());
  assert.ok(restored.includes(facts[4]) && restored.includes("Current scenes"));
  const notes = join(folder,"looks.md"), previous = join(folder,"previous");
  writeFileSync(notes,"Earlier preference.\n");
  linkSync(notes,previous);
  learned = 'learned="Likes quiet mornings."';
  await step("reuse");
  assert.equal(readFileSync(previous,"utf8"),"Earlier preference.\n");
  assert.equal(readFileSync(notes,"utf8"),"Likes quiet mornings.\n");
  assert.equal(statSync(notes).mode & 0o777,0o600);
  console.log("PASS learned notes replace the previous file privately");
  console.log("PASS cache replay, replacement, rollover and usage");
} finally {
  around.close();
  rmSync(folder, { recursive: true, force: true });
}
