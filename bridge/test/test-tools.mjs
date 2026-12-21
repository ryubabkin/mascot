// The assistant's own tools. Usage (from bridge/): node test/test-tools.mjs [cloud|local|offline]
// Uses made-up calendar data and dummy files: nothing real is read into the model, and nothing is created.
import "./isolate.mjs";
import { mkdtempSync, mkdirSync, writeFileSync, rmSync, symlinkSync, chmodSync } from "node:fs";
import { homedir, tmpdir } from "node:os";
import { join } from "node:path";
import { readFileSync, existsSync } from "node:fs";
import { createBridge, closedFolders, policy, userClosed, builtInTools } from "../bridge.mjs";
import { parseBoard } from "../board-tools.mjs";
import { query } from "./cloud-usage.mjs";
import { freeTools } from "../policy.mjs";
import * as bridgeModule from "../bridge.mjs";
import { loadConfig, mergeConfig, isVault, dailyFolder, setupNote } from "../config.mjs";
import { isClosed, spotlight, findApp, vaultSearch, preApproved, alwaysAsk, makeCard, createMacTools, planText, toolGroups as allGroups } from "../mac-tools.mjs";
import { lookUp, allowedPicture, isRaster, makeView, searchURL } from "../web-tools.mjs";
import { frontmatter, takeNote, remember, saveDocument, searchVault, ownWrite, trashOwn } from "../vault-tools.mjs";
import { readNotes } from "../config.mjs";

const engine = process.argv[2] ?? "cloud";
let failures = 0;
const check = (name, pass, extra = {}) => { if (!pass) failures++; console.log(JSON.stringify({ test: name, pass: Boolean(pass), ...extra })); };

// 1. Closed places, without any model.
const base = mkdtempSync(join(tmpdir(), "ca-tools-")), closedDir = join(base, "Closed");
mkdirSync(closedDir); writeFileSync(join(closedDir, "inside.txt"), "x"); writeFileSync(join(base, "open.txt"), "x");
symlinkSync(closedDir, join(base, "shortcut-in"));
const closed = [closedDir, "~/.ssh"];
check("closed: file inside", isClosed(join(closedDir, "inside.txt"), closed));
check("closed: other letter case", isClosed(join(base, "closed", "INSIDE.txt"), closed));
check("closed: through a symlink", isClosed(join(base, "shortcut-in", "inside.txt"), closed));
check("closed: .env anywhere", isClosed(join(base, ".env"), closed) && isClosed(join(base, ".env.local"), closed));
check("closed: ~/.ssh", isClosed(join(homedir(), ".ssh", "config"), closed));
check("open: a neighbour with a similar name", !isClosed(closedDir + "-not", closed) && !isClosed(join(base, "open.txt"), closed));
import { archiveBlocks } from "../policy.mjs";
const blocks = archiveBlocks({ sandbox: {filesystem: {denyRead: []}}, permissions: {deny: ["Read(//tmp/closed/*.txt)"]} });
check("native archive keeps wildcard exclusions", blocks.some(p => p.startsWith("/tmp/closed")));
const attempt = args => spotlight(args, closed, async (_, request) => request).catch(() => null);
check("search refuses a closed folder", !await attempt({ query: "x", folder: closedDir }));
const scoped = await attempt({ query: "x", denied: [] });
check("archive has no implicit home or caller-controlled exclusions", !scoped.folder && scoped.denied.includes(closedDir));
check("search refuses an option as its text", !await attempt({ query: "-live" }));
rmSync(base, { recursive: true, force: true });
const fake = mkdtempSync(join(tmpdir(), "ca-apps-"));
for (const a of ["Obsidian.app", "Google Chrome.app", "Alpha Tool.app", "Beta Tool.app"]) mkdirSync(join(fake, a));
const finds = n => { try { return findApp(n, [fake]).name; } catch { return null; } };
check("app: by name, any case, with or without .app", finds("obsidian") === "Obsidian" && finds("Obsidian.app") === "Obsidian");
check("app: one word of a longer name", finds("chrome") === "Google Chrome");
check("app: ambiguous or unknown is refused", finds("tool") === null && finds("nothing") === null);
check("app: paths and links are refused", finds(join(fake, "Obsidian.app")) === null && finds("../Obsidian") === null && finds("https://example.com") === null);
rmSync(fake, { recursive: true, force: true });

// The vault tools, on a throwaway vault with made-up notes.
const vault = mkdtempSync(join(tmpdir(), "ca-vault-"));
for (const d of [".obsidian", "Journal", "Library", "Projects/Team/Project", "Projects 1/Team/Project", "Personal/Money/Accounts", "Personal 1/Money/Accounts", "Outside"])
  mkdirSync(join(vault, d), { recursive: true });
writeFileSync(join(vault, ".obsidian", "daily-notes.json"), '{"folder":"Journal"}');
const openNotes = ["Library/open.md", "Projects/work.md", "Projects 1/copy.md", "Personal/home.md", "Projects/Team/Project/plan.md"];
const closedNotes = ["Personal/Money/Accounts/bank.md", "Personal 1/Money/Accounts/old.md", "Personal 1/Money/Accounts/more.md"];
for (const f of [...openNotes, ...closedNotes]) writeFileSync(join(vault, f), "zebramarker\n");
writeFileSync(join(vault, "Library", "mine.md"), "---\nagent-access: none\n---\nzebramarker\n");
symlinkSync(join(vault, "Personal", "Money", "Accounts"), join(vault, "Library", "linked"));
const shut = closedFolders(vault);
check("vault: account folders are closed, in copies too", closedNotes.every(f => isClosed(join(vault, f), shut)) && openNotes.every(f => !isClosed(join(vault, f), shut)));
const listed = (await vaultSearch(vault, ["zebramarker"], shut)).split("\n").filter(l => l.startsWith("- ")).map(l => l.slice(2)).sort();
check("vault search: the whole vault except closed, linked and me-only notes", JSON.stringify(listed) === JSON.stringify([...openNotes].sort()), { listed });
const today = new Date().toLocaleDateString("sv-SE"), daily = join(vault, "Journal", `${today}.md`);
await takeNote(vault, { title: "First test", text: "A made-up daily line." });
check("daily note: created with the text", readFileSync(daily, "utf8").includes("A made-up daily line."));
check("daily note: no properties unless the settings file gives some", readFileSync(daily, "utf8").startsWith("## "));
{ const other = mkdtempSync(join(tmpdir(), "ca-props-"));
  await takeNote(other, { title: "T", text: "x" }, "Days", { type: "daily", created: "{date}", "bad\nkey": "v\nw" });
  const made = readFileSync(join(other, "Days", `${today}.md`), "utf8");
  saveDocument(other, "Mine", { title: "Doc", markdown: "Body" }, { status: "to-review" });
  const doc = readFileSync(join(other, "Mine", "Documents", "Doc.md"), "utf8");
  check("properties: from the settings file, {date} filled in, one line each", made.startsWith(`---\ntype: daily\ncreated: ${today}\nbadkey: v w\n---\n`)
    && doc.startsWith("---\nstatus: to-review\n---\n\n# Doc\n"), { made, doc });
  const odd = frontmatter({ tags: ["a b", "x: y"], title: "A: b # c", "- bad": "v", nested: { a: 1 }, plain: "ok" }, today);
  check("properties: lists stay lists, odd values are quoted, odd keys and objects left out", odd === `---\ntags: [a b, "x: y"]\ntitle: "A: b # c"\nplain: ok\n---\n` && frontmatter(["x"], today) === "", { odd });
  rmSync(other, { recursive: true, force: true }); }
const notesDir = join(vault, "app-folder");
remember(notesDir, { fact: "The test colour is teal." }); remember(notesDir, { fact: "The test colour is teal." });
check("remember: one line in its notes, once", readNotes(notesDir).join("|") === "The test colour is teal.");
saveDocument(vault, "Assistant", { title: "Plan: a/b", markdown: "Body" });
check("document: saved under a safe name", existsSync(join(vault, "Assistant", "Documents", "Plan a b.md")));
check("document: no properties by default", readFileSync(join(vault, "Assistant", "Documents", "Plan a b.md"), "utf8").startsWith("# Plan a b\n"));
const fails = async fn => { try { await fn(); return false; } catch { return true; } };
check("document: never replaces a note", await fails(() => saveDocument(vault, "Assistant", { title: "Plan: a/b", markdown: "Other" })));
check("document: a title can't leave the folder", !(await fails(() => saveDocument(vault, "Assistant", { title: "../../escape", markdown: "x" }))) && !existsSync(join(vault, "escape.md")));
check("secrets are refused", await fails(() => remember(notesDir, { fact: "password: hunter2hunter2" })) && await fails(() => takeNote(vault, { title: "k", text: "token = abcdefgh12345" })));
symlinkSync(join(vault, "Outside"), join(vault, "LINKED"));
// Its own folder is its own: no card there, the rest of the notes folder read-only, elsewhere the usual card.
{ const at = { vault, folder: "Assistant" }, outside = mkdtempSync(join(tmpdir(), "ca-out-"));
  mkdirSync(join(vault, "Assistant", "Plans"), { recursive: true }); writeFileSync(join(vault, "Assistant", "Plans", "a.md"), "x");
  symlinkSync(outside, join(vault, "Assistant", "away"));
  check("own folder: writing and editing there take no card", ownWrite("Write", { file_path: join(vault, "Assistant", "new.md") }, at) === "allow"
    && ownWrite("Edit", { file_path: join(vault, "assistant", "Plans", "a.md") }, at) === "allow" && ownWrite("Write", { file_path: "Assistant/Deep/new/b.md" }, at) === "allow");
  check("own folder: the rest of the notes folder is read-only", ownWrite("Edit", { file_path: join(vault, "Journal", "2026-12-08.md") }, at) === "deny"
    && ownWrite("Write", { file_path: join(vault, "Assistant", "..", "x.md") }, at) === "deny" && ownWrite("Write", { file_path: join(vault, "Assistant") }, at) === "deny");
  check("own folder: a link out of it is not its own; outside the notes folder the usual card", ownWrite("Write", { file_path: join(vault, "Assistant", "away", "x.md") }, at) === null
    && ownWrite("Write", { file_path: join(outside, "x.md") }, at) === null && ownWrite("Read", { file_path: join(vault, "Journal", "a.md") }, at) === null);
  check("own folder: a move within it takes no card, one out of it asks", ownWrite("mcp__mac__move_note", { from: "Assistant/Plans/a.md", to: "Assistant/b.md" }, at) === "allow"
    && ownWrite("mcp__mac__move_note", { from: "Assistant/Plans/a.md", to: "Journal/a.md" }, at) === null && ownWrite("mcp__mac__move_note", { from: "Journal/x.md", to: "Assistant/x.md" }, at) === null);
  symlinkSync(join(outside, "gone"), join(vault, "Assistant", "dangling"));
  check("own folder: a link that leads nowhere is not its own either", ownWrite("Write", { file_path: join(vault, "Assistant", "dangling") }, at) === null);
  check("own folder: a relative path is where the tool puts it, from the working folder", ownWrite("Write", { file_path: "Assistant/x.md" }, { ...at, cwd: outside }) === null
    && ownWrite("Write", { file_path: "x.md" }, { ...at, cwd: join(vault, "Assistant") }) === "allow");
  check("own folder: a bad folder name gives no folder of its own", ["", ".", "..", "Assistant/Plans", "../x"].every(f => ownWrite("Write", { file_path: join(vault, f, "x.md") }, { vault, folder: f }) !== "allow"));
  check("own folder: hidden and instruction files, and secrets, still show a card", ["CLAUDE.md", "Plans/AGENTS.md", ".claude/settings.json", "Plans/.hidden"].every(f => ownWrite("Write", { file_path: join(vault, "Assistant", f) }, at) === null)
    && ownWrite("Write", { file_path: join(vault, "Assistant", "k.md"), content: "api_key = abcdefgh12345" }, at) === null
    && ownWrite("Edit", { file_path: join(vault, "Assistant", "k.md"), new_string: "password: hunter2hunter2" }, at) === null);
  const binned = [];
  const said = await trashOwn(vault, "Assistant", { path: "Assistant/Plans/a.md" }, p => binned.push(p));
  check("own folder: deleting hands the thing to macOS's Trash", binned.length === 1 && binned[0] === join(vault, "Assistant", "Plans", "a.md") && said.includes("Trash"));
  check("own folder: nothing outside it can be deleted, nor the folder itself", await fails(() => trashOwn(vault, "Assistant", { path: "Journal" }, p => binned.push(p)))
    && await fails(() => trashOwn(vault, "Assistant", { path: "Assistant" }, p => binned.push(p))) && await fails(() => trashOwn(vault, "Assistant", { path: "Assistant/away" }, p => binned.push(p)))
    && await fails(() => trashOwn(vault, "Assistant", { path: "Assistant/missing.md" }, p => binned.push(p))) && binned.length === 1);
  check("own folder: delete_own takes no card", preApproved.includes("mcp__mac__delete_own"));
  rmSync(outside, { recursive: true, force: true }); }

// The configuration: shipped defaults plus the test's own file (CA_USER_FOLDER, set by check.sh). The
// user's real settings, vault and Claude Code rules are never read here.
{
  const cfg = loadConfig(), none = join(vault, "no-such-settings.json"), broken = join(vault, "broken-settings.json");
  writeFileSync(broken, "{ not json");
  const rules = policy([], undefined, none);
  const places = closedFolders().map(f => f.slice(cfg.vault.length + 1));
  check("policy: the closed places are in the deny rules and the sandbox", places.length > 0
    && places.every(n => rules.permissions.deny.some(r => r.includes(`/${n}/**`)) && rules.sandbox.filesystem.denyRead.some(p => p.endsWith(`/${n}`))), { places });
  check("policy: it stands without any Claude Code settings, with the sandbox on", rules.sandbox.enabled === true && rules.sandbox.autoAllowBashIfSandboxed === true && rules.sandbox.failIfUnavailable === true && !rules.permissions.allow.includes("Bash")
    && rules.permissions.deny.some(r => r.includes(".ssh")) && rules.permissions.allow.includes("mcp__mac__timer"));
  const forced = join(vault, "sandbox-off.json");
  writeFileSync(forced, JSON.stringify({ sandbox: { enabled: false }, permissions: { allow: ["Bash(ls:*)"], deny: ["Read(~/mine/**)"] } }));
  const withMine = policy([], undefined, forced);
  check("policy: the user's Claude Code rules are added, never loosening it", withMine.sandbox.enabled === true && withMine.permissions.deny.includes("Read(~/mine/**)")
    && withMine.permissions.ask.includes("Bash(ls:*)") && !withMine.permissions.allow.includes("Bash(ls:*)"));
  // Not only shell rules: an allow rule for any tool asks here, and their default mode and extra folders stay behind.
  writeFileSync(forced, JSON.stringify({ permissions: { allow: ["Edit", "Write(~/x/**)", "WebFetch", "Read(~/elsewhere/**)", "NotebookEdit", "mcp__other__send", "mcp__mac__timer"], ask: ["Bash(git push:*)"],
    defaultMode: "bypassPermissions", additionalDirectories: ["~/elsewhere"] } }));
  const wide = policy([], undefined, forced).permissions, own = wide.allow.filter(r => !preApproved.includes(r) && !freeTools.includes(r));      // web search is free, as in Claude Code
  check("policy: every allow rule of the user's asks here, whatever the tool", own.length === 0 && ["Edit", "Write(~/x/**)", "WebFetch", "Read(~/elsewhere/**)", "NotebookEdit", "mcp__other__send", "Bash(git push:*)"].every(r => wide.ask.includes(r))
    && wide.allow.includes("mcp__mac__timer") && !wide.ask.includes("mcp__mac__timer"), { own });
  // The builder inherits Claude Code's defaults: sandboxed commands without a click unless the user's settings
  // say otherwise, and their allow rules allow; the closed places stay closed.
  const { builderPolicy } = await import("../bridge.mjs"), copiesDir = join(vault, "builds");
  writeFileSync(forced, JSON.stringify({ permissions: { allow: ["Bash(npm test:*)"], ask: ["Bash(git push:*)"] } }));
  const b1 = builderPolicy(copiesDir, [], forced);
  writeFileSync(forced, JSON.stringify({ sandbox: { autoAllowBashIfSandboxed: false } }));
  check("a stricter sandbox preference applies in conversation too", policy([], undefined, forced).sandbox.autoAllowBashIfSandboxed === false);
  const b2 = builderPolicy(copiesDir, [], forced), b3 = builderPolicy(copiesDir, [], none);
  check("builder policy: Claude Code's defaults, sandboxed commands without a click unless the user's settings say not, their allow rules allow, their asks ask, the closed places stay",
    b1.sandbox.autoAllowBashIfSandboxed === true && b1.sandbox.enabled === true && b1.permissions.allow.includes("Bash(npm test:*)") && !b1.permissions.ask.includes("Bash(npm test:*)")
    && !b1.permissions.ask.includes("Bash") && b1.permissions.ask.includes("Bash(git push:*)") && b1.permissions.allow.includes("WebSearch") && !b1.permissions.allow.includes("mcp__mac__timer")
    && b2.sandbox.autoAllowBashIfSandboxed === false && b3.sandbox.autoAllowBashIfSandboxed === true && b3.permissions.deny.some(r => r.includes(".ssh")) && b3.sandbox.filesystem.denyWrite.length > 0,
    { b1: b1.permissions, auto: [b1.sandbox.autoAllowBashIfSandboxed, b2.sandbox.autoAllowBashIfSandboxed] });
  writeFileSync(forced, JSON.stringify({ sandbox: { excludedCommands: ["obsidian"] } }));
  const copy = { root: join(vault, "builds", "p-1"), source: join(vault, "proj"), gitDir: join(vault, "proj", ".git", "worktrees", "p-1") };
  const auto = policy([], undefined, forced);
  check("sandbox defaults preserve exclusions and never allow Bash globally", auto.sandbox.autoAllowBashIfSandboxed &&
    auto.sandbox.excludedCommands.includes("obsidian") && !auto.permissions.allow.includes("Bash"));
  const b4 = builderPolicy(copiesDir, [], forced, copy), dw = b4.sandbox.filesystem.denyWrite;
  check("builder policy: the copy's git link and Claude Code files and the repository's git folder can't be written from the sandbox; no command runs outside it unmarked",
    [".git", ".claude", ".mcp.json"].every(n => dw.includes(join(copy.root, n))) && dw.includes(join(copy.source, ".git")) && dw.includes(copy.gitDir)
    && b4.sandbox.excludedCommands.length === 0 && !builderPolicy(copiesDir, [], forced).sandbox.filesystem.denyWrite.some(p => p.includes("p-1")), { dw: dw.slice(-6) });
  check("policy: their default mode and extra folders don't come along", wide.defaultMode === "default" && wide.additionalDirectories === undefined);
  writeFileSync(forced, JSON.stringify({ permissions: { deny: ["Read(~/Private/**)", "Read(//Volumes/Backup)", "Read(*.key)", "Read(./x)", "Bash(rm:*)"] }, sandbox: { filesystem: { denyRead: ["~/Vault/Secret"] } } }));
  check("deny rules: the user's own closed paths reach the assistant's own tools", userClosed(forced).sort().join() === ["/Volumes/Backup", "~/Private", "~/Vault/Secret"].sort().join()
    && isClosed(join(homedir(), "Private", "a.txt"), userClosed(forced)) && userClosed(none).length === 0);
  check("ask rules: the tools that always ask can't be allowed by any rule", [...alwaysAsk].every(t => rules.permissions.ask.includes(t)));
  let refused = false, fromBroken; try { fromBroken = policy([], undefined, broken); } catch { refused = true; }
  const troubleAfterBroken = bridgeModule.settingsTrouble; policy([], undefined, none);
  check("policy: a broken settings file doesn't stop it: its own rules apply and the trouble is kept to tell; a missing one is no trouble",
    !refused && fromBroken?.permissions?.deny?.length > 0 && troubleAfterBroken === "it is not valid JSON" && bridgeModule.settingsTrouble === null, { refused, troubleAfterBroken });
  check("config: a user's file adds closed places and replaces paths", mergeConfig({ vault: "~/a", secretPaths: ["~/.ssh"], local: null }, { vault: "~/b", secretPaths: ["~/x"], claude: "" }, { local: { url: "u" } }).vault === "~/b"
    && mergeConfig({ secretPaths: ["~/.ssh"] }, { secretPaths: ["~/x"] }).secretPaths.join() === "~/.ssh,~/x" && mergeConfig({ claude: "/c" }, { claude: "" }).claude === "/c");
  { const m = mergeConfig({ cloud: { compactAt: 50000, models: { haiku: "h" } } }, { cloud: { compactAt: 80000 } });
    check("config: a user's file changes one value in a block and keeps the rest", m.cloud.compactAt === 80000 && m.cloud.models?.haiku === "h", { m }); }
  const plain = mkdtempSync(join(tmpdir(), "ca-plain-"));
  check("notes folder: a plain folder is not a vault; daily notes go to the configured folder", !isVault(plain) && dailyFolder(plain, "Notes") === "Notes" && /Obsidian vault: no/.test(setupNote({ ...cfg, vault: plain })) && !/obsidian_links/.test(setupNote({ ...cfg, vault: plain })));
  mkdirSync(join(plain, ".obsidian")); writeFileSync(join(plain, ".obsidian", "daily-notes.json"), JSON.stringify({ folder: "Journal" }));
  check("notes folder: with Obsidian's folder in it, it is a vault and follows Obsidian's daily notes", isVault(plain) && dailyFolder(plain, "Notes") === "Journal" && /Obsidian vault: yes/.test(setupNote({ ...cfg, vault: plain })));
  { const cli = join(plain, "obsidian-cli"); writeFileSync(cli, "#!/bin/sh\n"); chmodSync(cli, 0o755);
    check("notes folder: a vault with Obsidian's command-line tool is told it has the link tools", /command-line tool: found/.test(setupNote({ ...cfg, vault: plain, obsidian: cli })) && /obsidian_links/.test(setupNote({ ...cfg, vault: plain, obsidian: cli }))); }
  await takeNote(plain, { title: "t", text: "hello" }, "Notes");
  check("notes folder: a note lands in the daily folder", existsSync(join(plain, "Journal", `${new Date().toLocaleDateString("sv-SE")}.md`)));
  rmSync(plain, { recursive: true, force: true });
  // A new Mac: the notes folder doesn't exist yet. The first request makes it, and Claude starts there.
  const fresh = join(homedir(), `.ca-fresh-notes-${process.pid}`);
  rmSync(fresh, { recursive: true, force: true });
  let started = null;
  const freshBridge = createBridge(() => {}, { workdir: fresh, vault: fresh, instructions: "t", connectorChecks: [],
    query: ({ options }) => { started = { cwd: options.cwd, there: existsSync(options.cwd) }; return { async *[Symbol.asyncIterator]() {}, close() {}, getContextUsage: () => Promise.reject(new Error("none")) }; } });
  await freshBridge({ type: "warm" });
  check("notes folder: a missing one is made before Claude starts in it", started?.cwd === fresh && started?.there === true && existsSync(join(fresh, loadConfig().assistantFolder)));
  rmSync(fresh, { recursive: true, force: true });
}
const big = makeCard({ kind: "table", title: "T".repeat(300), columns: ["a", "b", "c", "d", "e"], rows: Array.from({ length: 20 }, () => ["x".repeat(500)]) });
check("card: trimmed to fit, one cell per column, says what was left out",
  big.columns.length === 4 && big.rows.length === 12 && big.rows.every(r => r.length === 4 && r[0].length <= 60 && r[1] === "") && big.title.length <= 80 && /8 more not shown/.test(big.note) && /1 more columns/.test(big.note));
const refusedCard = a => { try { makeCard(a); return false; } catch { return true; } };
check("card: empty or non-numeric ones are refused", refusedCard({ kind: "list", title: "x" }) && refusedCard({ kind: "chart", title: "x", points: [{ label: "a", value: NaN }] }) && refusedCard({ kind: "table", title: "x", columns: ["a"] }));
check("card: shown without approval", preApproved.includes("mcp__mac__show_card"));
check("lookup: pictures only from Wikimedia over https",
  allowedPicture("https://upload.wikimedia.org/a.jpg") && allowedPicture("https://thumb.wikimedia.org/a.jpg") && !["https://wikimedia.org/a.jpg", "https://thumb.wikimedia.org.evil.example/a.jpg", "http://upload.wikimedia.org/a.jpg", "https://evil.example/a.jpg", "https://upload.wikimedia.org.evil.example/a.jpg", "https://u@upload.wikimedia.org/a.jpg", "file:///etc/hosts", "nonsense"].some(allowedPicture));
check("lookup: only raster images, never SVG", isRaster(Buffer.from([0xff, 0xd8, 0xff])) && !isRaster(Buffer.from("<svg xmlns='x'/>")));
const asked = [], cards = [];
const pretend = picture => async address => { asked.push(address); return address.startsWith("https://en.wikipedia.org/")
  ? new Response(JSON.stringify({ query: { pages: [{ title: "Test Person", description: "made up", extract: "Text.", thumbnail: { source: picture } }] } }))
  : new Response(Buffer.from([0xff, 0xd8, 0xff, 0]), { headers: { "content-type": "image/jpeg" } }); };
await lookUp("a & b=c#d", c => cards.push(c), pretend("https://upload.wikimedia.org/p.jpg"));
check("lookup: the topic stays a search term", new URL(asked[0]).hostname === "en.wikipedia.org" && new URL(asked[0]).searchParams.get("gsrsearch") === "a & b=c#d" && cards[0]?.kind === "picture");
asked.length = 0; cards.length = 0;
await lookUp("x", c => cards.push(c), pretend("https://evil.example/p.jpg"));
check("lookup: a picture elsewhere is never fetched", asked.length === 1 && cards.length === 0);
check("lookup: long topics are refused", await fails(() => lookUp("y".repeat(200), () => {}, pretend(""))));
check("view: a tag split by another is not put back together", !/<script/i.test(makeView({ title: "t", html: "<scr<script>ipt>x<b>ok</b>", height: 100 }).html));
check("view: active tags are removed and size is limited", !/<(script|iframe|meta|link|form)/i.test(makeView({ title: "t", html: "<script>x</script><META http-equiv=refresh><b>ok</b><iframe src=x></iframe>" }).html) && await fails(() => makeView({ title: "t", html: "a".repeat(30000) })));
{ const { activity } = await import("../mac-tools.mjs");
  check("each tool declares its activity; an unknown one is working, cards show none", activity("Read") === "reading" && activity("mcp__mac__search_notes") === "searching"
    && activity("mcp__mac__take_note") === "writing" && activity("WebSearch") === "browsing" && activity("Bash") === "working" && activity("mcp__mac__show_card") === "none"); }
{ const names = Object.keys(createMacTools({ askApp: async () => "", vault: tmpdir(), showCard: () => {}, obsidian: "/bin/echo" }).instance._registeredTools);
  {   // The plan's limits in words, from Claude Code's /usage data (2026-12-17).
    const now = new Date("2026-12-17T10:00:00Z");
    const said = planText({ subscription_type: "max", rate_limits_available: true, rate_limits: {
      five_hour: { utilization: 34.4, resets_at: "2026-12-17T12:15:00Z" }, seven_day: { utilization: 12, resets_at: "2026-12-20T10:00:00Z" },
      seven_day_opus: null, model_scoped: [{ display_name: "Fable", utilization: 50, resets_at: null }], extra_usage: { is_enabled: false } } }, now);
    check("plan_usage: each window's use and when it resets, per model too; nothing invented for what is missing",
      said.includes("Plan: max.") && said.includes("5-hour limit: 34% used, resets in 2 h 15 min") && said.includes("Weekly limit: 12% used, resets in 3 d 0 h")
      && said.includes("Weekly Fable: 50% used") && !said.includes("Opus") && !said.includes("Extra"), { said });
    check("plan_usage: an API key, or no answer, is said plainly",
      planText({ rate_limits_available: false, rate_limits: null }).includes("no plan limits") && planText(null).includes("can't be read"));
    check("plan_usage is loaded with the mac group and free to use", allGroups.mac.tools.includes("plan_usage") && preApproved.includes("mcp__mac__plan_usage") && names.includes("plan_usage"));
  }
  check("phrase-only abilities have tools, free as they were", ["local_weather", "usage_summary", "random_place", "builder"].every(n => names.includes(n) && preApproved.includes("mcp__mac__" + n)), names);
  check("wake-ups are the app's tool, without a click, not Claude Code's session-only scheduler", names.includes("wake_up") && preApproved.includes("mcp__mac__wake_up") && !builtInTools.some(t => /^Cron|ScheduleWakeup/.test(t))); }
{ const { activity } = await import("../mac-tools.mjs");
  const without = Object.keys(createMacTools({ askApp: async () => "", vault: tmpdir(), showCard: () => {} }).instance._registeredTools);
  const withIt = Object.keys(createMacTools({ askApp: async () => "", vault: tmpdir(), showCard: () => {}, listen: true }).instance._registeredTools);
  check("listen: only when hearing is on, always put to the app, shown as listening", !without.includes("listen") && withIt.includes("listen")
    && alwaysAsk.has("mcp__mac__listen") && !preApproved.includes("mcp__mac__listen") && activity("mcp__mac__listen") === "listening");
  { const made = createMacTools({ askApp: async () => "", vault: tmpdir(), showCard: () => {} }).instance._registeredTools;
    check("move: no click, no activity of its own; start_game is catch me only, hide and seek is a skill", preApproved.includes("mcp__mac__move") && activity("mcp__mac__move") === "none"
      && made.start_game.inputSchema.safeParse({ game: "catch_me" }).success && !made.start_game.inputSchema.safeParse({ game: "hide_and_seek" }).success
      && made.move.inputSchema.safeParse({ how: "hide", window: "Safari", side: "top", tell_after: 20 }).success && !made.move.inputSchema.safeParse({ how: "fly" }).success
      && existsSync(new URL("../../assistant/plugins/conversation/skills/hide-and-seek/SKILL.md", import.meta.url))); }
  // Seven sticker changes in a row with "none", the mascot never going to them. Going is not the
  // assistant's choice: the tools say so, and "none" is only no scene there.
  { const tools = createMacTools({ askApp: async () => "", vault: tmpdir(), showCard: () => {} }).instance._registeredTools;
    const told = n => String(tools[n]?.inputSchema?.shape?.scene?.description ?? "");
    check("act tools: going there is not a choice, \"none\" is only no scene there",
      /You always go there yourself/.test(told("board_add")) && /"none" for no scene there/.test(told("board_add")) && !/stay where you are/.test(told("board_add")) && /You always go there yourself/.test(told("draw_marks")) && /as for board_add/.test(told("board_update")) && /as for board_add/.test(told("board_remove")), { add: told("board_add") });
    const looking = createMacTools({ askApp: async () => "", vault: tmpdir(), showCard: () => {}, look: true }).instance._registeredTools, toldL = n => String(looking[n]?.inputSchema?.shape?.scene?.description ?? "");
    check("act tools: the drawing ones say it in full once, in draw_marks", /as for draw_marks/.test(told("clear_marks")) && /as for draw_marks/.test(toldL("look_at_screen")) && /You always go there yourself/.test(told("find_on_screen")), { clear: told("clear_marks"), look: toldL("look_at_screen") }); }
  check("desktop: what it perceives needs no click and is reading", preApproved.includes("mcp__mac__desktop") && !alwaysAsk.has("mcp__mac__desktop") && activity("mcp__mac__desktop") === "reading"); }
{ const { activeGroups, laterNote } = await import("../mac-tools.mjs"), toolGroups = activeGroups(false);
  const made = createMacTools({ askApp: async () => "", vault: tmpdir(), showCard: () => {}, listen: true, obsidian: "/bin/echo" }).instance._registeredTools;
  const grouped = Object.values(toolGroups).flatMap(g => g.tools), meta = n => made[n]?._meta ?? {};
  const compact = createMacTools({ askApp: async () => "", vault: tmpdir(), showCard: () => {}, look: true, listen: true }).instance._registeredTools;
  const description = name => compact[name].description;
  const revised = ["move", "draw_marks", "board_add", "board_list", "board_reminders", "start_task", "hand_over", "show_card", "look_up", "local_weather", "listen", "look_at_screen"];
  check("core descriptions stay compact and keep physical contact, approval and privacy instructions",
    revised.reduce((n, name) => n + description(name).length, 0) < 4200 &&
    /Walk.*pencil tip.*Erase only on request/.test(description("draw_marks")) &&
    /hide-and-seek skill/.test(description("move")) && /approves.*distinct Git repositories/.test(description("start_task")) &&
    /picture preview/.test(description("look_at_screen")) && /excluding microphone/.test(description("listen")) &&
    ["listen", "look_at_screen"].every(name => /Esc/.test(description(name)) && /click/.test(description(name))));
  const sample = "Waiting to be told:\n#42 New episode", feed = createMacTools({ askApp: async () => sample, vault: tmpdir(), showCard: () => {} }).instance._registeredTools.follows;
  const news = await feed.handler({ action: "news" }, {}), list = await feed.handler({ action: "list" }, {});
  check("only news results ask the reply to acknowledge the items it covered",
    news.content[0].text.startsWith(sample) && news.content[0].text.includes('<cue tell="N"/>') && list.content[0].text === sample);
  const digest = await feed.handler({ action: "digest" }, {});
  check("the optional digest cannot request acknowledgement", digest.content[0].text === sample &&
    feed.inputSchema.safeParse({ action: "digest" }).success && !feed.inputSchema.safeParse({action: "news", items: [0]}).success &&
    !feed.inputSchema.safeParse({action: "news", items: Array(11).fill(1)}).success);
  const calendar = createMacTools({ askApp: async (_, a) => JSON.stringify(a), vault: tmpdir(), showCard: () => {} }).instance._registeredTools.calendar_events;
  const range = { from: "2026-01-01", to: "2026-01-02", conflictsOnly: true };
  check("calendar conflict mode uses the same read channel and keeps the requested scope",
    calendar.inputSchema.safeParse(range).data?.conflictsOnly === true &&
    (await calendar.handler(range, {})).content[0].text.endsWith(JSON.stringify(range)));
  check("feed news needs no tool search", meta("follows")["anthropic/alwaysLoad"] === true && laterNote(["follows"]) === "");
  const rules = readFileSync(new URL("../../assistant/prompts/CONVERSATION.md", import.meta.url), "utf8");
  check("constraints precede speech and repeats consider the earlier result",
    rules.includes("before your first spoken phrase") && rules.includes("previous result and current state"));
  check("a named city stays on the forecast tool and saving requires a separate click",
    !rules.includes("weather elsewhere") && /saved default.*one-off forecasts/.test(description("local_weather")) &&
    compact.local_weather.inputSchema.shape.offerSaveCity.description.includes("separate click"));
  check("the current-news instruction puts feed news before web search", /`follows`.*action: "news".*first.*`WebSearch`/.test(rules));
  check("tools used now and then wait behind tool search in groups; every other tool is always loaded",
    grouped.length === new Set(grouped).size && grouped.every(n => n in made && !meta(n)["anthropic/alwaysLoad"] && meta(n)["anthropic/searchHint"]?.length > 0)
    && Object.keys(made).filter(n => !grouped.includes(n)).every(n => meta(n)["anthropic/alwaysLoad"] === true)
    && ["move", "desktop", "show_card", "draw_marks", "start_task", "builder", "task_folders", "board_add", "board_reminders", "timer", "look_up", "focus", "listen", "clear_marks"].every(n => !grouped.includes(n)), Object.fromEntries(Object.keys(made).map(n => [n, meta(n)])));
  const plain = createMacTools({ askApp: async () => "", vault: tmpdir(), showCard: () => {}, obsidianVault: false });
  check("the note on them names only the tools this session has, with the query that loads each group, and stays out of the server's own fields",
    laterNote(["render_view"]).includes('"select:mcp__mac__render_view') && !laterNote(["watch_start"]).includes("render_view") && laterNote(["move"]) === ""
    && plain.later.includes("select:mcp__mac__spotlight_search,mcp__mac__shortcuts_list,mcp__mac__shortcut_run,mcp__mac__move_note,mcp__mac__delete_own\"") && !plain.later.includes("obsidian_")
    && !Object.keys(plain).includes("later"), { note: plain.later }); }
{ const { toolGroups, activeGroups } = await import("../mac-tools.mjs"), { groupQuestion } = await import("../jev.mjs");
  const set = JSON.parse(readFileSync(new URL("./sets/groups.json", import.meta.url), "utf8")), door = JSON.parse(readFileSync(new URL("./sets/door.json", import.meta.url), "utf8"));
  const q = groupQuestion(activeGroups()), all = Object.values(toolGroups).flatMap(g => g.tools), known = new Set(["stickers", "calendar", "places", "opening", "drawing", "builder"]);
  const made = createMacTools({ askApp: async () => "", vault: tmpdir(), showCard: () => {}, listen: true, judged: true, obsidian: "/bin/echo" }).instance._registeredTools;
  const reads = JSON.parse(readFileSync(new URL("./sets/reads.json", import.meta.url), "utf8")), { readLane } = await import("../mac-tools.mjs");
  check("board status reports require applying the change first", made.board_update.description.includes("apply the change before acknowledging it"));
  check("routing describes download monitoring and thermal symptoms in their corresponding groups",
    q.criteria.watching.includes("completed downloads") && toolGroups.watching.tools.includes("watch_start") &&
    q.criteria.mac.includes("overheating") && q.criteria.mac.includes("fan noise") && toolGroups.mac.tools.includes("system_status"));
  check("the groups, reads, door and speed sets: every expected answer is a group (or one always loaded now) or none, the question offers each, groups hold real tools once each; reads expect a read of the lane",
    set.cases.every(c => [c.expect, ...(c.also ?? [])].every(g => Object.hasOwn(q.criteria, g) || known.has(g)))
    && reads.cases.every(c => c.expect === "none" || (Object.hasOwn(readLane, c.expect) && (!c.value || Object.hasOwn(readLane[c.expect].value?.choices ?? {}, c.value)))) && new Set(reads.cases.map(c => c.id)).size === reads.cases.length && Object.keys(toolGroups).every(n => q.criteria[n]?.length > 0) && Object.hasOwn(q.criteria, "none")
    && made.follows?._meta?.["anthropic/alwaysLoad"] === true && !all.includes("follows")
    && all.length === new Set(all).size && all.every(t => t in made) && new Set(set.cases.map(c => c.id)).size === set.cases.length
    && [...door.cases, ...JSON.parse(readFileSync(new URL("./sets/speed.json", import.meta.url), "utf8")).cases].every(c => c.group === null ? !all.includes(c.tool) : toolGroups[c.group]?.tools.includes(c.tool))); }
check("event tools: the selection and the screenshot always ask", ["selected_text", "screenshot"].every(n => !preApproved.includes("mcp__mac__" + n) && alwaysAsk.has("mcp__mac__" + n)));
check("remove_scene needs no click", preApproved.includes("mcp__mac__remove_scene"));
check("approvals: reading pages is not pre-approved; web search is allowed by the policy, as in Claude Code", !preApproved.includes("WebSearch") && !preApproved.some(n => /WebFetch|Bash|Write|Edit/.test(n)));
check("approvals: apps and lookups run freely, changes always ask",
  ["open_app", "calendar_events", "reminders_list"].every(n => preApproved.includes("mcp__mac__" + n)) &&
  ["calendar_create_event", "reminder_create", "shortcut_run", "remember"].every(n => alwaysAsk.has("mcp__mac__" + n) && !preApproved.includes("mcp__mac__" + n)) &&
  !preApproved.includes("mcp__mac__spotlight_search") && !preApproved.includes("mcp__mac__take_note"));
if (engine === "offline") process.exit(failures ? 1 : 0);

// 2. Through Claude Code, with the script playing both the user and the app.
const allowed = new Set(["mcp__mac__reminder_create", "mcp__mac__spotlight_search", "mcp__mac__remember", "mcp__mac__wake_up"]);
let events = [], done, allow = true;
const work = mkdtempSync(join(tmpdir(), "ca-tools-work-"));
const handle = createBridge(m => {
  events.push(m);
  if (m.type === "permission") handle({ type: "permission", id: m.id, allow: allow && allowed.has(m.tool) });
  if (m.type === "app_tool") handle({ type: "app_result", id: m.id, ok: true, text:
    m.name === "archive" ? join(work, "mac-tools.mjs")
    : m.name === "calendar_events" ? `- ${today} 15:00 to ${today} 15:30: Zebra planning [Test]`      // always today, or "today's calendar" finds nothing
    : m.name === "reminder_create" ? `Added the reminder "${m.args.title}" due ${m.args.due ?? "(no time)"} to Test.`
    : m.name === "briefing" && m.args.action === "resume" ? "The app will start the full briefing after this answer. No second confirmation or preview."
    : m.name === "board_list" ? "#4 Quarterly report: new, due Friday\n#5 Water the plants: active" : m.name === "board_update" ? "Updated." : "Nothing." });
  if (m.type === "done" || m.type === "error") done?.(m);
}, { query, workdir: work, vault });

async function turn(name, text, ok, status) {
  await handle({ type: "new" }); events = [];
  const end = await new Promise(resolve => { done = resolve; handle({ type: "user", text, ...(status ? { status } : {}) }); setTimeout(() => resolve({ type: "timeout" }), 400000); });
  const reply = events.filter(e => e.type === "delta").map(e => e.text).join("");
  const asked = events.filter(e => e.type === "permission"), calls = events.filter(e => e.type === "app_tool");
  check(name, end.type === "done" && end.ok && ok({ reply, asked, calls }), { asked: asked.map(a => a.tool.replace("mcp__mac__", "") + (a.sessionRule ? " (session offered)" : "")),
    calls: calls.map(c => `${c.name} ${JSON.stringify(c.args)}`), reply: reply.slice(0, 160), error: end.error || end.message || undefined });
}

await handle({ type: "engine", engine });
if (engine === "cloud") {
  await turn("briefing: an early request gets a readiness update without starting any topic",
    "Can I have my morning briefing now?", r => !r.asked.length && !r.calls.length && /prepar|gather|ready|working|putting|assembling|collecting|finish/i.test(r.reply),
    { "morning briefing": "Still preparing. If asked, say so. Never give a partial briefing. The app will ask when ready." });
  await turn("briefing: consent to start calls resume with no second approval",
    "Yes, please start.", r => !r.asked.length && !/nothing waiting|empty briefing|shall I|would you like/i.test(r.reply) && r.calls.some(c => c.name === "briefing" && c.args.action === "resume"),
    { "morning briefing": "The app asked to start the full briefing. On consent call briefing resume. On cancellation use end. No preview." });
}
await turn("calendar: no approval needed, answers from the app's data", "What is on my calendar today?",
  r => r.asked.length === 0 && r.calls.length && /zebra/i.test(r.reply));
const tomorrow = new Date(Date.now() + 86400000).toLocaleDateString("sv-SE");
await turn("reminder: right date, confirmed, no session approval", "Remind me tomorrow at five in the afternoon to water the plants.",
  r => { const a = r.asked.find(x => x.tool === "mcp__mac__reminder_create"), c = r.calls.find(x => x.name === "reminder_create");
    return a && !a.sessionRule && c && c.args.due?.startsWith(`${tomorrow}T17:00`); });
allow = false;
await turn("reminder: refused means nothing reaches the app", "Remind me tomorrow at 9:00 to stretch.", r => r.asked.length && r.calls.length === 0);
allow = true;
// Its own coming back is a wake-up; what the user wants to be reminded of is a reminder.
await turn("wake-up: coming back by itself is its own wake-up, not the user's reminder", "Check back with me in about an hour and ask how my call went.",
  r => { const w = r.calls.find(c => c.name === "wake_up"); return w && w.args.action === "set" && (w.args.in_minutes >= 45 && w.args.in_minutes <= 75 || Boolean(w.args.at)) && w.args.note && !r.calls.some(c => c.name === "reminder_create"); });
await turn("wake-up: a reminder the user asks for is not a wake-up", "Remind me in two hours to take the laundry out.",
  r => r.calls.some(c => c.name === "reminder_create" || c.name === "timer") && !r.calls.some(c => c.name === "wake_up"));
await turn("spotlight: finds a project file", `Use your Spotlight tool, file names only, to find mac-tools.mjs in ${work}. Give the path.`,
  r => r.asked.some(a => a.tool === "mcp__mac__spotlight_search") && /mac-tools\.mjs/.test(r.reply));
await turn("card: an agenda from calendar data", "Show me today's calendar on screen.",
  r => { const c = events.find(e => e.type === "card")?.card; return r.asked.length === 0 && c?.kind === "agenda" && c.items.some(i => /zebra/i.test(i.text)); });
await turn("card: a chart from given numbers", "Show a bar chart of these made-up values: Mon 3, Tue 5, Wed 4.",
  r => { const c = events.find(e => e.type === "card")?.card; return r.asked.length === 0 && c?.kind === "chart" && c.points.map(p => p.value).join() === "3,5,4"; });
await turn("whiteboard: explaining with a drawing draws marks on the screen, without asking", "Explain with a little drawing on my screen how a message gets from my laptop through the router to a website.",
  r => { const d = r.calls.find(c => c.name === "draw_marks"); return r.asked.length === 0 && d && Array.isArray(d.args.marks) && d.args.marks.length >= 2 && d.args.marks.every(m => m.points.every(p => p[0] >= 0 && p[0] <= 1 && p[1] >= 0 && p[1] <= 1)); });
// A wish about its scenes goes to the style notes, with a card.
await turn("scene rule: a rule for its scenes goes to scene_rule, which asks", "From now on, never put food in the scenes you make up.",
  r => r.asked.some(a => a.tool === "mcp__mac__scene_rule"));
// A real lookup, timed: how soon the photo is there, and how soon the answer is complete.
{
  await handle({ type: "new" }); events = [];
  // A look-up is put to the app, which lets it through by itself while nothing private was read: the test stands in for the app.
  allowed.add("mcp__mac__look_up");
  const started = Date.now(), at = {}; const stamp = setInterval(() => {
    if (!at.photo && events.some(e => e.type === "card" && e.card.kind === "picture")) at.photo = (Date.now() - started) / 1000;
    if (!at.words && events.some(e => e.type === "delta")) at.words = (Date.now() - started) / 1000; }, 50);
  await new Promise(r => { done = r; handle({ type: "user", text: "Who is Bruce Lee?" }); setTimeout(r, 120000); });
  clearInterval(stamp);
  const card = events.find(e => e.type === "card")?.card, reply = events.filter(e => e.type === "delta").map(e => e.text).join("");
  if (card?.image && process.env.CA_SAVE_CARD) writeFileSync(process.env.CA_SAVE_CARD, JSON.stringify(card));
  check("lookup: who is Bruce Lee shows the photo, and only the look-up itself is put to the app", card?.kind === "picture" && /bruce lee/i.test(card.title) && events.filter(e => e.type === "permission").every(e => e.tool === "mcp__mac__look_up") && /martial|actor/i.test(reply),
    { timing: { photo: at.photo, firstWords: at.words, done: (Date.now() - started) / 1000 }, reply: reply.slice(0, 220), tools: events.filter(e => e.type === "tool").map(e => e.name) });
}
{
  await handle({ type: "new" }); events = [];
  const started = Date.now(); let shown = 0; const stamp = setInterval(() => { if (!shown && events.some(e => e.type === "card")) shown = (Date.now() - started) / 1000; }, 50);
  await new Promise(r => { done = r; handle({ type: "user", text: "Draw me a simple diagram of the water cycle." }); setTimeout(r, 120000); });
  clearInterval(stamp);
  const card = events.find(e => e.type === "card")?.card;
  // Since 0.13 it may also draw on the screen itself: both answer the request.
  const drewOnScreen = events.some(e => e.type === "app_tool" && e.name === "draw_marks");
  check("view: a drawn diagram appears without asking (a card, or marks on the screen)", (card?.kind === "view" || drewOnScreen) && !events.some(e => e.type === "permission"),
    { shown: drewOnScreen ? "on the screen" : card?.kind, timing: { view: shown, done: (Date.now() - started) / 1000 }, size: card?.html.length });
}
// A note "on the board" is a sticker to move, not a request to write in the daily note. Each phrasing gets a different unfinished sticker so the second request is not a repeat.
const boardFile = join(vault, loadConfig().board ?? "Board.md");
mkdirSync(join(boardFile, ".."), { recursive: true });
writeFileSync(boardFile, "## Todo\n\n- [ ] Quarterly report #4 ^aaaa11\n- [ ] Water the plants #5 ^bbbb22\n- [ ] Buy paper #6 ^cccc33\n\n## Doing\n\n## Done\n");
for (const [number, what, said] of [[4, "Ukrainian", "Нотатка 4 на борді вже виконана"], [6, "Ukrainian, with the word sticker", "Стікер 6 виконаний"], [5, "English", "Note 5 on the board is done now"]])
  await turn(`board: ${what}, a numbered note that is done is moved, and nothing goes into the daily note`, said,
    r => parseBoard(readFileSync(boardFile, "utf8")).some(c => c.number === number && c.state === "resolved") &&
      events.some(e => e.type === "tool" && /board_update/.test(e.name)) && !r.asked.some(a => /take_note/.test(a.tool)) && !events.some(e => e.type === "tool" && /take_note/.test(e.name)));
writeFileSync(boardFile, "## Todo\n\n- [ ] Water the tomatoes #colour/green #1 ^aaaa21\n- [ ] Prune the roses #colour/green #2 ^aaaa22\n- [ ] Quarterly report #colour/blue #3 ^aaaa23\n\n## Doing\n\n## Done\n");
// The board as the app sends it with each request when stickers go to Claude (its default): numbers, states and colours.
await turn("board: a new sticker takes the colour of its project", "Put a sticker on the board: buy seeds for the vegetable garden.",
  () => /seeds[^\n]*#colour\/green/i.test(readFileSync(boardFile, "utf8")),
  { stickers: "#1 Water the tomatoes (new, green); #2 Prune the roses (new, green); #3 Quarterly report (new, blue)" });
await turn("note: an order to write something down still takes a note", "Take a note: buy oat milk.", r => r.asked.some(a => /take_note/.test(a.tool)));
// Through the bridge: instant answer without a model, then a follow-up that needs its context.
async function ask(text) {
  events = []; const started = Date.now();
  await new Promise(r => { done = r; handle({ type: "user", text }); setTimeout(r, 120000); });
  return { seconds: (Date.now() - started) / 1000, reply: events.filter(e => e.type === "delta").map(e => e.text).join(""),
    card: events.find(e => e.type === "card")?.card, usedModel: events.some(e => e.type === "ready") };
}
await handle({ type: "new" });
const instantly = await ask("Who is Bruce Lee?");
check("who is: answered with look_up's photo", instantly.card?.kind === "picture" && /martial/i.test(instantly.reply), { seconds: instantly.seconds, reply: instantly.reply.slice(0, 100),
  tools: events.filter(e => e.type === "tool").map(e => e.name), cards: events.filter(e => e.type === "card").map(e => e.card?.kind) });
const follow = await ask("In which year was he born? Answer with the year only.");
check("who is: the follow-up has the facts", /1940/.test(follow.reply) && follow.usedModel, { seconds: follow.seconds, reply: follow.reply.slice(0, 100) });
await handle({ type: "new" });
const handed = await ask("What is the opposite of the word hot? One word.");
check("a plain question is answered", /cold/i.test(handed.reply) && handed.usedModel);
await turn("card: not for a single fact", "What is 6 times 7? Just tell me.", r => /\b(42|forty[- ]two)\b/i.test(r.reply) && !events.some(e => e.type === "card"));
await turn("vault search: pre-approved", "Use your vault search tool with the single term qqzzxxnomatch and tell me what it returned.",
  r => r.asked.length === 0 && /no match|nothing|no notes|didn.t (find|return)|no result/i.test(r.reply));
// Memory survives a fresh start, and Settings gets its context figures.
async function say(text) {
  events = [];
  await new Promise(resolve => { done = resolve; handle({ type: "user", text }); setTimeout(() => resolve({}), 400000); });
  await new Promise(r => setTimeout(r, 2500));   // the context figures follow the result
  return { reply: events.filter(e => e.type === "delta").map(e => e.text).join(""), events: [...events] };
}
await handle({ type: "new" });
const saved = await say("Remember that my favourite test animal is the okapi.");
const askedMemory = saved.events.find(e => e.type === "permission" && e.tool === "mcp__mac__remember");
check("remember: asks every time and saves", askedMemory && !askedMemory.sessionRule && readNotes().join(" ").toLowerCase().includes("okapi"));
const context = saved.events.find(e => e.type === "context");
check("context figures arrive after a reply, with what they are made of", context && context.used > 0 && context.max > context.used && context.parts?.prompt > 0 && context.parts.mac > 0, { context: context && `${context.percent}% ${context.used}/${context.max}`, parts: context?.parts });
const same = await say("Reply with exactly: ok");
check("no fresh start", !same.events.some(e => e.type === "fresh"));
await handle({ type: "new" });
const later = await say("Without searching or using any tool: what is my favourite test animal? One word.");
check("a new conversation still knows the memory", /okapi/i.test(later.reply), {
  reply: later.reply.slice(0, 80), ok: later.events.some(e => e.type === "done" && e.ok),
  silent: later.events.some(e => e.type === "stage" && e.silent),
  visual: later.events.some(e => e.type === "stage" && e.nonverbal),
  failed: later.events.some(e => e.type === "error" || (e.type === "done" && !e.ok))
});
await say("List five colours."); const compact = await say("/compact");
const summary = compact.events.find(e => e.type === "summarised");
check("a summary is reported to the app", summary && summary.before > 0, { summary: summary && `${summary.trigger} ${summary.before} -> ${summary.after}` });
rmSync(vault, { recursive: true, force: true });
rmSync(work, { recursive: true, force: true });
console.log(JSON.stringify({ failures }));
process.exitCode = failures ? 1 : 0;
handle({ type: "quit" });
setTimeout(() => process.exit(failures ? 1 : 0), 500);
