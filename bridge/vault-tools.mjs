// The Obsidian vault is the assistant's main space. These tools write only to today's daily note
// and to the assistant's own folder. Its own folder is its own: it makes,
// changes, moves and deletes there without a card; the rest of the vault is read-only to its file tools.
import { expand } from "./shared.mjs";
import { saveNotes } from "./notes.mjs";
import { dailyFolder, readNotes, cleanNotes, notesLimits } from "./config.mjs";
import { appendFileSync, existsSync, lstatSync, mkdirSync, readFileSync, realpathSync, writeFileSync } from "node:fs";
import { readFile, readdir, stat } from "node:fs/promises";
import { execFile } from "node:child_process";
import { promisify } from "node:util";
import { basename, dirname, isAbsolute, join, relative, resolve, sep } from "node:path";

const secretLike = /(-----BEGIN [A-Z ]*PRIVATE KEY|\bsk-[A-Za-z0-9_-]{20,}|\bgh[pousr]_[A-Za-z0-9]{20,}|\bhf_[A-Za-z0-9]{20,}|\bAKIA[0-9A-Z]{16}\b|(password|passwd|api[_-]?key|secret|token)\s*[:=]\s*\S{6,})/i;
const today = () => new Date().toLocaleDateString("sv-SE");

function refuseSecrets(text) {
  if (secretLike.test(text)) throw new Error("That looks like a password or key. Secrets are never saved to the notes.");
}

// The assistant's folder must be a real folder: a symlink could lead somewhere closed.
function folderIn(vault, folder, ...more) {
  let path = vault;
  for (const part of [folder, ...more]) {
    path = join(path, part);
    if (!existsSync(path)) mkdirSync(path);
    if (lstatSync(path).isSymbolicLink()) throw new Error(`${part} is a link: refusing to write through it.`);
  }
  return path;
}

// The properties a new note starts with, from the settings file's "properties" (none by default): each value as
// written, with {date} as today's date. Keys and values are kept to one plain line each.
// A value that isn't plain words is quoted, and a list stays a list, so the YAML always means what was written.
export function frontmatter(props, day) {
  const one = v => { const s = String(v ?? "").replace(/[\r\n]+/g, " ").replaceAll("{date}", day).trim();
    return /^[\p{L}\p{N}][\p{L}\p{N} _.\/-]*$/u.test(s) ? s : JSON.stringify(s); };
  const rows = Object.entries(props && typeof props === "object" && !Array.isArray(props) ? props : {})
    .map(([k, v]) => [String(k).replace(/[^\p{L}\p{N}_ -]/gu, "").trim(), Array.isArray(v) ? `[${v.map(one).join(", ")}]` : v && typeof v === "object" ? "" : one(v)])
    .filter(([k, v]) => /^[\p{L}\p{N}]/u.test(k) && v !== "");
  return rows.length ? `---\n${rows.map(([k, v]) => `${k}: ${v}`).join("\n")}\n---\n` : "";
}

// Appends "## HH:MM title" and the text to today's daily note, in the folder Obsidian's daily notes
// use (the configured folder if it isn't set, or if this is a plain folder), as the vault's own note command does. Made here, so nothing outside
// this repository is needed.
export async function takeNote(vault, { title, text }, daily = "Notes", props = {}) {
  refuseSecrets(`${title}\n${text}`);
  const body = String(text).trim();
  if (!body) throw new Error("There is nothing to note.");
  const folder = dailyFolder(vault, daily);
  const now = new Date(), day = now.toLocaleDateString("sv-SE"), time = now.toTimeString().slice(0, 5);
  const path = join(folderIn(vault, ...folder.split("/")), `${day}.md`);
  if (existsSync(path) && lstatSync(path).isSymbolicLink()) throw new Error("Today's note is a link: refusing to write through it.");
  if (!existsSync(path)) writeFileSync(path, frontmatter(props, day));
  const old = readFileSync(path, "utf8"), heading = `## ${time}` + (title?.trim() ? ` ${title.replace(/\s+/g, " ").trim().slice(0, 80)}` : "");
  appendFileSync(path, `${!old || old.endsWith("\n\n") ? "" : old.endsWith("\n") ? "\n" : "\n\n"}${heading}\n\n${body}\n`);
  return `added to ${folder}/${day}.md under "${heading.slice(3)}"`;
}

// What the user asks it to remember: one line in its notes (notes.md in the app's folder).
export function remember(notesFolder, { fact }, engine = "local") {
  const line = cleanNotes(String(fact ?? "").replace(/\s+/g, " "))[0];
  if (!line) throw new Error("There is nothing to remember.");
  refuseSecrets(line);
  const now = readNotes(notesFolder);
  if (now.includes(line)) {
    saveNotes(notesFolder, engine, [line], true);
    return "That is in your notes already.";
  }
  if (now.length >= notesLimits.lines) throw new Error("Your notes are full: the user can delete lines in Settings.");
  saveNotes(notesFolder, engine, [line], true);
  return "Saved to your notes in Settings.";
}

export function saveDocument(vault, folder, { title, markdown }, props = {}) {
  refuseSecrets(`${title}\n${markdown}`);
  const name = title.replace(/[\\/:*?"<>|#^\[\]]/g, " ").replace(/\s+/g, " ").trim().replace(/^\.+/, "").slice(0, 100);
  if (!name) throw new Error("The document needs a title.");
  const file = join(folderIn(vault, folder, "Documents"), `${name}.md`);
  // "wx" refuses to replace an existing note.
  try { writeFileSync(file, `${frontmatter(props, today()).replace(/\n$/, "\n\n")}# ${name}\n\n${markdown.trim()}\n`, { flag: "wx" }); }
  catch (e) { throw e.code === "EEXIST" ? new Error(`A document called "${name}" already exists. Pick another title.`) : e; }
  return `Saved as ${folder}/Documents/${name}.md`;
}

// Where a path really is: the nearest part that exists, with its links followed, and the rest as given. Null when a
// part is a link that leads nowhere (a write through it would land wherever it points). Compared without case and in one
// Unicode form, as the Mac's file system does.
function realPlace(path) {
  let head = resolve(path), rest = [];
  for (;;) {
    try { lstatSync(head); break; } catch { /* not there: look one level up */ }
    const up = dirname(head); if (up === head) break;
    rest.unshift(basename(head)); head = up;
  }
  try { head = realpathSync(head); } catch { return null; }
  return join(head, ...rest).normalize("NFC").toLowerCase();
}
// The path of a place inside the folder, after links are followed and without case (for the steering check).
const within = (place, folder) => realPlace(place).slice(realPlace(folder).length + 1);
// Whether the place is inside the folder (not the folder itself), after links are followed.
function inside(place, folder) {
  const at = realPlace(place), root = realPlace(folder);
  return Boolean(at && root && at.startsWith(root + sep));
}
// The assistant's own folder: a plain name, and not a link (writing through it could reach anywhere).
function ownRoot(vault, folder) {
  if (typeof folder !== "string" || !/^[^/\\.][^/\\]*$/.test(folder)) return null;
  const own = join(vault, folder);
  try { if (lstatSync(own).isSymbolicLink()) return null; } catch { /* not made yet: it is made on the first write */ }
  return own;
}
// Files in its own folder that would steer an agent, or are hidden: these still show a card.
const steering = /(^|\/)(\.[^/]*|claude(\.local)?\.md|agents\.md)(\/|$)/i;
const written = input => [input?.content, input?.new_string, ...(Array.isArray(input?.edits) ? input.edits.map(e => e?.new_string) : []), input?.new_source]
  .filter(t => typeof t === "string").join("\n");

// What a file tool may do with a path in the notes folder: "allow" in its own folder (no card), "deny" anywhere
// else in the notes folder (daily notes, the board and moving notes have tools of their own), null otherwise (the
// usual card): outside the notes folder, a hidden or instruction file in its own folder, or text that looks like a
// secret. A relative path is where the tool would put it: from the working folder. A move of a note is free only from
// and to its own folder.
export const fileTools = new Set(["Edit", "Write", "MultiEdit", "NotebookEdit"]);
export function ownWrite(name, input, { vault, folder, cwd = vault }) {
  const own = ownRoot(vault, folder);
  if (fileTools.has(name)) {
    const path = String(input?.file_path ?? input?.notebook_path ?? "");
    if (!path) return null;
    const place = isAbsolute(path) ? path : join(cwd, path);
    if (own && inside(place, own)) {
      return steering.test(within(place, own)) || secretLike.test(written(input)) ? null : "allow";
    }
    return inside(place, vault) ? "deny" : null;
  }
  if (name === "mcp__mac__move_note" && own) {
    const at = p => join(vault, String(p ?? ""));
    const ok = p => inside(at(p), own) && !steering.test(within(at(p), own));
    return ok(input?.from) && ok(input?.to) ? "allow" : null;
  }
  return null;
}
export const readOnlyVault = folder => `The notes folder is read-only for you outside your own folder ${folder}/. Write daily notes with take_note, the board with its tools, and anything of your own in ${folder}/. Do not retry or work around it.`;

// Deletes a file or folder in its own folder: macOS's own Trash takes it (Put Back works), so the user can still bring
// it back. `trash` is macOS's command; tests pass their own.
const macTrash = place => promisify(execFile)("/usr/bin/trash", [place], { timeout: 15000 })
  .catch(e => { throw new Error(`The Trash didn't take it: ${(e.stderr || e.message).trim()}`); });
export async function trashOwn(vault, folder, { path }, trash = macTrash) {
  const own = ownRoot(vault, folder), place = join(vault, String(path ?? ""));
  if (!own || !inside(place, own)) throw new Error(`Only things in your own folder ${folder}/ can be deleted.`);
  let there = true; try { lstatSync(place); } catch { there = false; }
  if (!there) throw new Error(`There is nothing at ${path}.`);
  await trash(place);
  return `Moved ${relative(vault, place)} to the Trash.`;
}

// Notes their owner has marked as not for agents.
export function isPrivateNote(text) {
  const front = /^---\n([\s\S]*?)\n---/.exec(text)?.[1] ?? "";
  return /^agent-access:\s*["']?(none|false)\b/mi.test(front) || /^(searchable|index):\s*["']?false\b/mi.test(front);
}

// A search over the whole vault. It is the assistant's own: the shared vault.py search keeps the
// user's narrower rules for other agents. Closed places, linked and hidden files, and notes marked
// "agent-access: none" or "searchable: false" are left out.
// names: only notes with a word in their name, whose text is then read just for the "agent-access" mark. Read a few
// files at a time without blocking the helper, so words being streamed meanwhile keep coming. A note that can't be
// read is left out.
export async function searchVault(vault, terms, closed, limit = 15, { names = false } = {}) {
  const root = realpathSync(vault);
  const shut = closed.map(c => expand(c)).map(c => {
    const inside = c.startsWith(vault + "/") ? join(root, c.slice(vault.length + 1)) : c;
    return inside.normalize("NFC").toLowerCase();   // the Mac's file system ignores case
  });
  const isShut = path => { const p = path.normalize("NFC").toLowerCase(); return shut.some(c => p === c || p.startsWith(c + sep)); };
  // Names and words are compared without case or marks, so "новий" finds "Новий план" and "cafe" finds "Café",
  // however the name was stored (the Mac's file names are often decomposed).
  const fold = s => s.normalize("NFD").replace(/\p{M}/gu, "").toLowerCase();
  const wanted = terms.map(fold).filter(Boolean);
  const found = [], notes = [];
  const walk = async dir => {
    let entries; try { entries = await readdir(dir, { withFileTypes: true }); } catch (e) { if (dir === root) throw e; return; }
    for (const entry of entries) {
      const path = join(dir, entry.name);
      if (entry.name.startsWith(".") || entry.isSymbolicLink() || isShut(path)) continue;
      if (entry.isDirectory()) { await walk(path); continue; }
      if (entry.name.endsWith(".md") && (!names || wanted.some(t => fold(entry.name).includes(t)))) notes.push([path, fold(entry.name)]);
    }
  };
  await walk(root);
  const look = async ([path, name]) => {
    let text, time; try { [text, { mtimeMs: time }] = await Promise.all([readFile(path, "utf8"), stat(path)]); } catch { return; }
    if (isPrivateNote(text)) return;
    const body = names ? "" : fold(text);
    let matched = 0, score = 0;
    for (const term of wanted) {
      const inName = name.split(term).length - 1, inBody = body.split(term).length - 1;
      if (inName || inBody) matched++;
      score += 5 * inName + inBody;
    }
    if (!matched) return;
    const hits = names ? [] : text.split("\n").filter(l => wanted.some(t => fold(l).includes(t))).slice(0, 3).map(l => l.trim().slice(0, 200));
    found.push({ path: relative(root, path), matched, score, time, hits });
  };
  for (let i = 0; i < notes.length; i += 16) await Promise.all(notes.slice(i, i + 16).map(look));
  found.sort((a, b) => b.matched - a.matched || b.score - a.score || b.time - a.time);
  return found.slice(0, limit);
}

