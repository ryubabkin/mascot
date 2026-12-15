// The Claude Code companion: hooks that let the mascot say when another Claude Code session waits
// for the user or finishes. Run by the app when the user clicks Install or Remove in Settings:
//   node companion.mjs status|install|remove
// The hook keeps only the kind of event, the session's id and its folder's name. No message, prompt
// or transcript is read or kept. The assistant's own sessions are left out (CA_ASSISTANT).
import { chmodSync, copyFileSync, existsSync, mkdirSync, readFileSync, realpathSync, renameSync, rmSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { dirname, join } from "node:path";
import { fileURLToPath } from "node:url";

export const marker = "Application Support/Buddy/companion.sh";      // the full place: ~/Buddy is the notes folder
// settings.json may be shared with other computers, so the command does nothing where the script is absent.
const where = '"$HOME/Library/Application Support/Buddy/companion.sh"';
export const command = `if [ -f ${where} ]; then sh ${where}; fi`;

export const script = `#!/bin/sh
# Written by Buddy for its Claude Code companion. Safe to delete.
[ -n "$CA_ASSISTANT" ] && exit 0
dir="\${CA_COMPANION_DIR:-$HOME/Library/Application Support/Buddy/companion}"
[ -d "$dir" ] || exit 0
umask 077
tmp="$dir/.$$.tmp"
if /usr/bin/jq -c --arg app "\${__CFBundleIdentifier:-}" '{event: .hook_event_name, session: .session_id, kind: (.notification_type // ""), project: ((.cwd // "") | split("/") | last // ""), background: ((.background_tasks // []) | length), app: $app}' > "$tmp" 2>/dev/null
then mv "$tmp" "$dir/$(date +%s)-$$.json"
else rm -f "$tmp"
fi
exit 0
`;

export const events = {
  UserPromptSubmit: null, Stop: null,
  Notification: "permission_prompt|elicitation_dialog|agent_completed",
};

const entry = matcher => ({ ...(matcher ? { matcher } : {}), hooks: [{ type: "command", command, async: true, timeout: 10 }] });
const ours = group => group?.hooks?.some(h => String(h.command ?? "").includes(marker));

// The settings with our hooks taken out, everything else as it was.
export function without(settings) {
  if (!settings.hooks) return settings;
  const hooks = {};
  for (const [event, groups] of Object.entries(settings.hooks)) {
    const kept = !Array.isArray(groups) ? groups : groups.map(g => ours(g) ? { ...g, hooks: g.hooks.filter(h => !String(h.command ?? "").includes(marker)) } : g).filter(g => g.hooks?.length !== 0);
    if (!Array.isArray(kept) || kept.length) hooks[event] = kept;
  }
  const out = { ...settings, hooks };
  if (!Object.keys(hooks).length) delete out.hooks;
  return out;
}

export function withHooks(settings) {
  const clean = without(settings), hooks = { ...(clean.hooks ?? {}) };
  for (const [event, matcher] of Object.entries(events)) hooks[event] = [...(hooks[event] ?? []), entry(matcher)];
  return { ...clean, hooks };
}

export function paths(home = homedir()) {
  const support = join(home, "Library/Application Support/Buddy");
  return { settings: join(home, ".claude/settings.json"), script: join(support, "companion.sh"), events: join(support, "companion") };
}

export function installed(p = paths()) {
  try {
    const hooks = JSON.parse(readFileSync(p.settings, "utf8")).hooks ?? {};
    return Object.keys(events).every(e => hooks[e]?.some(ours)) && existsSync(p.script);
  } catch { return false; }
}

// The file may be a link into a synced folder: the real one is rewritten, and a copy of it as it was
// is kept beside the app's data. A file that can't be read as JSON is left alone.
function rewrite(p, change) {
  let target = p.settings, text = "{}\n";
  if (existsSync(target)) { target = realpathSync(target); text = readFileSync(target, "utf8"); }
  const settings = JSON.parse(text);
  const out = JSON.stringify(change(settings), null, 2) + (text.endsWith("\n") ? "\n" : "");
  mkdirSync(dirname(p.script), { recursive: true });
  if (existsSync(target)) copyFileSync(target, join(dirname(p.script), "settings-before-companion.json"));
  mkdirSync(dirname(target), { recursive: true });
  writeFileSync(`${target}.tmp`, out, { mode: 0o600 });
  renameSync(`${target}.tmp`, target);
}

export function install(p = paths()) {
  mkdirSync(p.events, { recursive: true, mode: 0o700 });
  writeFileSync(p.script, script); chmodSync(p.script, 0o700);
  rewrite(p, withHooks);
}

export function remove(p = paths()) {
  rewrite(p, without);
  rmSync(p.script, { force: true });
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  const what = process.argv[2] ?? "status";
  try {
    if (what === "install") install(); else if (what === "remove") remove();
    process.stdout.write(JSON.stringify({ installed: installed() }) + "\n");
  } catch (e) {
    process.stdout.write(JSON.stringify({ installed: installed(), error: e.message }) + "\n");
    process.exit(1);
  }
}
