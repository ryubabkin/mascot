// Confirmation lines. When the quick lane does an action (6.3) there is no time to ask the conversation
// what to say, so the character writes its lines ahead: when idle, a session with no tools gets the character's own
// description and the list of occasions (`said` in the quick lane) and writes three short lines per occasion and
// language. They are kept in lines.json beside notes.md and written again only when the character or the occasions
// change. Until they exist the helper says a plain fixed line.
import { storage } from "./storage.mjs";
import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { join } from "node:path";
import { createHash } from "node:crypto";
import { quietOptions } from "./quiet.mjs";

export const languages = ["en", "uk"];
export const perOccasion = 3, lineMost = 80;
export const linesFile = folder => storage(folder, "lines.json");

// The occasions: one per value of an action, or one with {value} in it (the minutes, the time).
export function occasions(lane) {
  const out = [];
  for (const [name, d] of Object.entries(lane)) {
    if (typeof d.said === "string") out.push({ id: name, about: d.said, value: d.said.includes("{value}") });
    else if (d.said && typeof d.said === "object") for (const [v, about] of Object.entries(d.said)) out.push({ id: `${name}.${v}`, about, value: false });
  }
  return out;
}
// The occasion of a decision (jev.mjs quickDecision: its action name and value).
export const occasionOf = (d, lane) => (typeof lane[d.name]?.said === "string" ? d.name : `${d.name}.${d.value}`);

// What the stored lines were written for: a new character, or new occasions, means new lines.
export const fingerprint = (voice, occ) => createHash("sha256").update(voice + "\n" + JSON.stringify(occ)).digest("hex").slice(0, 16);

export function readLines(folder) {
  try {
    const s = JSON.parse(readFileSync(linesFile(folder), "utf8"));
    return s && typeof s === "object" && typeof s.for === "string" && s.lines && typeof s.lines === "object" ? s : null;
  } catch { return null; }
}
export function saveLines(folder, stored) {
  mkdirSync(folder, { recursive: true });
  writeFileSync(linesFile(folder), JSON.stringify(stored, null, 1) + "\n", { mode: 0o600 });
}

// A line is kept only if it is one short plain line; {value} must be there exactly once where the occasion has a
// value, and nowhere else. Anything else in braces or angle brackets is not a line to say.
export function goodLine(line, withValue) {
  if (typeof line !== "string") return false;
  const t = line.trim(), n = t.split("{value}").length - 1;
  return t.length > 0 && t.length <= lineMost && !/[\n\r]/.test(t) && !/[<>{}]/.test(t.replaceAll("{value}", "")) && n === (withValue ? 1 : 0);
}
// The writer's answer, cleaned: { id: { en: [..], uk: [..] } } with at most three good lines each, or null when
// fewer than half the occasions have lines in both languages.
export function takeLines(answer, occ) {
  const text = String(answer ?? ""), from = text.indexOf("{"), to = text.lastIndexOf("}");
  let got;
  try { got = JSON.parse(text.slice(from, to + 1)); } catch { return null; }
  const lines = {};
  for (const o of occ) {
    const each = Object.fromEntries(languages.map(l => [l, (Array.isArray(got?.[o.id]?.[l]) ? got[o.id][l] : []).filter(x => goodLine(x, o.value)).map(x => x.trim()).slice(0, perOccasion)]));
    if (languages.every(l => each[l].length)) lines[o.id] = each;
  }
  return Object.keys(lines).length * 2 >= occ.length && occ.length ? lines : null;
}

// One of the character's lines for this occasion and language, the value put in; null when it has none.
export function pickLine(stored, id, language, value = "", random = Math.random) {
  const list = stored?.lines?.[id]?.[languages.includes(language) ? language : "en"];
  if (!Array.isArray(list) || !list.length) return null;
  return String(list[Math.floor(random() * list.length) % list.length]).replaceAll("{value}", value);
}

export const instructions = voice => `${voice}

## What you are doing now

You are writing ahead the short lines you will say right after doing a simple thing the user asked for, such as making the sound louder or starting a timer: one is said as it stands, with no time to think. Write them in your own voice: short (a few words, at most ${lineMost} characters), a little varied, never a question, never promising anything more. ${perOccasion} lines per occasion in English ("en") and ${perOccasion} in Ukrainian ("uk"), natural in each language, not translations of each other. Where the occasion has {value} in it, every line has {value} exactly once, standing for the number or time; elsewhere no braces at all.
Answer with JSON only: { "<occasion id>": { "en": [...], "uk": [...] }, ... }`;

export function createLineWriter({ query, claude, cleanEnv, model, patience = 90000 }) {
  return async function write(voice, occ) {
    const abort = new AbortController(), timer = setTimeout(() => abort.abort(), patience);
    try {
      const q = query({ prompt: `The occasions:\n${occ.map(o => `- ${o.id}: ${o.about}`).join("\n")}`,
        options: quietOptions({ cleanEnv, claude, model, system: instructions(voice), maxTurns: 1, abortController: abort }) });
      for await (const m of q) {
        if (m.type === "result") {
          if (m.subtype !== "success" || m.is_error) throw new Error(String(m.result ?? m.subtype).slice(0, 200));
          return takeLines(m.result, occ);
        }
      }
      return null;
    } finally { clearTimeout(timer); }
  };
}
