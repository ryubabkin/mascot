// The security policy of the assistant's sessions: what they may read, write and run without a click. It guards
// places that hold credentials or private data (the notes folder's closed places, the user's own Read denies), the
// assistant's own folder and rules and everything that runs by itself later (Claude Code's folders, login items, Obsidian's
// settings), and keeps the sandbox on. policy() is the conversation's, builderPolicy() the
// builder's (its own copies writable, Claude Code's defaults otherwise); lean() leaves out what a coding agent loads.
import { readdirSync, readFileSync, realpathSync, statSync } from "node:fs";
import { join, resolve } from "node:path";
import { fileURLToPath } from "node:url";
import { preApproved, alwaysAsk } from "./mac-tools.mjs";
import { home, expand, loadConfig, userFolder } from "./config.mjs";

const here = p => fileURLToPath(new URL(p, import.meta.url));
const config = loadConfig();

function pathAliases(path) {
  const aliases = [resolve(expand(path))];
  try { aliases.push(realpathSync(aliases[0])); } catch { /* absent */ }
  return [...new Set(aliases)];
}

// The SDK owns session resume. Ordinary model tools do not need raw transcripts.
export function privateHistoryPaths(localDir, cloudDir = "~/.claude") {
  const cloud = pathAliases(cloudDir);
  const local = localDir ? pathAliases(localDir) : [];
  const shared = local.some(path => cloud.includes(path));
  const roots = shared ? [...cloud, ...local] : cloud;
  const archives = roots.flatMap(dir => ["projects", "history.jsonl"].flatMap(name => pathAliases(join(dir, name))));
  if (!shared) archives.push(...local);
  return [...new Set(archives)];
}

// Same policy for every engine, and the assistant's own: the sandbox always on, confined Bash approved by default,
// and blocks on places that hold credentials or private data and on the notes folder's closed places.
// The user's Claude Code rules, sandbox settings and hooks (~/.claude/settings.json) are always added on top
// when the file exists (the same security policy as their Claude Code,
// with no switch); nothing depends on that file. Read fresh for each session.
// The whole notes folder is open except these places. Each is also closed inside copies of its top folder
// (a sync conflict's "Money 1" holds the same material as "Money").
export function closedFolders(vault = config.vault) {
  let tops = [];
  try { tops = readdirSync(expand(vault), { withFileTypes: true }).filter(d => d.isDirectory()).map(d => d.name); }
  catch { /* no vault: the configured paths still apply */ }
  return [...new Set(config.blockedInVault.flatMap(entry => {
    const [base, ...rest] = entry.split("/");
    const copies = tops.filter(t => t.toLowerCase().startsWith(base.toLowerCase()) && !/[a-z]/i.test(t.charAt(base.length)));
    return [base, ...copies].map(top => `${vault}/${[top, ...rest].join("/")}`);
  }))];
}

// The assistant's own folder and the rules it runs under, and everything that runs by itself later:
// Claude Code's folders (settings, hooks and the scripts they call, skills, plugins, instructions),
// login items, and Obsidian's plugins and settings. The conversation may read them, never change them:
// otherwise one click could loosen its own limits or plant code that runs outside the sandbox.
// This app's data folder (a test's own, and the real one): closed.
const dataFolders = [...new Set([userFolder, `${home}/Library/Application Support/Buddy`])];
// Installed by build.sh, the helper runs from a copy; SOURCE names the project folder it came from.
const source = (() => { try { return readFileSync(here("../SOURCE"), "utf8").trim() || null } catch { return null } })();
// Claude Code's folders: the default, every profile beside it (~/.claude-<name>, ~/.claude.json) and the engines' own.
// Read once at start: a profile made later is covered from the next start. A linked one is covered where it points too.
const claudeFolders = (() => {
  let beside = [];
  try { beside = readdirSync(home).filter(n => n.startsWith(".claude")).map(n => `${home}/${n}`); } catch { /* none */ }
  const named = [`${home}/.claude`, ...beside, ...[config.cloud?.configDir, config.local?.configDir].filter(Boolean).map(d => resolve(expand(d)))];
  return [...new Set(named.flatMap(p => { try { return [p, realpathSync(p)]; } catch { return [p]; } }))];
})();
const claudeDirs = claudeFolders.filter(p => { try { return statSync(p).isDirectory(); } catch { return false; } });
export const ownRules = [fileURLToPath(new URL("..", import.meta.url)).replace(/\/$/, ""), ...(source ? [source] : []), ...claudeFolders,
  `${home}/Library/LaunchAgents`, ...dataFolders, `${expand(config.vault)}/.obsidian`, `${expand(config.vault)}/.claude`];

// For the builder: the same, but in the app's data folder only its copies are writable. Every other
// entry there (the companion's script, which all Claude Code sessions run, the state, the models) stays closed.
export function builderRules(copies) {
  const inData = dataFolders.flatMap(d => { try { return readdirSync(d).map(n => `${d}/${n}`); } catch { return []; } });     // not made yet
  const fixed = dataFolders.flatMap(d => ["companion.sh", "companion", "state.json", "timers.json", "watches.json", "moves.json", "poses.json", "settings-before-companion.json", "whisper", "characters", "character-overrides", "made-worn",
    "config.json", "instructions.md", "notes.md", "scripts", "art-style.md", "sketchbook", "films", "builder-task.json", "builder-task.json.parallel", "handover"].map(n => `${d}/${n}`));
  return [...ownRules.filter(f => !dataFolders.includes(f)), ...new Set([...fixed, ...inData])].filter(f => f !== copies && !copies.startsWith(f + "/"));
}

// Plain paths the user closed in their Claude Code settings (Read deny rules and the sandbox's denyRead),
// so the assistant's own tools, which run outside Claude Code, respect them too. Rules with wildcards
// in the middle can't be turned into a path and are left to Claude Code.
// The user's own Claude Code settings. A test names a file of its own (CA_CLAUDE_SETTINGS, set by check.sh),
// so that it never reads the real one and gives the same result on every Mac.
export const claudeSettings = process.env.CA_CLAUDE_SETTINGS || `${home}/.claude/settings.json`;
export function userClosed(settingsFile = claudeSettings) {
  let mine;
  try { mine = JSON.parse(readFileSync(settingsFile, "utf8")); } catch { return []; }
  const fromRules = (mine.permissions?.deny ?? []).map(r => /^Read\((.+)\)$/.exec(String(r))?.[1]).filter(Boolean)
    .map(p => p.replace(/\/\*\*?$/, "")).map(p => p.startsWith("//") ? p.slice(1) : p.startsWith("~/") ? p : null);
  const fromSandbox = (mine.sandbox?.filesystem?.denyRead ?? []).map(String).map(p => p.replace(/\/\*\*?$/, ""));
  return [...new Set([...fromRules, ...fromSandbox])].filter(p => p && !/[*?[{]/.test(p) && (p.startsWith("/") || p.startsWith("~/")) && p !== "/" && p !== "~/");
}

// For the builder: the same blocks, with Claude Code's own defaults (the
// assistant is a UI to Claude Code and inherits its defaults). A command that runs inside the sandbox goes without a
// click unless the user's settings say otherwise (autoAllowBashIfSandboxed, true by default), and the user's own allow
// rules allow, as in their terminal (one may allow a command outside the sandbox too, as there). A project whose own
// settings allow anything is refused (builder.mjs). Otherwise a run outside the sandbox asks each time (builder.mjs).
// Borders kept in code: the copy's git link, its Claude Code files and the repository's own git folder (config, hooks)
// can't be written from the sandbox, or a command could plant something that runs later outside it without a click.
export const freeTools = ["WebSearch"];

export function builderPolicy(copies, extraBlocked = [], settingsFile = claudeSettings, copy = null) {
  const settings = policy(extraBlocked, builderRules(copies), settingsFile);
  const gitBits = copy ? [...new Set([join(copy.root, ".git"), join(copy.root, ".claude"), copy.cwd && join(copy.cwd, ".claude"), join(copy.root, ".mcp.json"), join(copy.source, ".git"), copy.gitDir].filter(Boolean))] : [];
  settings.sandbox.filesystem.denyWrite = [...settings.sandbox.filesystem.denyWrite, ...gitBits];
  // The user's excluded commands would run outside the sandbox with no "outside the sandbox" card: here none are.
  settings.sandbox.excludedCommands = [];
  let mine = {};
  try { mine = JSON.parse(readFileSync(settingsFile, "utf8")); } catch { /* policy() reports it */ }
  const theirs = (mine.permissions?.allow ?? []).filter(r => typeof r === "string");
  // Its own allowances are not the conversation's; it reads no private notes, so its searches stay free.
  settings.permissions.allow = [...new Set([...theirs.filter(r => !preApproved.includes(r)), "WebSearch"])];
  settings.permissions.ask = settings.permissions.ask.filter(r => !theirs.includes(r) || (mine.permissions?.ask ?? []).includes(r));
  return settings;
}

// What was wrong with the user's Claude Code settings file at the last policy(), or null: the conversation is told
// once, so the user hears it (troubleNote).
export let settingsTrouble = null;
// A native file operation cannot delegate glob matching to the SDK. Close the
// whole enclosing directory for patterns, and fail closed for unknown scopes.
export function archiveBlocks(settings, editing = false) {
  const box = settings.sandbox.filesystem;
  const paths = [...box.denyRead, ...(editing ? box.denyWrite : [])];
  for (const rule of settings.permissions.deny) {
    const m = /^(Read|Edit|Write)(?:\((.*)\))?$/.exec(rule);
    if (!m || (m[1] !== "Read" && !editing)) continue;
    const pattern = m[2] || "";
    if (config.secretPatterns.includes(pattern)) continue; // all dotfiles excluded by the app
    paths.push(pattern.startsWith("//") ? pattern.slice(1) : pattern.startsWith("~/") ? pattern : "/");
  }
  return [...new Set(paths.map(p => {
    if (typeof p !== "string" || !/^(?:~)?\//.test(p)) return "/";
    const part = p.split(/[*?[{]/)[0];
    return expand(part === p ? p : part.slice(0, part.lastIndexOf("/") + 1) || "/");
  }))];
}

export function policy(extraBlocked = [], unwritable = ownRules, settingsFile = claudeSettings) {
  let mine = {};
  settingsTrouble = null;
  try { mine = JSON.parse(readFileSync(settingsFile, "utf8")); }
  // Missing: there are no rules of the user's to add. Broken: it goes on with its own rules only and says so once,
  // rather than nothing running until the file is fixed.
  // Its kind only: a parse error quotes the file, which may hold secrets.
  catch (e) { if (e.code !== "ENOENT") settingsTrouble = e instanceof SyntaxError ? "it is not valid JSON" : "it can't be opened"; }
  const closed = [...closedFolders(), ...config.secretPaths, ...extraBlocked], blocked = closed.map(expand);
  const p = mine.permissions ?? {}, box = mine.sandbox ?? {}, fs = box.filesystem ?? {};
  // The user's allow rules were made for a terminal, where they sit and watch. Here every one of them
  // asks, whatever the tool: a shell command, an edit, a web page, a connector. Claude Code may load
  // them with the profile anyway, and an "ask" rule wins over an "allow" one. Only the assistant's own
  // pre-approved tools are allowed outright. Nothing else of their permissions comes along: not the
  // default mode (it could switch asking off altogether) and not their extra folders.
  // Web search runs without a click, as in Claude Code (docs/decisions.md): an allow rule here, so it never reaches
  // the app; the user's own ask or deny rule for it still wins.
  const theirs = (p.allow ?? []).filter(r => typeof r === "string" && !preApproved.includes(r) && !freeTools.includes(r));
  return {
    permissions: { defaultMode: "default", allow: [...preApproved, ...freeTools],
      // The tools that always ask are ask rules too, so no allow rule from any source can win.
      ask: [...(p.ask ?? []), ...theirs, ...alwaysAsk], deny: [...(p.deny ?? []),
      // In permission rules "~/x" is under home and "//x" is absolute; a single "/" means something else.
      // Each entry may be a file or a folder. The patterns are permission rules only.
      ...[...closed.flatMap(f => [f, `${f}/**`]), ...config.secretPatterns]
        .map(f => f.startsWith("/") ? `/${f}` : f).flatMap(f => [`Read(${f})`, `Edit(${f})`]),
      ...unwritable.flatMap(f => [f, `${f}/**`]).map(f => `Edit(/${f})`)] },
    sandbox: { ...box,
      // Only the SDK knows whether the command actually runs inside its sandbox.
      // Never infer confinement in canUseTool from a flag the model can omit.
      enabled: true, failIfUnavailable: true, autoAllowBashIfSandboxed: box.autoAllowBashIfSandboxed !== false,
      filesystem: { ...fs, denyRead: [...(fs.denyRead ?? []), ...blocked], denyWrite: [...(fs.denyWrite ?? []), ...blocked, ...unwritable] } },
    hooks: mine.hooks ?? {},
  };
}

// The conversation is an assistant, not a coding agent. It runs on
// what is in this repository: its instructions (assistant/prompts/CONVERSATION.md), its tools (bridge/) and its
// skills (the plugins in config.json). It doesn't load the user's global instructions for coding
// agents, Claude Code's own memory, the user's plugins (skills and their hooks), or Claude Code's
// skills for coding and for tools it doesn't have. Coding goes to the builder, which keeps all of them.
// The security policy is unaffected: it is passed whole.
// Measured: about 41,000 tokens per new conversation before, 34,000 after; then, with
// the built-in tools and skills cut to what an assistant uses (builtInTools, ownSkills in bridge.mjs): about 24,000.
export function lean() {
  let enabled = {};
  try { enabled = JSON.parse(readFileSync(claudeSettings, "utf8")).enabledPlugins ?? {}; } catch { /* policy() reports it */ }
  return {
    claudeMdExcludes: [...claudeDirs.flatMap(d => [`${d}/CLAUDE.md`, `${d}/AGENTS.md`, `${d}/rules/**`]), `${home}/CLAUDE.md`, `${home}/CLAUDE.local.md`],
    autoMemoryEnabled: false,
    enabledPlugins: Object.fromEntries(Object.keys(enabled).map(id => [id, false])),
  };
}
