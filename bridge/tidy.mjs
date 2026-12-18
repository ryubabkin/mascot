// Tidying its notes when idle: once a day at most, after the conversation was closed for quiet, a session
// with no tools on Haiku rewrites notes.md by the same instruction as a compaction's notes (assistant/prompts/COMPACT.md):
// duplicates merged, what no longer matters dropped. A result that would lose more than half the lines is not taken.
import { readFileSync } from "node:fs";
import { quietOptions } from "./quiet.mjs";
import { cleanNotes } from "./config.mjs";

const here = p => new URL(p, import.meta.url);
export const instructions = () => `You tidy a small assistant's notes about its user. You get the notes as they stand and today's date, and answer with the notes as they should stand now: one note a line, each a short plain sentence, nothing else.
${readFileSync(here("../assistant/prompts/COMPACT.md"), "utf8").split("\n\n").slice(1).join("\n\n").trim()}
Merge lines that say the same thing. Drop a plan only once its time has clearly passed. Never invent anything, and keep every line that says the user asked you to remember it.`;

export function takeTidy(before, answer) {
  // saveNotes removes duplicates. Count the lines that would actually survive.
  const after = [...new Set(cleanNotes(String(answer ?? "").replace(/^\s*-\s*/gm, "")))];
  if (!after.length || after.length * 2 < before.length) return null;
  return after;
}

export function createTidier({ query, claude, cleanEnv, model, patience = 60000 }) {
  return async function tidy(notes) {
    const abort = new AbortController(), timer = setTimeout(() => abort.abort(), patience);
    try {
      const q = query({ prompt: `Today: ${new Date().toISOString().slice(0, 10)}.\nThe notes:\n${notes.map(l => "- " + l).join("\n")}`,
        options: quietOptions({ cleanEnv, claude, model, system: instructions(), maxTurns: 1, abortController: abort }) });
      for await (const m of q) {
        if (m.type === "result") {
          if (m.subtype !== "success" || m.is_error) throw new Error(String(m.result ?? m.subtype).slice(0, 200));
          return takeTidy(notes, m.result);
        }
      }
      return null;
    } finally { clearTimeout(timer); }
  };
}
