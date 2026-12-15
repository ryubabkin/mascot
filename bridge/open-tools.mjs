// Opening links, files and notes. Opening a file can run code, so only plain documents, pictures,
// media and ordinary folders are opened; never apps, scripts, installers or anything in a closed place.
import { execFile } from "node:child_process";
import { realpathSync, statSync } from "node:fs";
import { homedir } from "node:os";
import { basename, extname, join, resolve, sep } from "node:path";
import { promisify } from "node:util";
import { isClosed } from "./mac-tools.mjs";
import { searchVault } from "./vault-tools.mjs";

const home = homedir();
const expand = p => p.replace(/^~(?=$|\/)/, home);
export const systemOpen = target => promisify(execFile)("/usr/bin/open", [target], { timeout: 30000 });

// Not here on purpose: html and svg (they run scripts), macro-enabled Office files, disk images,
// installers, scripts and anything unknown.
export const documentTypes = new Set(("pdf txt md rtf doc docx xls xlsx ppt pptx odt ods odp csv tsv pages numbers key " +
  "png jpg jpeg gif heic webp tiff bmp mp3 m4a wav aiff flac mp4 mov m4v epub json yaml yml log").split(" "));
const bundlesThatAreDocuments = new Set(["pages", "numbers", "key"]);   // Apple documents saved as folders

// ---- Links

export function webLink(address) {
  const text = String(address).trim();
  const url = new URL(/^[a-z][a-z0-9+.-]*:/i.test(text) ? text : `https://${text}`);
  if (url.protocol !== "https:" && url.protocol !== "http:") throw new Error("Only web links can be opened.");
  if (url.username || url.password) throw new Error("A link with a user name or password in it isn't opened.");
  if (!url.hostname.includes(".")) throw new Error("That doesn't look like a web address.");
  return url.href;
}

// ---- Files and folders

// The real path, if it may be opened; otherwise an error saying why.
export function openablePath(path, closed) {
  let real;
  try { real = realpathSync(resolve(expand(path))); } catch { throw new Error("There is no such file."); }
  if (real !== home && !real.startsWith(home + sep)) throw new Error("Only things in your home folder are opened.");
  if (isClosed(real, closed)) throw new Error("That place is closed to the assistant.");
  if (basename(real).startsWith(".") || real.slice(home.length).split(sep).some(p => p.startsWith(".")) || real.startsWith(join(home, "Library") + sep))
    throw new Error("Hidden and system files aren't opened.");
  const type = extname(real).slice(1).toLowerCase(), info = statSync(real);
  if (info.isDirectory()) {
    if (type && !bundlesThatAreDocuments.has(type)) throw new Error("That is a package or an app, not an ordinary folder.");
    return real;
  }
  if (!documentTypes.has(type)) throw new Error(`Files of type "${type || "unknown"}" aren't opened: only documents, pictures and media.`);
  if (info.mode & 0o111) throw new Error("That file is marked as a program.");
  return real;
}

export const noteLink = path => `obsidian://open?path=${encodeURIComponent(path)}`;

const words = s => s.toLowerCase().normalize("NFD").replace(/\p{M}/gu, "").split(/[^\p{L}\p{N}]+/u).filter(Boolean);
const named = (path, wanted) => { const name = words(basename(path, extname(path))); return wanted.every(w => name.includes(w)); };
const exact = (path, wanted) => words(basename(path, extname(path))).join(" ") === wanted.join(" ");
// One clear winner: the only exact name, or else the only name with all the words.
function pick(paths, wanted) {
  const all = paths.filter(p => named(p, wanted)), same = all.filter(p => exact(p, wanted));
  return same.length === 1 ? { one: same[0], all } : all.length === 1 ? { one: all[0], all } : { one: null, all };
}

// Notes whose file name carries all the words. Never returns closed or "agent-access: none" notes.
export function findNotes(vault, title, closed) {
  const wanted = words(title);
  if (!wanted.length) return { one: null, all: [] };
  const rows = searchVault(vault, wanted, closed, 100000).map(r => join(realpathSync(vault), r.path));
  return pick(rows, wanted);
}
