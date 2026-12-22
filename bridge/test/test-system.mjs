// What may be opened, finding notes, and reading the Mac's state (system-tools). Usage (from bridge/): node test/test-system.mjs
// Nothing is opened, and nothing outside temporary folders under home is touched.
import { removeOnExit } from "./isolate.mjs";
import { mkdirSync, mkdtempSync, rmSync, symlinkSync, writeFileSync, chmodSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import { parseTop, parsePs, parseGpu, parseBattery, groupProcesses, ownTree, quitPlan, heaviest, bytes, describeGroup } from "../system-tools.mjs";
import { preApproved, alwaysAsk } from "../mac-tools.mjs";
import { webLink, openablePath, findNotes, noteLink } from "../open-tools.mjs";

let failures = 0;
const check = (name, pass, extra = {}) => { if (!pass) failures++; console.log(JSON.stringify({ test: name, pass: Boolean(pass), ...(pass ? {} : extra) })); };

// 2. What may be opened.
const box = removeOnExit(mkdtempSync(join(homedir(), "ca-open-test-"))), shut = join(box, "Closed");
mkdirSync(shut); mkdirSync(join(box, "Folder")); mkdirSync(join(box, "Thing.app")); mkdirSync(join(box, "Deck.key"));
for (const f of ["report.pdf", "photo.JPG", "run.command", "script.sh", "page.html", "image.svg", "disk.dmg", "setup.pkg", "macro.xlsm", "noext", "link.webloc", "program.txt", ".env", "Closed/secret.pdf"])
  writeFileSync(join(box, f), "x");
chmodSync(join(box, "program.txt"), 0o755);
symlinkSync(join(box, "run.command"), join(box, "innocent.pdf")); symlinkSync(join(shut, "secret.pdf"), join(box, "shortcut.pdf"));
const may = p => { try { openablePath(join(box, p), [shut]); return true; } catch { return false; } };
check("opens documents, pictures, Apple documents and plain folders", ["report.pdf", "photo.JPG", "Folder", "Deck.key"].every(may));
const dangerous = ["run.command", "script.sh", "page.html", "image.svg", "disk.dmg", "setup.pkg", "macro.xlsm", "noext", "link.webloc", "program.txt", "Thing.app", "innocent.pdf", "shortcut.pdf", "Closed/secret.pdf", "Closed", ".env", "missing.pdf"];
check("refuses programs, scripts, web files, links to them, hidden and closed things", !dangerous.some(may), { opened: dangerous.filter(may) });
const outside = p => { try { openablePath(p, []); return true; } catch { return false; } };
check("refuses things outside home, and system folders", !["/etc/hosts", "/Applications", "~/Library/Preferences", "~/.ssh"].some(outside));
check("web links only", webLink("github.com") === "https://github.com/" && ["file:///etc/passwd", "javascript:alert(1)", "obsidian://open", "ssh://host.com", "https://user:pw@evil.com", "localhost"].every(u => { try { webLink(u); return false; } catch { return true; } }));

// 3. Carrying out, with stand-ins.
// Under home, like the real vault: nothing outside home is ever opened.
const vault = removeOnExit(mkdtempSync(join(homedir(), "ca-instant-vault-")));
for (const d of [".obsidian", "Library", "Journal", "Personal/Money/Accounts"]) mkdirSync(join(vault, d), { recursive: true });
for (const f of ["Library/Voice models.md", "Library/Voice models old draft.md", "Library/Garden plan.md", "Library/Garden budget.md", "Personal/Money/Accounts/Voice bank.md", "Journal/2026-12-01.md"]) writeFileSync(join(vault, f), "text voice garden");
const closed = [join(vault, "Personal/Money/Accounts")];
writeFileSync(join(vault, "Library/Новий.md"), "x"); writeFileSync(join(vault, "Library/Їжак.md".normalize("NFD")), "x"); writeFileSync(join(vault, "Library/Café.md".normalize("NFD")), "x");
check("notes: Ukrainian and accented names are found, however they are typed or stored",
  (await findNotes(vault, "новий", closed)).one?.endsWith(".md") && (await findNotes(vault, "Їжак", closed)).one != null
  && (await findNotes(vault, "café", closed)).one != null && (await findNotes(vault, "cafe", closed)).one != null);
check("notes: an exact name wins, closed notes never match", (await findNotes(vault, "voice models", closed)).one?.endsWith("Voice models.md") && (await findNotes(vault, "voice bank", closed)).all.length === 0);
{
  check("system: sizes and battery read", bytes("896M") === 896 * 1024 ** 2 && bytes("7504K+") === 7504 * 1024 && bytes("1.5G") === 1.5 * 1024 ** 3
    && JSON.stringify(parseBattery("Now drawing from 'Battery Power'\n -InternalBattery-0 (id=1)\t42%; discharging; 3:12 remaining present: true")) === JSON.stringify({ percent: 42, onPower: false, state: "discharging", remaining: "3:12" }));
  const me = 501, ps = parsePs([
    "  1     0   0  27000 /sbin/launchd", " 10     1 501 900000 /Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    " 11    10 501 400000 /Applications/Google Chrome.app/Contents/Frameworks/Google Chrome Framework.framework/Helpers/Google Chrome Helper (Renderer).app/Contents/MacOS/Google Chrome Helper (Renderer)",
    " 20     1 501  50000 /System/Library/CoreServices/Finder.app/Contents/MacOS/Finder", " 30     1  88 800000 /System/Library/PrivateFrameworks/SkyLight.framework/Resources/WindowServer",
    " 40     1 501  70000 /Users/x/Buddy.app/Contents/MacOS/Buddy", " 41    40 501  60000 /opt/homebrew/bin/node",
    " 50     1 501 300000 /opt/homebrew/bin/node", " 51     1 501 200000 /opt/homebrew/bin/node", " 60     1 501  10000 /usr/libexec/trustd",
    " 70     1 501  90000 /Users/x/bin/render-job"].join("\n"));
  const top = parseTop("PID %CPU MEM POWER\n10 1.0 1G 1.0\nPID  %CPU MEM    POWER\n10   55.0 2G   60.1\n11   20.0 900M 20.0\n30   12.0 896M 12.0\n70   80.0 90M+ 80.0\n");
  const gpu = new Map([...parseGpu('"IOUserClientCreator" = "pid 11, Google Chrome He"\n"AppUsage" = ({"API"="Metal","accumulatedGPUTime"=300000000},{"API"="Metal","accumulatedGPUTime"=200000000})')]);
  const groups = groupProcesses(ps, top, gpu, { uid: me, own: ownTree(ps, [40]) });
  const g = name => groups.find(x => x.name === name);
  check("system: helpers count as their app", g("Google Chrome")?.processes.length === 2 && g("Google Chrome").cpu === 75 && g("Google Chrome").gpu === 50 && g("Google Chrome").locked === null);
  check("system: macOS, others' and its own processes are locked", Boolean(g("Finder").locked && g("WindowServer").locked && g("launchd").locked && g("trustd").locked && g("Buddy").locked)
    && g("node").processes.find(p => p.pid === 41).locked === "this is the assistant itself" && g("node").locked === null);
  check("system: ranked by what was asked", heaviest(groups, "cpu", 1)[0].name === "render-job" && heaviest(groups, "memory", 1)[0].name === "Google Chrome");
  const refused = which => { try { quitPlan(groups, which); return false; } catch { return true; } };
  check("quit: refuses macOS, the assistant and ambiguous names", refused("Finder") && refused("WindowServer") && refused("Buddy") && refused("41") && refused("node") && refused("Nothing Here"));
  const chrome = quitPlan(groups, "google chrome"), job = quitPlan(groups, "70", true), lone = quitPlan(groups, "50");
  check("quit: an app by name, a process by pid; the card says what is lost", chrome.bundle === "/Applications/Google Chrome.app" && chrome.pids.length === 2 && /may ask to save/.test(chrome.card)
    && job.pids.join() === "70" && job.force && /will be lost/.test(job.card) && lone.pids.join() === "50");
  const { samePlan } = await import("../system-tools.mjs");
  const approved = { pids: [10, 11], starts: { 10: "Wed Dec  2 09:00:00 2026", 11: "Wed Dec  2 09:00:01 2026" } };
  check("quit: only the processes the card showed, started when they were", samePlan(approved, { pids: [11, 10] }, approved.starts)
    && !samePlan(approved, { pids: [10, 11] }, { ...approved.starts, 11: "Wed Dec  2 10:00:00 2026" }) && !samePlan(approved, { pids: [10, 12] }, approved.starts)
    && !samePlan(null, { pids: [10] }, approved.starts) && !/processor/.test(chrome.card) && chrome.paths.length === 2);
  check("quit: always asks; status never does", alwaysAsk.has("mcp__mac__quit_process") && !preApproved.includes("mcp__mac__quit_process") && preApproved.includes("mcp__mac__system_status"));
}
rmSync(box, { recursive: true, force: true }); rmSync(vault, { recursive: true, force: true });
console.log(JSON.stringify({ failures }));
process.exit(failures ? 1 : 0);
