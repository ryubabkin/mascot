// Its notes about the user: the NOTES: block at the end of a compaction's summary becomes notes.md. Whether
// a conversation may give notes at all (nothing private read) is decided in createBridge (bridge.mjs, takeNotes).
import { shellWord } from "./shared.mjs";
import { storage } from "./storage.mjs";
import { existsSync, mkdirSync, readFileSync, realpathSync, renameSync, rmSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { createHash, randomUUID } from "node:crypto";
import { dirname, join } from "node:path";
import { readNotes, cleanNotes, notesFile, notesLimits } from "./config.mjs";

const here = p => fileURLToPath(new URL(p, import.meta.url));

// The PreCompact hook that gives the compaction COMPACT.md (the hook's output is the compaction's instructions).
export const compactHook = () => ({ type: "command", command: `cat ${shellWord(here("../assistant/prompts/COMPACT.md"))}` });

// Keep notes.md as the source of truth for Settings, including deletions. The
// index contains no note text. Edited and unrecorded lines stay local; lines from before there was an index
// (1.6.1 and older) went to every cloud conversation already, so they count as cloud (the maintainer's decision).
const indexFile = home => storage(home, "note-origins.json");
const staging = home => storage(home, ".memory-writes");
// Never expose the backing files through tools. The model sees the filtered view.
// The same list whether or not the files exist yet: it is part of a session's policy, and a
// change there starts the conversation again (the first notes written must not).
export function memoryPaths(home) {
  let real = home;
  try { real = realpathSync(home); } catch { /* absent */ }
  const files = folder => [notesFile(folder), indexFile(folder), staging(folder), join(folder, "Backups"), join(folder, ".restore-v1")];
  const paths = new Set([...files(home), ...files(real)]);
  for (const path of files(home)) try { paths.add(realpathSync(path)); } catch { /* absent */ }      // a file linked elsewhere
  return [...paths];
}
const id = line => createHash("sha256").update(line).digest("hex");
// No deleted text or fingerprint is retained. The random generation invalidates
// even a stale state.json if a crash interrupts the conversation reset.
function metadata(home) {
  try {
    const data = JSON.parse(readFileSync(indexFile(home), "utf8"));
    if (data?.version === 1 && data.lines && typeof data.lines === "object") return {
      legacy: Array.isArray(data.legacy) ? data.legacy : undefined,
      lines: data.lines, generation: typeof data.generation === "string" ? data.generation : "",
      pinned: Array.isArray(data.pinned) ? data.pinned : []
    };
  } catch (error) {
    // No index and nothing ever written through it (no staging folder): notes from before there was one.
    // An index gone after that (damaged, deleted) leaves everything local.
    if (error.code === "ENOENT" && !existsSync(staging(home))) return { lines: Object.fromEntries(readNotes(home).map(line => [id(line), "cloud"])), generation: "", pinned: [] };
  }
  return { lines: {}, generation: null, pinned: [] };
}
export const memoryGeneration = home => metadata(home).generation;

// Preview and automatic writes use the same capacity and protection rules.
// Preserve the order of the proposal but reserve space for every explicit save.
function reconcile(before, { lines, pinned }, engine, proposed) {
  const kept = before.filter(l => lines[id(l)] !== engine);
  const fixed = before.filter(l => lines[id(l)] === engine && pinned.includes(id(l)));
  const fresh = [...new Set(proposed)].filter(l => !kept.includes(l));
  // Legacy unclassified entries make room first. Never evict another engine's notes.
  const needed = new Set([...fixed, ...fresh]).size;
  while (kept.length + needed > notesLimits.lines) {
    const i = kept.findIndex(l => !["cloud", "local"].includes(lines[id(l)]) && !proposed.includes(l));
    if (i < 0) break;
    kept.splice(i, 1);
  }
  let room = notesLimits.lines - kept.length - fixed.length;
  const accepted = fresh.filter(l => fixed.includes(l) || room-- > 0);
  return { kept, accepted: [...accepted, ...fixed.filter(l => !fresh.includes(l))] };
}
export function preserveRequests(home, engine, proposed) {
  return reconcile(readNotes(home), metadata(home), engine, proposed).accepted;
}

export function notesFor(home, engine) {
  const lines = readNotes(home);
  if (engine === "local") return lines;
  const source = metadata(home).lines;
  return lines.filter(line => source[id(line)] === "cloud");
}

// Deduplicate prompt text only after applying engine visibility. Preserve
// the first spelling, case, numbers, punctuation and every stored line.
export function contextNotes(home, engine) {
  const seen = new Set();
  return notesFor(home, engine).filter(line => {
    const key = line.normalize("NFC");
    if (seen.has(key)) return false;
    seen.add(key);
    return true;
  });
}

function atomic(file, data) {
  const directory = join(dirname(file), ".memory-writes");
  mkdirSync(directory, { recursive: true, mode: 0o700 });
  const tmp = join(directory, randomUUID());
  try {
    writeFileSync(tmp, data, { mode: 0o600, flag: "wx" });
    renameSync(tmp, file);
  } finally { rmSync(tmp, { force: true }); }
}

// Replace only this engine's own entries. Older unclassified notes stay
// untouched. Never promote an existing local line when a cloud summary repeats it.
export function saveNotes(home, engine, lines, append = false) {
  if (!["cloud", "local"].includes(engine)) throw new Error("Unknown notes origin");
  // A read error must never turn a partial or inaccessible file into an empty one.
  let raw = "";
  try { raw = readFileSync(notesFile(home), "utf8"); }
  catch (error) { if (error.code !== "ENOENT") throw error; }
  const before = cleanNotes(raw), { lines: source, pinned, generation, legacy = before.map(id) } = metadata(home);
  const original = raw.split(/\r?\n/).filter(line => line.trim());
  if (original.length !== before.length || original.some((line, i) => line !== before[i])) {
    throw new Error("Cannot rewrite notes without losing text.");
  }
  const { kept, accepted } = append
    ? { kept: before, accepted: [...new Set(lines)].filter(l => !before.includes(l)) }
    : reconcile(before, { lines: source, pinned }, engine, lines);
  const next = [...kept, ...accepted];
  if (next.length > notesLimits.lines) throw new Error("Your notes are full.");
  const entries = Object.fromEntries(next.map(line => [id(line),
    before.includes(line) ? source[id(line)] ?? "unknown" : engine]));
  mkdirSync(home, { recursive: true });
  // Drop stale permissions before writing. A crash can only narrow visibility.
  const retained = Object.fromEntries(kept.map(line => [id(line), entries[id(line)]]));
  const pins = next.filter(l => pinned.includes(id(l)) ||
    (append && entries[id(l)] === engine && lines.includes(l))).map(id);
  // Old indexes have no source-folder history. Preserve only surviving
  // fingerprints, including after a cleanup or a staged write.
  const index = lines => JSON.stringify({ version: 1, lines, pinned: pins,
    legacy: legacy.filter(key=>Object.hasOwn(lines,key)), generation: generation ?? randomUUID() });
  atomic(indexFile(home), index(retained));
  atomic(notesFile(home), next.join("\n") + "\n");
  atomic(indexFile(home), index(entries));
  return next.filter(line => !before.includes(line));
}

// Called only by the bridge, the writer of notes.md.
export function deleteNote(home, line) {
  if (!String(line ?? "").trim()) return false;
  const file = notesFile(home);
  const raw = readFileSync(file, "utf8");
  const lines = raw.split("\n");
  const remaining = lines.filter(value => value.trim() !== String(line).trim());      // Settings shows lines trimmed
  if (remaining.length === lines.length) return false;
  const { lines: source, pinned, legacy = cleanNotes(raw).map(id) } = metadata(home);
  delete source[id(line)];
  const existing = new Set(cleanNotes(remaining.join("\n")).map(id));
  atomic(indexFile(home), JSON.stringify({ version: 1, lines: source,
    legacy: legacy.filter(key=>existing.has(key)), pinned: pinned.filter(key => key !== id(line)), generation: randomUUID() }));
  atomic(file, remaining.join("\n"));
  return true;
}

// also: lines written since the summary was asked for; they stay.
export function notesFrom(summary, notesHome, engine, also = []) {
  const block = String(summary ?? "").split(/^\s*NOTES:\s*$/m)[1]?.split(/<\/summary>/)[0];
  if (block === undefined) { process.stderr.write("notes: the compaction's summary had no NOTES: block (its instructions may not have reached it)\n"); return null; }
  const lines = cleanNotes(block);
  if (!lines.length) return null;
  try { return saveNotes(notesHome, engine, [...lines, ...also]); }
  catch { process.stderr.write("notes: could not save summary safely\n"); return null; }
}
