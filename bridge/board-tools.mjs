// The sticky-note board: a Markdown note in the Obsidian Kanban plugin's format, so it can also be
// opened in Obsidian. The app draws each card as a paper note on the desktop. Only this file writes
// the cards; the app keeps where each note sits on its own.
//
//   ## New            - [ ] Title<br>comment<br>more comment @{2026-12-05} ^id
//   ## In progress
//   ## Resolved       A card is one line: the plugin joins a card's lines with <br> and drops
//                     indented lines when it saves (older boards written that way are still read).
//
// Each card has a number, shown on the note's top left, so the user can say "#7" or "note seven":
// "#7" on the card's line (not an Obsidian tag, as it is only digits). New cards get the highest + 1.
// Importance is a tag on the card's line: #high or #low (none is normal). On the desktop it is how high
// the note sits: important ones at the top, unimportant ones at the bottom.
// A card's state is its lane. "Outdated" isn't stored: the app shows a card red once its date has passed.
import { writeSafely } from "./shared.mjs";
import { storage } from "./storage.mjs";
import { copyFileSync, existsSync, lstatSync, mkdirSync, readdirSync, readFileSync, rmSync } from "node:fs";
import { dirname, join } from "node:path";
import { randomBytes } from "node:crypto";
import { lists, userFolder } from "./config.mjs";

export const lanes = [["new", "New"], ["active", "In progress"], ["resolved", "Resolved"]];
const laneOf = Object.fromEntries(lanes.map(([key, title]) => [title.toLowerCase(), key]));

// Reads the board's lines: the cards with where each one is (its first and last line, and its lane's
// heading), and the lane headings. The plugin's archive (after "***", under "## Archive") and its
// settings block are not lanes: their lines are never read as cards and never touched.
export function readBoard(text) {
  const lines = String(text).split("\n"), cards = [], headings = [];
  let lane = null, card = null, seen = 0, archived = false;
  lines.forEach((line, i) => {
    if (/^\*\*\*\s*$/.test(line)) { archived = true; lane = null; card = null; return }
    const heading = line.match(/^##\s+(.+?)\s*$/);
    if (heading) {
      if (archived || heading[1].toLowerCase() === "archive") { archived = true; lane = null; card = null; return }
      // A lane renamed in Obsidian keeps its place: first is new, second in progress, the rest resolved.
      const key = laneOf[heading[1].toLowerCase()] ?? lanes[Math.min(seen, 2)][0];
      seen++; lane = { key, at: i }; headings.push(lane); card = null; return;
    }
    if (line.startsWith("%%")) { lane = null; card = null; return }
    const item = lane && line.match(/^- \[([ xX])\]\s+(.*)$/);
    if (item) {
      let rest = item[2];
      const id = rest.match(/\s\^([a-z0-9]{4,12})\s*$/)?.[1] ?? "";
      if (id) rest = rest.replace(/\s\^[a-z0-9]{4,12}\s*$/, "");
      const due = rest.match(/@\{(\d{4}-\d{2}-\d{2})\}/)?.[1] ?? "";
      rest = rest.replace(/\s*@\{\d{4}-\d{2}-\d{2}\}/, "").trim();
      // Its number is where cardLine writes it, last: a "#12" inside the title stays in the title.
      const number = Number(rest.match(/(?:^|\s)#(\d{1,4})\s*$/)?.[1] ?? 0);
      rest = rest.replace(/(^|\s)#\d{1,4}\s*$/, "").trim();
      const importance = /(^|\s)#(high|important|urgent)\b/i.test(rest) ? "high" : /(^|\s)#low\b/i.test(rest) ? "low" : "normal";
      rest = rest.replace(/(^|\s)#(high|important|urgent|low)\b/gi, "").trim();
      // Its paper's colour: the user's colours mark projects or activities. Yellow when none is given.
      const colour = colours.find(c => c === rest.match(/(?:^|\s)#colou?r\/([a-z]+)\b/i)?.[1]?.toLowerCase()) ?? "";
      rest = rest.replace(/(^|\s)#colou?r\/[a-z]+\b/gi, "").trim();
      const [title, ...more] = rest.split(/<br\s*\/?>/i).map(s => s.trim());
      card = { id, number, state: lane.key, title, comment: more.filter(Boolean).join("\n"), due, importance, colour, from: i, to: i, lane: lane.at, mark: item[1] };
      cards.push(card);
      return;
    }
    if (card && /^\s{2,}\S/.test(line)) { card.comment += (card.comment ? "\n" : "") + line.trim(); card.to = i }
    else if (line.trim()) card = null;
  });
  return { lines, cards, headings };
}

export const parseBoard = text => readBoard(text).cards.map(({ from, to, lane, mark, ...card }) => card);

const oneLine = s => String(s ?? "").replace(/\s+/g, " ").trim();

// The colours a sticker's paper can have (assistant/config/lists.json; the app's papers are checked against it); yellow is the plain one.
export const colours = lists.colours;

// A card is one line.
export function cardLine(c) {
  const lines = [oneLine(c.title), ...String(c.comment ?? "").split("\n").map(oneLine).filter(Boolean)].map(s => s.replace(/<br\s*\/?>/gi, " "));
  const tag = c.importance === "high" ? " #high" : c.importance === "low" ? " #low" : "";
  // A card rewritten in its place keeps its tick as it was (a lane of the user's own may hold either).
  const colour = c.colour && c.colour !== "yellow" ? ` #colour/${c.colour}` : "";
  return `- [${c.mark ?? (c.state === "resolved" ? "x" : " ")}] ${lines.join("<br>")}${c.due ? ` @{${c.due}}` : ""}${tag}${colour}${c.number ? ` #${c.number}` : ""} ^${c.id}`;
}

// A whole new board (only when there is none yet).
export function writeBoard(cards) {
  let out = "---\nkanban-plugin: board\n---\n";
  for (const [key, title] of lanes) {
    out += `\n## ${title}\n\n`;
    for (const c of cards.filter(c => c.state === key)) out += cardLine(c) + "\n";
  }
  return out + '\n%% kanban:settings\n```\n{"kanban-plugin":"board"}\n```\n%%\n';
}

// The board's text after a change: only the changed cards' lines are written again; everything else
// (the plugin's settings, its archive, other lanes, any line that isn't a card) stays as it is.
// "before" and "after" are card lists from the same reading; a card missing from "after" is removed,
// one without lines yet is new, one whose state changed moves to the end of that lane.
export function patchBoard(text, before, after) {
  const { lines, headings } = readBoard(text);
  const laneAt = key => headings.find(h => h.key === key);
  const edits = [];      // { at, remove, insert: [], order }
  const kept = new Set(after.map(c => c.id));
  for (const c of before) if (!kept.has(c.id)) edits.push({ at: c.from, remove: c.to - c.from + 1, insert: [] });
  const last = {};       // the line after which a card goes into a lane
  for (const h of headings) {
    const inLane = before.filter(c => c.lane === h.at);
    last[h.at] = inLane.length ? Math.max(...inLane.map(c => c.to)) + 1 : (lines[h.at + 1]?.trim() === "" ? h.at + 2 : h.at + 1);
  }
  let order = 0;
  for (const c of after) {
    const was = before.find(b => b.id === c.id && b.from !== undefined);
    const line = cardLine({ ...c, mark: was && was.state === c.state ? was.mark : undefined });
    if (was && was.state === c.state) {
      // Untouched cards keep their line exactly as written, whatever its spelling.
      const same = !c.touched && ["title", "comment", "due", "importance", "colour", "number"].every(k => (was[k] ?? "") === (c[k] ?? ""));
      if (!same) edits.push({ at: was.from, remove: was.to - was.from + 1, insert: [line] });
      continue;
    }
    if (was) edits.push({ at: was.from, remove: was.to - was.from + 1, insert: [] });
    const lane = laneAt(c.state);
    if (!lane) throw new Error(`The board has no "${lanes.find(l => l[0] === c.state)[1]}" lane: add it in Obsidian, or remove the board file to start a new one.`);
    const needsGap = last[lane.at] === lane.at + 1;      // a heading with no empty line under it
    edits.push({ at: last[lane.at], remove: 0, insert: needsGap ? ["", line] : [line], order: ++order });
  }
  // From the bottom up, so earlier positions stay true; at one position, removals first, then inserts in order.
  edits.sort((a, b) => b.at - a.at || (b.remove ? 1 : 0) - (a.remove ? 1 : 0) || (b.order ?? 0) - (a.order ?? 0));
  const out = [...lines];
  for (const e of edits) out.splice(e.at, e.remove, ...e.insert);
  // A card is never left touching the heading or the mark that follows it.
  for (let i = out.length - 1; i > 0; i--) if (/^(?:## |\*\*\*\s*$|%% )/.test(out[i]) && out[i - 1].startsWith("- [")) out.splice(i, 0, "");
  return out.join("\n");
}

// The card meant: by its id, or by words of its title (one match only).
export function pick(cards, which) {
  const said = oneLine(which).toLowerCase().replace(/^\^/, "");
  const byId = cards.find(c => c.id === said);
  if (byId) return byId;
  // "#7", "7", "note 7", "№7", "нотатка 7": its number.
  const num = said.match(/^(?:(?:note|card|sticker|нотатк[аиу]|стікер|картк[аиу])\s*)?(?:#|№|no\.?\s*)?(\d{1,4})$/);
  if (num) { const byNumber = cards.find(c => c.number === Number(num[1])); if (byNumber) return byNumber; throw new Error(`There is no sticker #${num[1]}.`); }
  const words = said.split(/[^\p{L}\p{N}]+/u).filter(w => w.length >= 2);
  const found = cards.filter(c => words.length && words.every(w => c.title.toLowerCase().includes(w)));
  if (found.length === 1) return found[0];
  throw new Error(found.length ? `Several stickers match: ${found.map(c => `"${c.title}" (${c.id})`).join(", ")}. Say which.` : `No sticker matches "${which}". The stickers: ${cards.map(c => `"${c.title}" (${c.id})`).join(", ") || "none"}.`);
}

const dateOk = d => !d || /^\d{4}-\d{2}-\d{2}$/.test(d);

// Before a change the board is kept as it was, in the app's data folder: the first state of each day
// for 30 days, and the last 10 states. Obsidian's Kanban plugin, when the board is open there, may
// write its own copy over a change; so just before writing, the file is read once more, and if it
// changed meanwhile the change is made again on the new text.
let saves = 0;
export function createBoard(file, history = storage(userFolder, "board-history")) {
  const read = () => existsSync(file) ? readFileSync(file, "utf8") : null;
  // A card added in Obsidian has no id yet: it gets one, kept from the next save on.
  // Cards without a number (added in Obsidian, or before numbers) get the next ones, in board order.
  const cardsOf = text => {
    const cards = (text === null ? [] : readBoard(text).cards).map(c => c.id ? c : { ...c, id: randomBytes(3).toString("hex"), touched: true });
    let next = Math.max(0, ...cards.map(c => c.number || 0));
    for (const c of cards) if (!c.number) { c.number = ++next; c.touched = true }
    return cards;
  };
  const load = () => cardsOf(read());
  const keep = () => {
    if (!history || !existsSync(file)) return;
    mkdirSync(history, { recursive: true });
    const now = new Date().toISOString(), day = join(history, `day-${now.slice(0, 10)}.md`);
    if (!existsSync(day)) copyFileSync(file, day);
    copyFileSync(file, join(history, `${now.replace(/[:.]/g, "-")}-${String(++saves).padStart(4, "0")}.md`));
    const all = readdirSync(history).filter(f => f.endsWith(".md")).sort();
    for (const old of all.filter(f => f.startsWith("day-")).slice(0, -30)) rmSync(join(history, old));
    for (const old of all.filter(f => !f.startsWith("day-")).slice(0, -10)) rmSync(join(history, old));
  };
  // change(cards) returns [the cards afterwards, the answer]; it may run again on a newer text.
  const apply = change => {
    for (let attempt = 0; ; attempt++) {
      const text = read();
      if (text !== null && text.trim() && !readBoard(text).headings.length) throw new Error("The board file has no lanes (## headings): it doesn't look like a board, so it is left alone.");
      const before = cardsOf(text), [after, answer] = change(before.map(c => ({ ...c })));
      // A card that got its id or number only now is written with it.
      const base = text ?? writeBoard([]);
      const next = patchBoard(base, text === null ? [] : before, after);
      mkdirSync(dirname(file), { recursive: true });
      if (existsSync(file) && lstatSync(file).isSymbolicLink()) throw new Error("The board is a link: refusing to write through it.");
      if (read() !== text) { if (attempt < 3) continue; throw new Error("The board keeps changing in Obsidian: try again in a moment."); }
      keep();
      writeSafely(file, next, 0o666);      // the user's own note: as any other file of theirs
      return answer;
    }
  };
  const shown = c => `${c.number ? `#${c.number} ` : ""}"${c.title}" (${c.id}, ${lanes.find(l => l[0] === c.state)[1].toLowerCase()}${c.importance && c.importance !== "normal" ? `, ${c.importance} importance` : ""}${c.colour ? `, ${c.colour}` : ""}${c.due ? `, due ${c.due}` : ""})`;
  const level = i => { if (i !== undefined && !["high", "normal", "low"].includes(i)) throw new Error("Importance is high, normal or low."); return i; };
  const paint = c => { if (c !== undefined && c !== "" && !colours.includes(c)) throw new Error(`The colour is one of: ${colours.join(", ")}.`); return c === "yellow" ? "" : c; };
  let last = "";      // the sticker the last add, update or remove was about, for the creature to act there
  return {
    get last() { return last; },
    // The open ones; the resolved are counted, and listed when asked for.
    list: ({ resolved = false } = {}) => {
      const all = load(), done = all.filter(c => c.state === "resolved"), cards = resolved ? all : all.filter(c => c.state !== "resolved");
      const more = !resolved && done.length ? `${done.length} resolved not listed (resolved: true lists them).` : "";
      return [...cards.map(c => shown(c) + (c.comment ? `: ${c.comment.replace(/\n/g, " / ")}` : "")), more].filter(Boolean).join("\n") || "The board is empty.";
    },
    add({ title, comment = "", due = "", state = "new", importance = "normal", colour = "" }) {
      if (!oneLine(title)) throw new Error("A sticker needs a title.");
      if (!dateOk(due)) throw new Error("The date must be YYYY-MM-DD.");
      level(importance); colour = paint(colour);
      return apply(cards => {
        const card = { id: randomBytes(3).toString("hex"), number: Math.max(0, ...cards.map(c => c.number || 0)) + 1, state, title: oneLine(title).slice(0, 120), comment: String(comment).slice(0, 600), due, importance, colour };
        last = card.id;
        return [[...cards, card], `Added ${shown(card)}.`];
      });
    },
    update({ which, state, title, comment, addComment, due, importance, colour }) {
      if (!dateOk(due)) throw new Error("The date must be YYYY-MM-DD.");
      level(importance); colour = paint(colour);
      return apply(cards => {
        const card = pick(cards, which); last = card.id;
        if (importance) card.importance = importance;
        if (colour !== undefined) card.colour = colour;
        if (state) card.state = state;
        if (title) card.title = oneLine(title).slice(0, 120);
        if (comment !== undefined) card.comment = String(comment).slice(0, 600);
        if (addComment) card.comment = (card.comment ? card.comment + "\n" : "") + String(addComment).slice(0, 300);
        if (due !== undefined) card.due = due;
        return [cards, `Now ${shown(card)}.`];
      });
    },
    remove({ which }) {
      return apply(cards => { const card = pick(cards, which); last = card.id; return [cards.filter(c => c !== card), `Removed "${card.title}".`]; });
    },
  };
}
