// The hand-over: "let's continue this in Claude Code". The conversation writes a brief, the user
// picks on the card where it opens, and Claude Code starts in one of the builder's folders with the brief as
// its first message. Only the brief goes: Buddy's own session is not carried over,
// so nothing said in the conversation is kept by Claude Code beyond what the brief says.
// - Terminal: a script the app writes for this one hand-over opens Terminal in the folder and starts
//   `claude` with the brief. The brief waits in a file only until the script reads it; both remove
//   themselves then. Only the folder and file names are written into the script, quoted.
// - The Claude app: `claude --desktop` takes no first message, so one short headless turn starts the
//   session with the brief (no tools, the user's settings only, no project hooks or servers), and
//   `claude --resume <id> --desktop` opens it in the app.
import { spawn } from "node:child_process";
import { randomUUID } from "node:crypto";
import { chmodSync, mkdirSync, readdirSync, rmSync, statSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { eraseSession } from "./builder.mjs";

export const handOverPlaces = ["terminal", "app"];
export const briefLongest = 6000;

// What Claude Code reads first: the brief, said to be one. It waits for the user in both places, so nothing in the
// brief (which may carry words from a page the conversation read) is acted on before the user has looked.
export const firstMessage = brief => `This work is handed over from my desktop assistant (Buddy); its brief follows. Reply in a line or two with what you understood, then wait for me: don't start yet.\n\n${brief}`;

// A path as one shell word: in single quotes, each quote inside closed and opened again.
export const shellWord = s => `'${String(s).replace(/'/g, `'\\''`)}'`;

export function terminalScript({ claude, folder, briefFile }) {
  return [
    "#!/bin/sh",
    "# Written by Buddy for one hand-over to Claude Code. It removes itself and the brief once read.",
    `brief=$(cat -- ${shellWord(briefFile)}); rm -f -- ${shellWord(briefFile)} "$0"`,
    `cd -- ${shellWord(folder)} || exit 1`,
    `exec ${shellWord(claude)} "$brief"`,
    "",
  ].join("\n");
}

// The env of Claude Code started for the user: their default profile, none of the assistant's own settings.
function userEnv() {
  const env = Object.fromEntries(Object.entries(process.env).filter(([k]) => !k.startsWith("CA_") && k !== "CLAUDE_CONFIG_DIR"));
  return env;
}
// A hand-over to Terminal that never ran (Terminal closed, the script never started) leaves its brief: gone after a while.
export function sweepHandOvers(dir, olderThanMs = 10 * 60000, now = Date.now()) {
  let names = []; try { names = readdirSync(dir); } catch { return; }
  for (const n of names) {
    const p = join(dir, n);
    try { if (now - statSync(p).mtimeMs >= olderThanMs) rmSync(p, { force: true }); } catch { /* gone meanwhile */ }
  }
}

// run(file, args, {cwd, env, timeout}) -> Promise<{code, out}>; open(path) opens a script in Terminal.
const runIt = (file, args, { cwd, env, timeout = 120000 }) => new Promise((done, fail) => {
  const p = spawn(file, args, { cwd, env, stdio: ["ignore", "pipe", "pipe"] });
  let out = "", err = "";
  const timer = setTimeout(() => { p.kill(); fail(new Error("Claude Code took too long to start")); }, timeout);
  p.stdout.on("data", d => { out += d; }); p.stderr.on("data", d => { err += d; });
  p.on("error", e => { clearTimeout(timer); fail(e); });
  p.on("close", code => { clearTimeout(timer); done({ code, out, err }); });
});
const openInTerminal = path => runIt("/usr/bin/open", ["-a", "Terminal", path], { cwd: "/", env: process.env, timeout: 15000 });

export async function handOver({ where, folder, brief, claude, dir, run = runIt, open = openInTerminal, sessions = join(homedir(), ".claude", "projects") }) {
  if (!handOverPlaces.includes(where)) throw new Error("Choose on the card where it opens: Terminal or the Claude app.");
  const text = String(brief ?? "").trim();
  if (!text || text.length > briefLongest) throw new Error(`Write the brief in a few short paragraphs (at most ${briefLongest} characters).`);
  const id = randomUUID();
  if (where === "terminal") {
    mkdirSync(dir, { recursive: true, mode: 0o700 }); chmodSync(dir, 0o700);
    sweepHandOvers(dir);
    const briefFile = join(dir, `${id}.txt`), script = join(dir, `${id}.command`);
    const drop = () => { for (const f of [briefFile, script]) rmSync(f, { force: true }); };
    writeFileSync(briefFile, firstMessage(text), { mode: 0o600 });
    writeFileSync(script, terminalScript({ claude, folder, briefFile }), { mode: 0o700 });
    let r;
    try { r = await open(script); } catch (e) { drop(); throw e; }
    if (r.code !== 0) { drop(); throw new Error(`Terminal didn't open: ${String(r.err).trim().slice(0, 200)}`); }
    return "terminal";
  }
  // The planting turn is marked as the assistant's own (the companion's hook leaves it out); the session it opens isn't.
  const env = userEnv(), planting = { ...env, CA_ASSISTANT: "1" };
  // A session that was planted but not opened is erased, brief and all.
  const fail = message => { eraseSession(sessions, id); return new Error(message); };
  const planted = await run(claude, ["-p", "--session-id", id, "--tools", "", "--setting-sources", "user", "--strict-mcp-config", firstMessage(text)], { cwd: folder, env: planting })
    .catch(e => { throw fail(`Claude Code didn't start: ${e.message}`); });
  if (planted.code !== 0) throw fail(`Claude Code didn't start: ${String(planted.err || planted.out).trim().slice(0, 200)}`);
  // --desktop wants a terminal of its own: `script` gives it one, its output thrown away.
  const opened = await run("/usr/bin/script", ["-q", "/dev/null", claude, "--resume", id, "--desktop"], { cwd: folder, env, timeout: 30000 })
    .catch(e => { throw fail(`The Claude app didn't open it: ${e.message}`); });
  if (opened.code !== 0) throw fail(`The Claude app didn't open it: ${String(opened.err || opened.out).replace(/\x1b\[[0-9;?]*[a-zA-Z]/g, "").trim().slice(0, 200)}`);
  return "app";
}
