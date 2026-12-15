// Connectors: the MCP servers set up in Claude Code and the claude.ai account's own. Each of their
// tools asks before it runs. The app may free single read-only tools, and may switch a connector off.

// How Claude Code names a server inside a tool name: mcp__<this>__<tool>.
export const serverKey = name => String(name).replace(/[^A-Za-z0-9_-]/g, "_");

// Not the assistant's own tools: what the app can list, with which tools only read. "Only reads" is
// the connector's own claim about its tool.
export function connectorList(status) {
  return (Array.isArray(status) ? status : []).filter(s => s.name !== "mac").slice(0, 30).map(s => ({
    name: String(s.name).slice(0, 60), key: serverKey(s.name), status: String(s.status),
    account: s.scope === "claudeai",
    tools: (s.tools?.length ?? 0),
    readOnly: (s.tools ?? []).filter(t => (t.annotations?.readOnly ?? t.annotations?.readOnlyHint) === true && !(t.annotations?.destructive ?? t.annotations?.destructiveHint))
      .map(t => `mcp__${serverKey(s.name)}__${t.name}`).slice(0, 100),
  }));
}

// Switched off: its tools are refused. Only well-formed keys, and never the assistant's own server.
export const offRules = off => (Array.isArray(off) ? off : []).filter(k => typeof k === "string" && /^[A-Za-z0-9_-]{1,60}$/.test(k) && k !== "mac").map(k => `mcp__${k}`);
