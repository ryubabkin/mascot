// Its notes about the user: the NOTES: block at the end of a compaction's summary becomes notes.md. Whether
// a conversation may give notes at all (nothing private read) is decided in createBridge (bridge.mjs, takeNotes).
import { mkdirSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { readNotes, cleanNotes, notesFile } from "./config.mjs";

const here = p => fileURLToPath(new URL(p, import.meta.url));

// A path for the shell, in single quotes.
const shellQuote = p => `'${String(p).replace(/'/g, "'\\''")}'`;
// The PreCompact hook that gives the compaction COMPACT.md (the hook's output is the compaction's instructions).
export const compactHook = () => ({ type: "command", command: `cat ${shellQuote(here("../assistant/prompts/COMPACT.md"))}` });

// The notes from a summary, written to notes.md in the folder: the lines new to it, or nothing when there were none
// to write. A summary with no block leaves the file as it was.
export function notesFrom(summary, notesHome) {
  // The summary may close with its own tag after the block.
  const block = String(summary ?? "").split(/^\s*NOTES:\s*$/m)[1]?.split(/<\/summary>/)[0];
  if (block === undefined) { process.stderr.write("notes: the compaction's summary had no NOTES: block (its instructions may not have reached it)\n"); return null; }
  const lines = cleanNotes(block);
  if (!lines.length) return null;
  const before = readNotes(notesHome);
  try { mkdirSync(notesHome, { recursive: true }); writeFileSync(notesFile(notesHome), lines.join("\n") + "\n", { mode: 0o600 }); } catch (e) { process.stderr.write(`notes: ${e.message}\n`); return null; }
  return lines.filter(l => !before.includes(l));
}
