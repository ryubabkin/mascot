// Its notes about the user: the NOTES: block at the end of a compaction's summary becomes notes.md. Whether
// a conversation may give notes at all (nothing private read) is decided in createBridge (bridge.mjs, takeNotes).
import { existsSync, mkdirSync, readFileSync, realpathSync, renameSync, rmSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { createHash, randomUUID } from "node:crypto";
import { dirname, join } from "node:path";
import { readNotes, cleanNotes, notesFile, notesLimits } from "./config.mjs";

const here = p => fileURLToPath(new URL(p, import.meta.url));

// A path for the shell, in single quotes.
const shellQuote = p => `'${String(p).replace(/'/g, "'\\''")}'`;
// The PreCompact hook that gives the compaction COMPACT.md (the hook's output is the compaction's instructions).
export const compactHook = () => ({ type: "command", command: `cat ${shellQuote(here("../assistant/prompts/COMPACT.md"))}` });

// Keep notes.md as the source of truth for Settings, including deletions. The
// index contains no note text. Edited and unrecorded lines stay local; lines from before there was an index
// (1.6.1 and older) went to every cloud conversation already, so they count as cloud (the maintainer's decision).
const indexFile = home => join(home, "note-origins.json");
const staging = home => join(home, ".memory-writes");
// Never expose the backing files through tools. The model sees the filtered view.
// The same list whether or not the files exist yet: it is part of a session's policy, and a
// change there starts the conversation again (the first notes written must not).
export function memoryPaths(home) {
  let real = home;
  try { real = realpathSync(home); } catch { /* absent */ }
  const files = folder => [notesFile(folder), indexFile(folder), staging(folder)];
  const paths = new Set([...files(home), ...files(real)]);
  for (const path of files(home)) try { paths.add(realpathSync(path)); } catch { /* absent */ }      // a file linked elsewhere
  return [...paths];
}
const id = line => createHash("sha256").update(line).digest("hex");
function origins(home) {
  try {
    const data = JSON.parse(readFileSync(indexFile(home), "utf8"));
    if (data?.version === 1 && data.lines && typeof data.lines === "object") return data.lines;
  } catch (error) {
    // No index and nothing ever written through it (no staging folder): notes from before there was one.
    // An index gone after that (damaged, deleted) leaves everything local.
    if (error.code === "ENOENT" && !existsSync(staging(home))) return Object.fromEntries(readNotes(home).map(line => [id(line), "cloud"]));
  }
  return {};
}

export function notesFor(home, engine) {
  const lines = readNotes(home);
  if (engine === "local") return lines;
  const source = origins(home);
  return lines.filter(line => source[id(line)] === "cloud");
}

function atomic(file, data) {
  const directory = staging(dirname(file));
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
  const before = cleanNotes(raw), source = origins(home);
  const original = raw.split(/\r?\n/).filter(line => line.trim());
  if (original.length !== before.length || original.some((line, i) => line !== before[i])) {
    throw new Error("Cannot rewrite notes without losing text.");
  }
  let kept = before.filter(line => append || source[id(line)] !== engine);
  const fresh = [...new Set(lines)].filter(line => !kept.includes(line));
  // Full: the oldest unrecorded lines make room first (not one being written again), then this engine's oldest
  // lines, then the new lines are cut to what fits: the other engine's notes are never dropped for this one's.
  for (const mine of [l => !["cloud", "local"].includes(source[id(l)]) && !lines.includes(l), l => source[id(l)] === engine])
    while (kept.length + fresh.length > notesLimits.lines) { const i = kept.findIndex(mine); if (i < 0) break; kept.splice(i, 1); }
  const next = [...kept, ...fresh.slice(0, Math.max(0, notesLimits.lines - kept.length))];
  const entries = Object.fromEntries(next.map(line => [id(line),
    before.includes(line) ? source[id(line)] ?? "unknown" : engine]));
  mkdirSync(home, { recursive: true });
  // Drop stale permissions before writing. A crash can only narrow visibility.
  const retained = Object.fromEntries(kept.map(line => [id(line), entries[id(line)]]));
  const index = lines => JSON.stringify({ version: 1, lines });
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
  const source = origins(home);
  delete source[id(line)];
  atomic(indexFile(home), JSON.stringify({ version: 1, lines: source }));
  atomic(file, remaining.join("\n"));
  return true;
}

export function notesFrom(summary, notesHome, engine) {
  const block = String(summary ?? "").split(/^\s*NOTES:\s*$/m)[1]?.split(/<\/summary>/)[0];
  if (block === undefined) { process.stderr.write("notes: the compaction's summary had no NOTES: block (its instructions may not have reached it)\n"); return null; }
  const lines = cleanNotes(block);
  if (!lines.length) return null;
  try { return saveNotes(notesHome, engine, lines); }
  catch { process.stderr.write("notes: could not save summary safely\n"); return null; }
}
