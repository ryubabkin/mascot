// The parts several others stand on (shared.mjs, turn.mjs, quiet.mjs) and small borders found in the 1.7.1 review. No model, no network.
import "./isolate.mjs";
import { existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, statSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { expand, home, shellWord, tooLate, within, writeSafely } from "../shared.mjs";
import { turnState } from "../turn.mjs";
import { askOnce } from "../quiet.mjs";
import { firstPoint, pointsOf } from "../mac-tools.mjs";
import { detailOf } from "../builder.mjs";
import { publicPage } from "../follow.mjs";
import { createObsidian, rowsLongest } from "../obsidian-tools.mjs";
import { createBoard } from "../board-tools.mjs";
import { lookUp } from "../web-tools.mjs";
import { createLooker } from "../looker.mjs";
let failures = 0;
const check = (test, pass, more) => { if (!pass) failures++; console.log(JSON.stringify({ test, pass: Boolean(pass), ...(pass ? {} : { more }) })); };
const wait = ms => new Promise(r => setTimeout(r, ms)), fails = work => work.then(() => null, e => e.message);
const folder = mkdtempSync(join(tmpdir(), "ca-shared-"));

// shared.mjs
{ const file = join(folder, "new", "state.json"); writeSafely(file, "one"); writeSafely(file, "two");
  check("a safe write replaces the file whole, privately, and leaves nothing beside it", readFileSync(file, "utf8") === "two" && (statSync(file).mode & 0o777) === 0o600 && readdirSync(join(folder, "new")).length === 1);
  mkdirSync(join(folder, "taken")); let failed = false; try { writeSafely(join(folder, "taken"), "x"); } catch { failed = true; }
  check("a write that fails says so and cleans up", failed && !readdirSync(folder).some(f => f.endsWith(".tmp")));
  const late = wait(80).then(() => "work");
  check("within: the work, or what is given once its time has passed", await within(late, 500, "late") === "work" && await within(wait(200), 20, "late") === "late"
    && await fails(within(wait(200), 20, tooLate("too slow"))) === "too slow" && await fails(within(Promise.reject(new Error("broke")), 500)) === "broke");
  check("a path stays one shell word, and ~ is only the home folder at its start", shellWord("it's") === `'it'\\''s'` && expand("~/a") === home + "/a" && expand("/x/~/a") === "/x/~/a"); }

// turn.mjs
{ const s = { ...turnState() };
  s.takes(3); s.opens(false); const a = s.ended(), b = s.ended(); let over = 0; a.then(() => over++);
  s.stops(true); const byUser = s.stopped && s.userStopped;
  let cut = 0; s.unlessEnded(30, () => cut++); s.ends(); const still = s.stopped && !s.busy; s.settles(); await wait(60);
  check("turn: everyone who waits for its end waits for the same one, once", a === b && over === 1 && s.ending === null);
  check("turn: it can be read as stopped until settled, and its timer never ends a later one", byUser && still && !s.stopped && cut === 0);
  s.takes(4); s.quickly(); s.reply = "x"; s.toolUsed = true; s.opens(true);
  check("turn: nothing of one turn stays for the next", s.event && !s.stopped && !s.userStopped && !s.quick && !s.toolUsed && s.reply === "" && s.turn === 4 && s.busy);
  const c = s.ended(); s.quickly(); s.letGo(); await c;
  check("turn: one let go frees who waits while its late words stay unsaid", s.quick === true); }

// quiet.mjs
{ const says = (...messages) => ({ prompt, options }) => { asked.push({ prompt, options }); return (async function* () { yield { type: "system" }; yield* messages; })(); }, asked = [], spent = [];
  const ask = (query, more = {}) => askOnce({ query, prompt: "p", patience: 1000, cleanEnv: () => ({ CLAUDE_CONFIG_DIR: "x", A: "1" }), claude: "c", model: "m", system: "s", ...more });
  const good = await ask(says({ type: "result", subtype: "success", result: "yes", usage: { input_tokens: 1 } }), { spend: u => spent.push(u) });
  const o = asked[0].options;
  check("one question: its answer, what it cost, and a session with no tools, settings or file", good === "yes" && spent.length === 1 && o.tools.length === 0 && o.settingSources.length === 0 && o.persistSession === false && !("CLAUDE_CONFIG_DIR" in o.env) && !("patience" in o) && !("spend" in o));
  check("one question: an error or no answer is an error", await fails(ask(says({ type: "result", subtype: "error_max_turns", is_error: true }))) === "error_max_turns" && await fails(ask(says())) === "no answer");
  const hangs = ({ options }) => (async function* () { await new Promise((_, no) => options.abortController.signal.addEventListener("abort", () => no(new Error("aborted")))); })();
  check("one question: given up after its time", await fails(ask(hangs, { patience: 20 })) === "aborted"); }

// Drawing: the points as they are written, and the first of them before the rest has come
{ check("points: thousandths and fractions, at most 64, never off the screen", JSON.stringify(pointsOf("120,300 1400,0")) === "[[0.12,0.3],[1,0]]" && JSON.stringify(pointsOf("0.5,0.25")) === "[[0.5,0.25]]"
    && pointsOf(Array(80).fill("1,2").join(" ")).length === 64 && pointsOf([[1, 2]])[0][1] === 2 && pointsOf(null).length === 0 && pointsOf("7").length === 0);
  const whole = '{"marks":[{"kind":"line","points":"120,300 480,300"}]}', first = [...whole].map((_, i) => firstPoint(whole.slice(0, i + 1))).filter(Boolean);
  check("the first point is known only once both its numbers are whole, and never changes", first.length > 0 && first.every(p => p[0] === 0.12 && p[1] === 0.3) && firstPoint('{"marks":[{"points":"120,30') === null); }

// What a card shows, what a follow may open, what a table may cost
{ const long = detailOf("Write", { file_path: "/a", content: "x".repeat(5000) });
  check("a card says when it doesn't show everything the click allows", long.startsWith("[Shortened: ") && long.length < 4200 && detailOf("Bash", { command: "ls" }) === "ls" && !detailOf("Edit", { a: "b" }).includes("Shortened"));
  check("a follow never opens this Mac, with a dot at the end either", !publicPage("https://localhost./x") && !publicPage("https://printer.local./") && publicPage("https://example.com./x"));
  writeFileSync(join(folder, "All.base"), "x"); writeFileSync(join(folder, "Note.md"), "x");
  const table = JSON.stringify(Array.from({ length: 150 }, (_, i) => ({ path: "Note.md", i, about: "y".repeat(300) })));
  const read = await createObsidian({ vault: folder, closed: [], run: async () => table }).read({ action: "base_query", path: "All.base" });
  check("a large table is cut to its size, and says how much is left", read.length < rowsLongest + 200 && /\n\(\d+ more rows not shown/.test(read), read.slice(-200)); }

// The board: resolved stickers are counted, and listed when asked for
{ const board = createBoard(join(folder, "Board.md"), join(folder, "history")), added = await board.add({ title: "Water plants" }); await board.add({ title: "Post letter" });
  const id = /\((\w+),/.exec(added)?.[1]; await board.update({ which: id, state: "resolved" });
  const open = board.list(), all = board.list({ resolved: true });
  check("board: resolved ones are counted, not listed, unless asked for", open.includes("Post letter") && !open.includes("Water plants") && open.includes("1 resolved not listed") && all.includes("Water plants"), { added, open, all }); }

// Wikipedia: a slow photo doesn't hold the answer, and comes later only while the request is the latest
{ const png = Buffer.from("\x89PNG\r\n\x1a\n0000", "latin1"), page = { title: "Kite", extract: "A kite flies.", thumbnail: { source: "https://upload.wikimedia.org/kite.png" } };
  const get = ms => async url => String(url).includes("/w/api.php") ? { ok: true, json: async () => ({ query: { pages: [page] } }) } : (await wait(ms), { ok: true, headers: new Map(), arrayBuffer: async () => png });
  const cards = [], quick = await lookUp("kite", c => cards.push(c), get(1), undefined, { patience: 200 }), n = cards.length;
  const slow = await lookUp("kite", c => cards.push(c), get(80), undefined, { patience: 10 }), before = cards.length; await wait(120); const after = cards.length;
  await lookUp("kite", c => cards.push(c), get(80), undefined, { patience: 10, still: () => false }); await wait(120);
  check("Wikipedia: the words don't wait for a slow photo; it is shown when it comes, unless the request is over", quick.includes("now on screen") && n === 1 && slow.includes("still loading") && before === 1 && after === 2 && cards.length === 2, { quick, slow, n, before, after }); }

// A look at the screen: the session opened while the user decides is the one that gets the picture
{ const made = [];
  const query = ({ prompt, options }) => { const s = { got: [], options }; made.push(s);
    return (async function* () { for await (const m of prompt) { s.got.push(m); yield { type: "result", subtype: "success", result: '{"answer":"Here.","marks":[]}' }; return; } s.empty = true; })(); };
  const look = createLooker({ query, claude: "c", cleanEnv: () => ({}), models: { sonnet: "S", opus: "O" }, spareFor: 40 });
  look.prepare(); look.prepare(); const ahead = made.length, said = await look({ image: "abc", question: "What is it?" });
  check("look: opened once ahead, given the picture, and nothing sent before", ahead === 1 && made.length === 1 && said.answer === "Here." && made[0].got.length === 1);
  look.prepare(); await wait(80);
  check("look: one prepared for nothing closes by itself", made.length === 2 && made[1].options.abortController.signal.aborted && made[1].got.length === 0);
  look.prepare(); await look({ image: "abc", question: "?", model: "opus" });
  check("look: one prepared for another model isn't used", made.at(-1).options.model === "O" && made.at(-2).options.abortController.signal.aborted); }

rmSync(folder, { recursive: true, force: true });
console.log(JSON.stringify({ failures }));
process.exit(failures ? 1 : 0);
