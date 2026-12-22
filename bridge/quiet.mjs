// A session with no tools: the scene writer and its critic, the line that words what the app says, the look
// at the screen. Each sees only what it is handed and can touch nothing, so they all start from the same
// options, kept here in one place: no settings, no tools, no connectors, no plugins, no file of the session,
// and every tool call refused.
import { homedir } from "node:os";

export function quietOptions({ cleanEnv, claude, model, system, ...more }) {
  const env = cleanEnv();
  delete env.CLAUDE_CONFIG_DIR;      // the default profile: these are cloud sessions
  return { env, model, systemPrompt: system, settingSources: [], tools: [], mcpServers: {}, plugins: [], strictMcpConfig: true,
    persistSession: false, cwd: homedir(), pathToClaudeCodeExecutable: claude,
    canUseTool: async () => ({ behavior: "deny", message: "No tools here." }), ...more };
}

// Its answer, once: the text of the result, or an error.
export async function readAnswer(q, spend) {
  for await (const m of q) {
    if (m.type !== "result") continue;
    spend?.(m.usage);
    if (m.subtype !== "success" || m.is_error) throw new Error(String(m.result ?? m.subtype).slice(0, 200));
    return String(m.result ?? "");
  }
  throw new Error("no answer");
}
// One question to a session of its own, given up after `patience`. opened(q) gets the session as it starts.
export async function askOnce({ query, prompt, patience, spend, opened, ...options }) {
  const abort = new AbortController(), timer = setTimeout(() => abort.abort(), patience);
  try {
    const q = query({ prompt, options: quietOptions({ ...options, abortController: abort }) });
    opened?.(q);
    return await readAnswer(q, spend);
  } finally { clearTimeout(timer); }
}
