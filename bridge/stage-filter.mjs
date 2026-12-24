// Takes the stage direction, the reply's first line, out of the stream as it comes in, so it is never shown
// or spoken: <stage scene="NAME" face="WORDS" end="yes|no" what="..."/>, or <stage silent="yes"/> when the
// words were not meant for it. One is taken at the start of each block of text until words have been said,
// so a reply that begins with a tool may still give it; later ones are dropped. A missing or broken line
// passes the words through. After a silent one, nothing more of the reply is passed on.
import { readFileSync } from "node:fs";
// The facts the app senses that a look may tie a scene of its then= to (while=), as the app names them.
const ties = JSON.parse(readFileSync(new URL("../assistant/config/lists.json", import.meta.url), "utf8")).ties;
const open = "<stage";
const begins = s => s.length <= open.length ? open.startsWith(s) : s.startsWith(open) && /[\s/>]/.test(s[open.length]);
// Attributes may hold ">" inside quotes; the line ends at the first ">" outside them.
const line = /^<stage\b((?:[^>"]|"[^"]*")*?)\/?>[ \t]*\r?\n?/, anywhere = /<stage\b(?:[^>"]|"[^"]*")*>/g;
const attr = (a, k) => new RegExp(`\\b${k}="([^"]{0,300})"`).exec(a)?.[1] ?? "";
// A scene's name, as scripts are named; "new" asks for one to be written from "what".
const nameOf = s => { s = s.toLowerCase().trim(); return /^[a-z][a-z0-9' -]{0,29}$/.test(s) && s !== "none" ? s : ""; };
const sceneOf = a => nameOf(attr(a, "scene"));
// A quick expression: up to three words (eyes, mouth, a sign above the head); the app knows the words.
const faceOf = a => attr(a, "face").toLowerCase().replace(/[^a-z?! ]/g, " ").replace(/\s+/g, " ").trim().split(" ").slice(0, 3).join(" ");
const plain = (s, most) => s.replace(/[^\p{L}\p{N} ,.;:'()-]/gu, " ").replace(/\s+/g, " ").trim().slice(0, most);
const longest = 600;
// Where one spoken message ends and the next begins (the morning briefing, a topic each): the app shows and says them one by one.
const next = "<next/>";
const cue = "<cue";
const marker = /<next\/>|<cue\b([^<>]*)>/g;

function wardrobe(attributes) {
  const wearText = long(attributes, "wear", 200);
  // Names only: wear="" is nothing; a wear= with words but no name keeps what it has (undefined), as a broken then= does.
  const wearNames = wearText === undefined ? [] : wearText.split(",").map(w => w.toLowerCase().trim()).filter(Boolean);
  const wearWhat = wearNames.includes("new") ? plain((attr(attributes, "wearwhat") ?? "").replace(/[():"]/g, " "), 120) : "";
  const wear = wearText === undefined ? undefined : [...new Set(wearNames.filter(w => w !== "new" && /^[a-z][a-z0-9-]{0,39}$/.test(w)))].slice(0, 3);
  const wearKept = wear && wearNames.length && !wear.length ? undefined : wear;
  return { ...(wearKept ? { wear: wearKept } : {}), ...(wearWhat ? { wearNew: wearWhat } : {}) };
}

export function parseStage(attributes) {
  if (attr(attributes, "silent") === "yes") return { type: "stage", silent: true };
  const scene = sceneOf(attributes);
  // Only a deliberate gesture can suppress speech. Its optional accessibility
  // description on its own must never swallow a factual answer.
  if (attr(attributes, "reply") === "gesture") {
    const face = faceOf(attributes), gesture = scene === "new" ? "" : scene;
    const alt = attr(attributes, "alt").replace(/[<>\s]+/g, " ").trim().slice(0, 80);
    const description = alt || gesture || face;
    return { type: "stage", ...(description ? { nonverbal: description } : {}), scene: gesture, face, end: attr(attributes, "end") === "yes" };
  }
  const from = nameOf(attr(attributes, "from")), during = nameOf(attr(attributes, "during"));
  const wearrequest = attr(attributes, "wearrequest").trim();
  const keep = attr(attributes, "keep");      // whether a slow answer waits on screen until seen; unsaid: the app's way
  const coverage = attr(attributes, "covered").trim();
  const covered = /^[1-9]\d{0,4}(?:,\s*[1-9]\d{0,4})*$/.test(coverage) ? coverage.split(",").map(Number) : null;
  return { type: "stage", ...(covered ? {covered} : {}), ...(wearrequest ? { wearrequest, ...wardrobe(attributes) } : {}), scene, face: faceOf(attributes), end: attr(attributes, "end") === "yes", ...(scene === "new" ? { what: plain(attr(attributes, "what"), 120), ...(from ? { from } : {}), ...(during && during !== "new" ? { during } : {}), ...(attr(attributes, "wait") === "yes" ? { wait: true } : {}) } : {}),
    ...(keep === "yes" || keep === "no" ? { keep: keep === "yes" } : {}) };
}

// A look's answer (bridge/around.mjs): the same line, whole, with three more attributes. then: up to eight
// scenes the body drifts among until the next look, each with how long it goes on in minutes (lasts); then="" rests; no then keeps what it had (undefined). look: when to
// look again, in minutes, any number from 0; none (null) waits for the next change. learned: its own few sentences on
// how this user takes it. why: its own few words on why it chose so, told to the conversation with the next request,
// never logged. skip: kinds of change ("sound", "charger") that should not wake it before its next look; the app keeps
// them for that look. meeting: how many minutes before the next meeting's start it is said (the app keeps the borders), or "no": not said.
// remind: remind the user now of a card waiting for their answer. wear: the things it has on from now, by name
// (wear="" for none); none said keeps what it has. wear="new" with wearwhat="…" asks for a thing to wear it does not
// have yet: wearNew, its few words; the rest of wear= is worn meanwhile, or, with nothing else, what it has.
// tell: the number of a thing that waited to be told (app/Conversation/Queue.swift) that its words tell. pace: how
// often, in minutes, it speaks up when something waits. hear: how many seconds a sound it has not heard yet must
// play before it is told and wakes it, whatever it skipped. while: scenes of then= tied to a fact the app senses
// ("dancing sound"), each with its fact: such a scene tires slower while the fact holds (app/Character/Boredom.swift).
// A scene, face and new scene may come with silent="yes" here: silent only means no words.
const long = (a, k, most) => new RegExp(`\\b${k}="([^"]*)"`).exec(a)?.[1]?.slice(0, most);
export function parseLook(attributes) {
  const scene = sceneOf(attributes), thenText = long(attributes, "then", 500), lookText = long(attributes, "look", 20), restText = long(attributes, "rest", 20), learnedText = long(attributes, "learned", 2000), why = plain((long(attributes, "why", 400) ?? "").replace(/[():]/g, " "), 200);      // no brackets: it is told inside one
  // Each scene may carry how long it goes on, in minutes, after its name ("reading 20", "book:5"): the look's own choice.
  // None given: it goes on until the next look changes it. The first length named for a scene counts.
  const runs = thenText === undefined ? [] : thenText.split(",").map(t => {
    const m = /^(.*?)[\s:(]+(\d+(?:\.\d+)?)\s*(?:m|mins?|minutes?)?\.?\s*\)?$/i.exec(t.trim()), name = sceneOf(`scene="${m ? m[1] : t.split(":")[0]}"`), minutes = m ? Number(m[2]) : NaN;
    return { name, minutes };
  }).filter(r => r.name && r.name !== "new");
  // Only an explicitly empty value means rest. An unusable nonempty list leaves the current plan alone.
  const then = thenText === undefined || (thenText.trim() && !runs.length) ? undefined : [...new Set(runs.map(r => r.name))].slice(0, 8);
  const lasts = {};
  for (const r of runs) if (then?.includes(r.name) && !(r.name in lasts) && Number.isFinite(r.minutes) && r.minutes > 0) lasts[r.name] = Math.min(r.minutes, 1440);
  const tied = {};
  for (const t of (long(attributes, "while", 200) ?? "").split(",")) {
    const m = new RegExp(`^(.*?)\\s+(${ties.join("|")})$`, "i").exec(t.trim()), name = m ? sceneOf(`scene="${m[1]}"`) : "";
    if (name && then?.includes(name) && !(name in tied)) tied[name] = m[2].toLowerCase();
  }
  const minutes = lookText === undefined || !lookText.trim() ? NaN : Number(lookText.trim());
  const rest = restText === undefined || !restText.trim() ? NaN : Number(restText.trim());      // seconds at rest between its then= scenes
  const meetingText = long(attributes, "meeting", 20), meeting = meetingText === undefined || !meetingText.trim() ? NaN : Number(meetingText.trim());
  const hearText = long(attributes, "hear", 20), hear = hearText === undefined || !hearText.trim() ? NaN : Number(hearText.trim());      // seconds a new sound must play before it wakes it
  const paceText = long(attributes, "pace", 20), pace = paceText === undefined || !paceText.trim() ? NaN : Number(paceText.trim());      // how often it speaks up, in minutes
  const revisit = Number(long(attributes, "revisit", 20));
  const recheck = Number(long(attributes, "recheck", 20));
  const deferReason = attr(attributes, "defer");
  // A single number stays backward compatible. A summary may cover up to one preview.
  const tellText = long(attributes, "tell", 64)?.trim() ?? "";
  const ids = /^#?[1-9]\d{0,8}(?:\s*,\s*#?[1-9]\d{0,8}){0,4}$/.test(tellText)
    ? [...new Set(tellText.split(",").map(s => Number(s.trim().replace(/^#/, ""))))] : [];
  const tell = ids.length === 1 ? ids[0] : undefined;
  const skip = [...new Set((long(attributes, "skip", 200) ?? "").split(",").map(k => k.toLowerCase().replace(/[^a-z ]/g, " ").replace(/\s+/g, " ").trim()).filter(Boolean))].slice(0, 10);
  // retire: one of its own scenes to let go: with scene="new" when the sketchbook is full, or on its own.
  const retire = nameOf(attr(attributes, "retire")).replace(/^.*[0-9].*$|^(\S+ ){4,}.*$/, "");      // as the app names its scenes: no digits, at most four words
  return { silent: attr(attributes, "silent") === "yes", scene, face: faceOf(attributes), ...(scene === "new" ? { what: plain(attr(attributes, "what"), 120) } : {}),
    ...(retire ? { retire } : {}), ...(then ? { then } : {}), ...(then && Object.keys(lasts).length ? { lasts } : {}), ...(Object.keys(tied).length ? { while: tied } : {}), ...(Number.isFinite(rest) && rest >= 0 ? { rest } : {}), look: Number.isFinite(minutes) && minutes >= 0 ? minutes : null,
    ...(attr(attributes, "urgent") === "yes" ? { urgent: true } : {}), ...(attr(attributes, "voice") === "no" ? { shown: true } : {}), ...(learnedText !== undefined ? { learned: plain(learnedText, 2000) } : {}),      // read whole here; the stated border is lookNotesMost (around.mjs), which tells the look when it is over
    ...(Number.isFinite(recheck) && recheck > 0 ? { recheck: Math.max(1, Math.min(1440, recheck)) } : {}),
    ...(["busy","timing","recent","relevance","quiet","grouping"].includes(deferReason) ? { deferReason } : {}),
    ...(why ? { why } : {}), ...(skip.length ? { skip } : {}), ...(Number.isFinite(hear) && hear >= 0 ? { hear: Math.min(hear, 3600) } : {}), ...(meetingText?.trim().toLowerCase() === "no" ? { meeting: "no" } : Number.isFinite(meeting) && meeting >= 0 ? { meeting } : {}), ...(attr(attributes, "remind") === "yes" ? { remind: true } : {}), ...(tell ? { tell } : ids.length ? { tell: ids } : {}), ...(tell && Number.isFinite(revisit) && revisit > 0 ? { revisit: Math.max(5, Math.min(60, revisit)) } : {}), ...(Number.isFinite(pace) && pace > 0 ? { pace: Math.min(pace, 24 * 60) } : {}), ...wardrobe(attributes) };
}
// The answer split into its line and the words after it; null when it does not begin with the line.
export function splitLook(text) {
  const found = line.exec(String(text ?? "").trimStart());
  if (!found) return null;
  const stage = parseLook(found[1]);
  const body = String(text).trimStart().slice(found[0].length).replace(/<\/stage>\s*$/i, "").trim();
  const [first, ...parts] = body.split(/<next\b/i);
  const reply = { ...stage, words: first.trim() };
  if (!parts.length || !stage.tell || !reply.words || stage.silent || stage.urgent || parts.length > 4) return reply;
  const topics = [];
  for (const part of parts) {
    const line = /^\s+tell="([#\d, ]+)"\s*\/>\s*([^<>]{1,600})$/u.exec(part.trimEnd());
    if (!line || !line[2].trim()) return reply;
    const { tell } = parseLook(' tell="' + line[1] + '"');
    if (!tell) return reply;
    topics.push({ tell, words: line[2].trim() });
  }
  return { ...reply, topics };
}

export function createStageFilter() {
  const told = new Set();
  let malformed = false, dropping = false;
  let held = "", taken = false, said = false, silent = false, nonverbal = false, blockStart = true;

  function drain(out, last) {
    while (held) {
      if (silent || nonverbal || dropping) { held = ""; return; }
      if (blockStart) {
        const lead = /^\s*/.exec(held)[0], rest = held.slice(lead.length);
        if (!rest && !last) return;                                  // only white space so far
        if (begins(rest) && !(last && rest.length <= open.length)) {
          const found = line.exec(rest);
          if (found) {
            held = rest.slice(found[0].length); blockStart = false;
            if (!taken && !said) { taken = true; const s = parseStage(found[1]); if (s.silent) silent = true; nonverbal = Boolean(s.nonverbal); out.push(s); }
            continue;
          }
          if (!last && rest.length < longest) return;               // wait for the rest of it
          held = ""; return;                                       // a broken line is dropped, not read aloud
        }
        blockStart = false;
      }
      // SDK tool calls arrive as structured events. A leading imitation in
      // the speech channel must never be spoken or interpreted as a call.
      if (!said) {
        const start = held.trimStart().toLowerCase();
        if (start && !last && ["<invoke ", "<function_calls>"].some(tag => tag.startsWith(start))) return;
        if (/^<(?:invoke\s|function_calls>)/.test(start)) {
          malformed = dropping = true;
          held = "";
          return;
        }
      }
      // A later line is never read aloud either: taken out wherever it is, and a piece of one waits for the rest.
      let text = held.replace(anywhere, ""); held = "";
      const at = text.lastIndexOf("<");
      if (at >= 0) {
        const tail = text.slice(at);
        const isCue = /^<cue\b/.test(tail);
        if (!tail.includes(">") && (begins(tail) || next.startsWith(tail) || cue.startsWith(tail) || isCue)) {
          if (!last && tail.length < longest) held = tail;
          if (held || isCue) text = text.slice(0, at);
        }
      }
      let offset = 0;
      function words(piece) {
        if (piece.trim()) said = true;
        if (piece) out.push({ type: "text", text: piece });
      }
      for (const match of text.matchAll(marker)) {
        words(text.slice(offset, match.index));
        offset = match.index + match[0].length;
        if (match[0] === next) {
          if (said) out.push({ type: "part" });
          offset += /^[ \t]*\r?\n/.exec(text.slice(offset))?.[0].length ?? 0;
        } else if (match[1].endsWith("/")) {
          // An acknowledgement belongs to the completed reply, never to the spoken text.
          const ids = attr(match[1], "tell").trim();
          if (said && /^\d{1,9}(?:,\s*\d{1,9})*$/.test(ids)) {
            for (const id of ids.split(",")) if (told.size < 40) told.add(Number(id));
          }
          if (!taken) continue;
          const face = faceOf(match[1]), scene = sceneOf(match[1]);
          if (face || scene && scene !== "new") out.push({ type: "stage", cue: true, face, scene: scene === "new" ? "" : scene });
        }
      }
      words(text.slice(offset));
      if (held) return;
    }
  }

  return {
    push(text) { held += text; const out = []; drain(out, false); return out; },
    // At the end of a block of text: the next block may start with the line.
    flush() { const out = []; drain(out, true); dropping = false; blockStart = true; return out; },
    get malformed() { return malformed; },
    get told() { return [...told]; },
    reset() { malformed = dropping = false; told.clear(); held = ""; taken = false; said = false; silent = false; nonverbal = false; blockStart = true; },
    // A later tool must still be able to report results and errors.
    toolStarted() { told.clear(); nonverbal = false; },
    get nonverbal() { return nonverbal; },
    get silent() { return silent; },
  };
}
