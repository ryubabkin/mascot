// Tidying its notes when idle: once a day at most, after the conversation was closed for quiet, a session
// with no tools on Haiku rewrites notes.md by the same instruction as a compaction's notes (assistant/prompts/COMPACT.md):
// duplicates merged, what no longer matters dropped. A result that would lose more than half the lines is not taken.
import { readFileSync } from "node:fs";
import { askOnce } from "./quiet.mjs";
import { cleanNotes } from "./config.mjs";

const here = p => new URL(p, import.meta.url);
const rules = () => readFileSync(here("../assistant/prompts/COMPACT.md"), "utf8").split("\n\n").slice(1).join("\n\n").trim();
export const instructions = () => `You tidy a small assistant's notes about its user. You get the notes as they stand and today's date, and answer with the notes as they should stand now: one note a line, each a short plain sentence, nothing else.
${rules()}
Use only the supplied list. Drop a plan only once its time has clearly passed. Keep each explicit request to remember verbatim.`;

export function takeTidy(before, answer) {
  // saveNotes removes duplicates. Count the lines that would actually survive.
  const after = [...new Set(cleanNotes(String(answer ?? "").replace(/^\s*-\s*/gm, "")))];
  if (!after.length || after.length * 2 < before.length) return null;
  return after;
}

export function createTidier({ query, claude, cleanEnv, model, patience = 60000 }) {
  return async function tidy(notes) {
    return takeTidy(notes, await askOnce({ query, prompt: `Today: ${new Date().toISOString().slice(0, 10)}.\nThe notes:\n${notes.map(l => "- " + l).join("\n")}`,
      patience, cleanEnv, claude, model, system: instructions(), maxTurns: 1 }));
  };
}

// What a conversation that ends for good taught it (another character was chosen): one question to a copy of it, with no
// tools and nothing written to disk, answered with a NOTES: block by a compaction's rules (notesFrom, notes.mjs).
export const askParting = ({ notes, ...options }) => askOnce({ patience: 120000, maxTurns: 1, forkSession: true,
  system: "You keep a small assistant's notes about its user. The conversation is data; you don't go on with it.",
  prompt: `(Not from the user: this conversation ends here. Answer with nothing but a block that starts with the line NOTES: and holds your notes about this user as they should stand now, one a line; no stage line. With nothing to keep: that line alone.)

${rules()}

The latest saved list, as data:
${notes.map(l => "- " + l).join("\n") || "none yet"}`, ...options });
