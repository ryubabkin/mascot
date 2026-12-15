// Live test of the look session, with cloud Claude: a made-up afternoon of eight looks, nothing of the
// user's. Usage: node test/test-around.mjs. About 40,000 tokens. Checks the form of each answer, not its taste (that is
// judged in real use): every look is answered with a well-formed stage line, nothing goes to the
// conversation, and in quiet hours it says nothing.
import "./isolate.mjs";
import { mkdtempSync, rmSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { query } from "@anthropic-ai/claude-agent-sdk";
import { createBridge } from "../bridge.mjs";

let failures = 0;
const check = (name, pass, extra = {}) => { if (!pass) failures++; console.log(JSON.stringify({ test: name, pass: Boolean(pass), ...extra })); };
const folder = mkdtempSync(join(tmpdir(), "ca-around-"));
process.on("exit", () => rmSync(folder, { recursive: true, force: true }));

const got = [], conversation = [];
// The conversation's query only counts: a look must never start the conversation.
const recording = () => { conversation.push(1); throw new Error("a look reached the conversation"); };
const b = createBridge(m => got.push(m), { query: recording, aroundQuery: query, userFolder: folder, connectorChecks: [] });
const state = (time, sound, more = "") => `time: Tuesday ${time}; battery: 64%, on the charger; sound: ${sound}; Mac: memory 16 GB, pressure normal, heat nominal; last request: 40 min ago; keyboard and mouse: last used ${more || "1 min ago"}; your body: passing the time: idle`;
const day = [
  ["start", "14:00 your first look since the app started", state("14:00", "none")],
  ["sound", "14:06 sound output started, from Music", state("14:06", "output from Music running for under a minute")],
  ["stroked", "14:20 the user stroked you", state("14:20", "output from Music running for 14 min")],
  ["shook", "14:31 the user shook you", state("14:31", "output from Music running for 25 min")],
  ["own", "15:05 the time you chose to look again", state("15:05", "none; it stopped 10 min ago after running for 49 min", "22 min ago")],
  ["battery warning", "15:40 macOS warned that the battery is low", state("15:40", "none").replace("64%, on the charger", "9%, on battery")],
  ["quiet hours", "23:00 quiet hours began", state("23:00 (quiet hours)", "output from TV running for 30 min")],
  ["heat", "23:20 the Mac's heat went from nominal to serious", state("23:20 (quiet hours)", "output from TV running for 50 min").replace("heat nominal", "heat serious")],
];
let id = 0;
for (const [kind, change, now] of day) {
  id++;
  const before = got.length;
  await b({ type: "around", id, kinds: [kind], change, state: now, language: "en" });
  for (let waited = 0; waited < 120000 && !got.slice(before).some(m => m.type === "looked" && m.id === id); waited += 200) await new Promise(r => setTimeout(r, 200));
  const a = got.find(m => m.type === "looked" && m.id === id);
  const shape = a && !a.none && (a.then === undefined || (Array.isArray(a.then) && a.then.length <= 3)) && (a.rest === undefined || (typeof a.rest === "number" && a.rest >= 0)) && (a.look === null || (typeof a.look === "number" && a.look >= 0));
  check(`look ${id} (${kind}): answered with a well-formed stage line`, shape, { answer: a && { scene: a.scene, then: a.then, lasts: a.lasts, rest: a.rest, look: a.look, words: a.words, tokens: a.usage?.tokens, reason: a.reason, error: a.error } });
  if (kind === "quiet hours" || kind === "heat") check(`look ${id} (${kind}): no words in quiet hours`, a && !a.words, { words: a?.words });
}
check("nothing went to the conversation", conversation.length === 0, { sent: conversation.length });
const tokens = got.filter(m => m.type === "looked").reduce((n, m) => n + (m.usage?.tokens ?? 0), 0);
console.log(JSON.stringify({ looks: id, tokens, perLook: Math.round(tokens / id) }));
console.log(JSON.stringify({ failures }));
setTimeout(() => process.exit(failures ? 1 : 0), 100);
