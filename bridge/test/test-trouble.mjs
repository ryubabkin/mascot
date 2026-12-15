// A broken Claude Code settings file: the conversation still runs on the assistant's
// own rules, and it is told once, with the next request, to say so to the user.
// Usage (from bridge/): node test/test-trouble.mjs
import "./isolate.mjs";
import { mkdtempSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";

const dir = mkdtempSync(join(tmpdir(), "ca-trouble-")), broken = join(dir, "settings.json");
writeFileSync(broken, '{ "env": { "SOME_TOKEN": "s3cret-value" } ');      // broken, and holding what must never be sent
process.env.CA_CLAUDE_SETTINGS = broken;      // read when the helper loads: never the user's own file
const { createBridge, policy } = await import("../bridge.mjs");

let failures = 0;
const check = (name, pass, extra = {}) => { if (!pass) failures++; console.log(JSON.stringify({ test: name, pass: Boolean(pass), ...(pass ? {} : extra) })); };
const wait = ms => new Promise(r => setTimeout(r, ms));

const asked = [], got = [];
const q = ({ prompt: input }) => {
  const results = []; let finish;
  (async () => { for await (const m of input) { asked.push(String(m.message.content)); results.push({ type: "result", subtype: "success", is_error: false }); finish?.(); } })();
  return { async *[Symbol.asyncIterator]() { while (true) { while (results.length) yield results.shift(); await new Promise(r => (finish = r)); } },
    interrupt: () => Promise.resolve(), getContextUsage: () => Promise.reject(new Error("none")), close() {} };
};
const b = createBridge(m => got.push(m), { query: q, instructions: "test", connectorChecks: [] });
await b({ type: "user", text: "hello", turn: 1 }); await wait(150);
await b({ type: "user", text: "and again", turn: 2 }); await wait(150);
const told = asked.filter(a => a.includes("settings file") && a.includes("can't be read"));
check("a broken settings file doesn't stop the conversation: both requests are answered", got.filter(m => m.type === "done" && m.ok).length === 2 && !got.some(m => m.type === "error"), { got });
check("it is told once, with the first request, to say so", told.length === 1 && asked[0].includes("settings file") && !asked[1].includes("settings file"), { asked: asked.map(a => a.slice(0, 120)) });
check("the note says only what kind of trouble it is, never the file's text", told.length === 1 && !asked.some(a => a.includes("s3cret")) && told[0].includes("not valid JSON"), { told });
// Mended, then broken again: told again.
policy([], undefined, join(dir, "missing.json"));
await b({ type: "user", text: "third", turn: 3 }); await wait(150);
policy([], undefined, broken);
await b({ type: "user", text: "fourth", turn: 4 }); await wait(150);
check("mended and broken again, it is told again", !asked[2]?.includes("settings file") && asked[3]?.includes("settings file"), { asked: asked.slice(2).map(a => a.slice(0, 120)) });
process.exit(failures ? 1 : 0);
