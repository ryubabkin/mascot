// Restarts and the local server. Usage (from bridge/): node test/test-reliability.mjs [offline|cloud]
// The local server is a stand-in: this test never starts or stops the real one.
import "./isolate.mjs";
import { listen } from "./loopback.mjs";
import { createServer } from "node:http";
import { chmodSync, existsSync, mkdtempSync, readFileSync, rmSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createBridge } from "../bridge.mjs";
import { query } from "./cloud-usage.mjs";

const mode = process.argv[2] ?? "offline";
const dir = mkdtempSync(join(tmpdir(), "ca-rel-"));
let failures = 0;
const check = (name, pass, extra) => { if (!pass) failures++; console.log(JSON.stringify({ test: name, pass: Boolean(pass), ...extra })); };
const wait = ms => new Promise(r => setTimeout(r, ms));

// A pretend model server that "runs" while the flag file exists, and a pretend serverctl.
const flag = join(dir, "running"), log = join(dir, "calls"), ctl = join(dir, "serverctl");
writeFileSync(ctl, `#!/bin/sh\necho "$1" >> "${log}"\n[ "$1" = start ] && touch "${flag}"\n[ "$1" = stop ] && rm -f "${flag}"\nexit 0\n`);
chmodSync(ctl, 0o755);
const server = createServer((q, r) => { r.statusCode = existsSync(flag) ? 200 : 503; r.end("{}"); });
if (await listen(server, check)) {
  const fake = { localUrl: `http://127.0.0.1:${server.address().port}`, serverctl: ctl };
  const calls = () => existsSync(log) ? readFileSync(log, "utf8").trim().split("\n") : [];

  let seen = [];
  let bridge = createBridge(m => seen.push(m), fake);
  await bridge({ type: "engine", engine: "local" });
  // Inspect the actual readiness event, even when macOS delays the first
  // launch of the temporary serverctl. Missing readiness must still fail.
  const deadline = performance.now() + 5000;
  while (!seen.some(m => m.type === "server" && m.state === "ready") && performance.now() < deadline) await wait(25);
  check("local chosen with the server down: it is started", calls().join() === "start" && seen.some(m => m.type === "server" && m.state === "ready"));
  await bridge({ type: "engine", engine: "cloud" }); await wait(500);
  check("back to cloud: the server this app started is stopped", calls().join() === "start,stop" && !existsSync(flag));
  writeFileSync(flag, ""); rmSync(log);
  bridge = createBridge(m => seen.push(m), fake);
  await bridge({ type: "engine", engine: "local" }); await wait(800);
  await bridge({ type: "engine", engine: "cloud" }); await wait(500);
  check("a server that was already running is left alone", calls().length === 0 && existsSync(flag));
  rmSync(flag); writeFileSync(ctl, "#!/bin/sh\nexit 1\n");
  seen = []; bridge = createBridge(m => seen.push(m), fake);
  await bridge({ type: "engine", engine: "local" }); await bridge({ type: "user", text: "hello" }); await wait(500);
  check("a server that won't start: the reason once, the request answered, nothing sent to a model", seen.filter(m => m.type === "error" && m.aside).length === 1 && seen.filter(m => m.type === "error" && !m.aside).length === 1 && !seen.some(m => m.type === "ready"));

  server.close();
}

if (mode === "cloud") {
  const stateFile = join(dir, "state.json");
  async function turn(options, text) {
    const events = []; let done;
    const handle = createBridge(m => { events.push(m); if (m.type === "permission") handle({ type: "permission", id: m.id, allow: false }); if (m.type === "done" || m.type === "error") done?.(); },
      { query, workdir: dir, vault: dir, ...options });
    await new Promise(r => { done = r; handle({ type: "user", text }); setTimeout(r, 300000); });
    await wait(1500);
    return { events, reply: events.filter(e => e.type === "delta").map(e => e.text).join("") };
  }
  await turn({ stateFile }, "For this conversation the code word is marmalade-7. Reply with just: noted. Don't use any tool.");
  const saved = JSON.parse(readFileSync(stateFile, "utf8"));
  check("state: only engine, session id, memory generation, Builder migration and privacy flags, readable by the user alone",
    Object.keys(saved).sort().join() === "builderSeparated,doorGiven,engine,generation,notesClosed,private,resumeId" && saved.builderSeparated === true && saved.generation === ""
    && typeof saved.private === "boolean" && (statSync(stateFile).mode & 0o077) === 0, Object.keys(saved));
  const ask = "What is the code word? Reply with it only, without tools. If you don't know, reply: unknown.";
  const again = await turn({ stateFile }, ask);
  check("after a restart the conversation continues", /marmalade-7/i.test(again.reply) && again.events.some(e => e.type === "resumed"), { reply: again.reply.slice(0, 60) });
  // One saved by an older build (with a time and its instructions' mark) days ago: it goes on all the same.
  const kept = JSON.parse(readFileSync(stateFile, "utf8"));
  writeFileSync(stateFile, JSON.stringify({ ...kept, lastUsed: Date.now() - 3 * 86400000, instructions: "older instructions" }));
  const old = await turn({ stateFile }, ask);
  check("a restart days later, after an update, still continues", /marmalade-7/i.test(old.reply) && old.events.some(e => e.type === "resumed"), { reply: old.reply.slice(0, 60) });
  writeFileSync(stateFile, JSON.stringify({ engine: "cloud", resumeId: "00000000-0000-4000-8000-000000000000" }));
  const broken = await turn({ stateFile }, "Reply with exactly: ok");
  const next = await turn({ stateFile }, "Reply with exactly: ok");
  check("a lost saved conversation says once that the thread is lost and doesn't block later requests", broken.events.filter(e => e.type === "fresh").length === 1 && !next.events.some(e => e.type === "fresh") && /ok/i.test(next.reply),
    { first: broken.events.find(e => e.type === "error" || e.type === "done")?.message?.slice(0, 90), second: next.reply.slice(0, 40), gesture: next.events.some(e=>Boolean(e.nonverbal)), completed: next.events.some(e=>e.type==="done" && e.ok) });
  // Replay a pre-deletion state file as if the helper stopped before its final save.
  const userFolder = mkdtempSync(join(dir, "memory-"));
  const note = "The code word is marmalade-7.";
  const state = join(userFolder, "state.json");
  writeFileSync(join(userFolder, "notes.md"), note + "\n");
  writeFileSync(state, JSON.stringify(saved));
  const replies = [];
  const remove = createBridge(m => replies.push(m), { query, userFolder, workdir: dir, vault: dir, stateFile: state });
  await remove({ type: "memory_delete", line: note });
  writeFileSync(state, JSON.stringify(saved));
  const afterDelete = await turn({ stateFile: state, userFolder }, ask);
  check("deleting a personal note prevents recall even after restoring an old session pointer",
    replies.some(m => m.type === "memory_deleted" && m.ok) && !afterDelete.events.some(m => m.type === "resumed")
    && /unknown/i.test(afterDelete.reply) && !/marmalade/i.test(afterDelete.reply));
}
rmSync(dir, { recursive: true, force: true });
console.log(JSON.stringify({ failures }));
setTimeout(() => process.exit(failures ? 1 : 0), 300);
