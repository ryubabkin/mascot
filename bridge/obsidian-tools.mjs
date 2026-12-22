// A few actions of the Obsidian command-line tool, which needs the running app. It runs here, outside
// the sandbox, so it is held to a fixed list: no other command, plugin command or code can be reached,
// what goes in must be a path in the vault, and what comes out is cleared of closed places.
import { execFile } from "node:child_process";
import { existsSync, linkSync, lstatSync, readFileSync, realpathSync, renameSync, statSync, unlinkSync } from "node:fs";
import { basename, dirname, extname, join } from "node:path";
import { promisify } from "node:util";
import { isClosed } from "./mac-tools.mjs";
import { isPrivateNote, searchVault } from "./vault-tools.mjs";

export const reading = ["backlinks", "links", "orphans", "deadends", "unresolved", "bases", "base_query"];
const needsPath = new Set(["backlinks", "links", "base_query"]);
export const most = 200, rowsLongest = 16000;      // a table stays in the conversation and is read again with every later step

export const obsidianRunner = program => async args => {
  const { stdout } = await promisify(execFile)(program, args, { timeout: 30000, maxBuffer: 8 * 1024 * 1024 });
  return stdout;
};

export function createObsidian({ vault, closed, run, areas = [] }) {
  const root = () => realpathSync(vault);

  // May the assistant know about this path in the vault?
  function visible(rel) {
    if (typeof rel !== "string" || !rel || rel.split("/").some(p => p.startsWith("."))) return false;
    const full = join(root(), rel);
    if (isClosed(full, closed)) return false;
    try { return !(rel.endsWith(".md") && statSync(full).isFile() && isPrivateNote(readFileSync(full, "utf8"))); }
    catch { return true; }
  }

  // A path as the model gives it: inside the vault, not hidden, not closed, and not through a link.
  function inside(path, what) {
    const rel = String(path ?? "").trim();
    if (!rel || rel.startsWith("/") || rel.startsWith("~") || /[\u0000-\u001f\\]/.test(rel) || rel.split("/").some(p => !p || p.startsWith(".")))
      throw new Error(`${what} must be a path inside the notes folder, such as "Folder/Note.md".`);
    let at = root();
    for (const part of rel.split("/")) {
      at = join(at, part);
      let info; try { info = lstatSync(at); } catch { break; }
      if (info.isSymbolicLink()) throw new Error(`${what} goes through a link, which isn't followed.`);
    }
    if (!visible(rel)) throw new Error(`${what} is closed to the assistant.`);
    return rel;
  }

  const existing = (path, what) => {
    const rel = inside(path, what);
    try { if (statSync(join(root(), rel)).isFile()) return rel; } catch { /* reported below */ }
    throw new Error(`There is no file "${rel}" in the notes folder.`);
  };

  async function ask(command, ...params) {
    let out;
    try { out = await run([`vault=${basename(vault)}`, command, ...params]); }
    catch (e) { out = `Error: ${e.stderr?.trim() || e.message}`; }
    // The tool ends normally even when it fails, so the text has to be read.
    if (/unable to find Obsidian/i.test(out)) throw new Error("Obsidian isn't running. Open it, then try again.");
    if (/^(Error:|Vault not found)/.test(out)) throw new Error(out.trim().slice(0, 300));
    return out.trim();
  }

  const lines = out => out.split("\n").map(l => l.trim()).filter(Boolean);
  const rows = out => { try { const r = JSON.parse(out); return Array.isArray(r) ? r : []; } catch { return []; } };
  const listed = list => !list.length ? "Nothing found."
    : list.slice(0, most).join("\n") + (list.length > most ? `\n(${list.length - most} more not shown)` : "");
  // Answers such as "No links found." are passed on; anything else must be a visible path.
  const paths = out => /^No [\w\s-]+(found)?\.?$/i.test(out) ? [] : lines(out).filter(visible);

  async function read({ action, path }) {
    if (!reading.includes(action)) throw new Error("That Obsidian action isn't available.");
    const rel = needsPath.has(action) ? existing(path, "The path") : null;
    if (action === "base_query" && extname(rel) !== ".base") throw new Error("A Bases query needs a .base file.");
    if (action === "links" || action === "orphans" || action === "deadends") return listed(paths(await ask(action, ...(rel ? [`path=${rel}`] : []))));
    if (action === "bases") return listed(paths(await ask("bases")));
    if (action === "backlinks") return listed(rows(await ask("backlinks", `path=${rel}`, "format=json")).map(r => r.file).filter(visible));
    if (action === "unresolved") {
      // A missing link's name is shown only if a note that may be read holds it.
      return listed(rows(await ask("unresolved", "verbose", "format=json")).flatMap(r => {
        const sources = String(r.sources ?? "").split(", ").filter(visible);
        return sources.length ? [`${r.link}  (in ${sources.slice(0, 5).join(", ")})`] : [];
      }));
    }
    // A row with no path can't be checked, so it is left out.
    const table = rows(await ask("base:query", `path=${rel}`, "format=json")).filter(r => visible(r.path)).map(r => JSON.stringify(r).slice(0, 500));
    let size = 0; const fits = table.slice(0, most).filter(r => (size += r.length + 1) <= rowsLongest);
    return !table.length ? "Nothing found." : fits.join("\n") + (table.length > fits.length ? `\n(${table.length - fits.length} more rows not shown: narrow the base's filter, or read a note)` : "");
  }

  // Areas, from the settings file (none by default): folders whose notes stay inside them. An entry is a folder path,
  // "*" standing for any one folder ("Work/*": each folder in Work is an area of its own); a copy of the top folder
  // ("Private 1" beside "Private") is the same area.
  // The longest entry wins; a note right in the folder an entry's "*" stands under belongs to that folder.
  const fold = s => String(s).normalize("NFC").toLowerCase();
  const wanted = (Array.isArray(areas) ? areas : []).map(e => fold(e).split("/").filter(Boolean)).filter(w => w.length).sort((a, b) => b.length - a.length);
  function area(rel) {
    const parts = fold(rel).split("/"), folders = parts.slice(0, -1);
    const same = (w, i) => w === "*" || (i === 0 ? folders[0]?.startsWith(w) && !/[\p{L}\p{N}]/u.test(folders[0].charAt(w.length)) : folders[i] === w);
    for (const want of wanted) {
      if (folders.length >= want.length && want.every(same)) return want.map((w, i) => w === "*" ? folders[i] : w).join("/");
      if (want.at(-1) === "*" && folders.length === want.length - 1 && want.slice(0, -1).every(same)) return want.slice(0, -1).join("/");
    }
    return "open";
  }

  // Moves or renames one file. In a vault with the Obsidian app's command-line tool, Obsidian does it, so that links
  // to it are updated; otherwise the file is renamed here, and the result says how many other notes mention its old
  // name (closed places left out), whose links stay as they were.
  async function move({ from, to }, { viaApp = true } = {}) {
    const source = existing(from, "The file to move"), target = inside(to, "The new path");
    if (extname(target).toLowerCase() !== extname(source).toLowerCase()) throw new Error("The new path must be the whole file name, with the same ending.");
    if ([source, target].some(p => /^(agents|claude)\.md$/i.test(basename(p)))) throw new Error("Instruction files aren't moved or renamed.");
    if (area(source) !== "open" && area(source) !== area(target)) throw new Error("Notes in this folder stay in it (an area set in the settings file).");
    const full = join(root(), target), caseOnly = source.toLowerCase() === target.toLowerCase();
    if (!caseOnly && existsSync(full)) throw new Error("Something is already at the new path. Nothing is replaced.");
    if (!existsSync(dirname(full))) throw new Error("The destination folder doesn't exist.");
    if (!viaApp) {
      const from = join(root(), source);
      // Never over another file: a case-only rename only where both names are the same file, else a link that fails
      // if anything is there by now, then the old name goes.
      if (caseOnly) {
        if (existsSync(full) && statSync(full).ino !== statSync(from).ino) throw new Error("Something is already at the new path. Nothing is replaced.");
        renameSync(from, full);
      } else {
        try { linkSync(from, full); } catch (e) { throw e.code === "EEXIST" ? new Error("Something is already at the new path. Nothing is replaced.") : e; }
        unlinkSync(from);
      }
      const stem = basename(source, extname(source));
      if (stem === basename(target, extname(target))) return `Moved ${source} to ${target}. Links by its name still find it.`;
      let others;
      try {
        const same = p => p.normalize("NFC").toLowerCase() === target.normalize("NFC").toLowerCase();
        others = (await searchVault(vault, [`[[${stem}`, `${stem}.md`], closed ?? [], 1000)).filter(r => !same(r.path)).length;
      } catch { return `Moved ${source} to ${target}. Links to its old name in other notes were not counted or updated.`; }
      return `Moved ${source} to ${target}. ` + (others ? `${others >= 1000 ? "1000 or more" : others} other note${others === 1 ? " links" : "s link"} to "${stem}"; those links were not updated.` : `No other note links to "${stem}".`);
    }
    await ask("move", `path=${source}`, `to=${target}`);
    if (!existsSync(full) || (!caseOnly && existsSync(join(root(), source)))) throw new Error("Obsidian didn't move the file.");
    return `Moved ${source} to ${target}. Obsidian updates the links to it.`;
  }

  return { read, move };
}
