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
