// Live check: do hooks run in a session started the way the conversation starts one? It uses cloud
// Claude (one short Haiku request) and a hook of its own that only touches a file in a temporary folder;
// the user's own settings and hooks are not read or changed. Usage: node test/test-hooks.mjs
// Two sessions, both with settingSources [] as in bridge.mjs:
//   1. the hook given in the session's own settings (what policy() copies from ~/.claude/settings.json);
//   2. no hooks given (what start() leaves for the default profile, which deletes them as "already loaded").
import "./isolate.mjs";
import { existsSync, mkdtempSync, rmSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { join } from "node:path";
import { query } from "@anthropic-ai/claude-agent-sdk";
import { findProgram } from "../config.mjs";

const dir = mkdtempSync(join(tmpdir(), "ca-hooks-")), marker = join(dir, "hook-ran");
process.on("exit", () => rmSync(dir, { recursive: true, force: true }));
const claude = findProgram("claude") ?? "claude";
const env = Object.fromEntries(["HOME", "USER", "LOGNAME", "SHELL", "LANG", "TMPDIR", "PATH"].filter(k => process.env[k]).map(k => [k, process.env[k]]));
let failures = 0;
const check = (name, pass, extra = {}) => { if (!pass) failures++; console.log(JSON.stringify({ test: name, pass: Boolean(pass), ...extra })); };

async function session(hooks) {
  rmSync(marker, { force: true });
  const settings = { permissions: { allow: ["Bash(echo hello)"] }, ...(hooks ? { hooks } : {}) };
  const q = query({ prompt: "Run exactly this shell command with the Bash tool, then reply OK: echo hello", options: {
    env, cwd: dir, model: "claude-haiku-5-5", tools: ["Bash"], settingSources: [], settings, permissionMode: "default", maxTurns: 3,
    pathToClaudeCodeExecutable: claude, persistSession: false, canUseTool: async (name, input) => ({ behavior: "allow", updatedInput: input }) } });
  let ranBash = false;
  for await (const m of q) if (m.type === "assistant") for (const b of m.message.content) if (b.type === "tool_use" && b.name === "Bash") ranBash = true;
  return { ranBash, hookRan: existsSync(marker) };
}

const hook = { PreToolUse: [{ matcher: "Bash", hooks: [{ type: "command", command: `touch '${marker}'` }] }] };
const given = await session(hook);
check("a hook given in the session's own settings runs", given.ranBash && given.hookRan, given);
const none = await session(null);
check("with no hooks given, none run (settingSources [] reads no settings file)", none.ranBash && !none.hookRan, none);
console.log(JSON.stringify({ failures }));
process.exit(failures ? 1 : 0);
