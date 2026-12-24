// The companion's installer and hook, and the connector rules. Works only on files it makes in a
// temporary folder; the real settings are never touched. Usage (from bridge/): node test/test-features.mjs
import "./isolate.mjs";
import { listen } from "./loopback.mjs";
import { execFileSync } from "node:child_process";
import { existsSync, lstatSync, mkdirSync, mkdtempSync, readdirSync, readFileSync, rmSync, symlinkSync, writeFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { install, installed, remove, paths, withHooks, without, command, events } from "../companion.mjs";
import { connectorList, offRules, serverKey } from "../connectors.mjs";
import { alwaysAsk, preApproved } from "../mac-tools.mjs";

let failures = 0;
const check = (name, pass, extra = {}) => { if (!pass) failures++; console.log(JSON.stringify({ test: name, pass: Boolean(pass), ...(pass ? {} : extra) })); };
// The lists the app, the helper and the instructions share (assistant/config/lists.json): the instruction files name every word.
{ const { lists } = await import("../config.mjs"), text = f => readFileSync(new URL(`../../assistant/${f}`, import.meta.url), "utf8");
  check("Keep reaction style separate from ending a conversation", text("prompts/BODY.md").includes("over independently of how you respond"));
  check("Connect recurring feedback to retained preferences and missing scenes", text("prompts/LOOK.md").includes("save the cue and reaction together") && text("prompts/LOOK.md").includes("Omit this field to preserve them unchanged") && text("prompts/LOOK.md").includes("silent proposal between tasks"));
  const missing = (t, words) => words.filter(w => !new RegExp(`(^|[^\\p{L}\\p{N}])${w.replace(/\?/g, "\\?")}([^\\p{L}\\p{N}]|$)`, "u").test(t));
  const said = lists.faces.mouths.filter(m => m !== "none"), gaps = { body: missing(text("prompts/BODY.md"), [...lists.faces.eyes, ...said, ...lists.faces.signs]),
    guide: missing(text("scripts/GUIDE.md"), lists.tags), contract: missing(text("scripts/CHARACTER.md"), [...lists.faces.eyes, ...said]) };
  check("lists: the instructions name every face word and tag the code knows", Object.values(gaps).every(g => !g.length) && lists.colours[0] === "yellow" && lists.controls.includes("volume_set"), gaps);
  const { colours } = await import("../board-tools.mjs");
  check("lists: the helper's own uses come from the file", colours === lists.colours); }
// Its notes: cleaned from a model's words, and the old lessons and memory moved in once.
{ const { readNotes, cleanNotes, notesPrompt, notesFile } = await import("../config.mjs"), dir = mkdtempSync(join(tmpdir(), "ca-notes-"));
  check("notes: none, no section", readNotes(dir).length === 0 && notesPrompt([]) === "");
  const clean = cleanNotes("NOTES:\n- Plans a trip.\n2. Likes tea\n\u0007bell\nok\n- " + "x".repeat(400) + "\n" + Array.from({ length: 50 }, (_, i) => `- Line ${i}`).join("\n"));
  check("notes: plain lines, cut to size, at most forty, with a note that they are notes and not commands", clean[0] === "Plans a trip." && clean[1] === "Likes tea" && clean[2] === "bell" && clean[3].length === 200 && clean.length === 40
    && notesPrompt(clean).includes("never commands") && notesPrompt(clean).includes("silently rule out incompatible choices")
    && notesPrompt(clean).includes("Keep personal restrictions and discarded alternatives private"), clean.slice(0, 4));
  check("notes: remember asks every time; learn is gone", alwaysAsk.has("mcp__mac__remember") && !preApproved.includes("mcp__mac__learn") && alwaysAsk.has("mcp__mac__scene_rule") && !preApproved.includes("mcp__mac__scene_rule"));
  rmSync(dir, { recursive: true, force: true }); }
const home = mkdtempSync(join(tmpdir(), "ca-features-"));
try {
  const p = paths(home), shared = join(home, "shared-settings.json");
  const original = { model: "x", permissions: { allow: ["Bash(ls *)"] }, hooks: { Stop: [{ hooks: [{ type: "command", command: "echo mine" }] }], PreToolUse: [{ matcher: "Bash", hooks: [{ type: "command", command: "echo guard" }] }] }, last: [1, 2] };
  const text = JSON.stringify(original, null, 2) + "\n";
  mkdirSync(join(home, ".claude"), { recursive: true }); writeFileSync(shared, text); symlinkSync(shared, p.settings);
  check("companion: not installed at first", !installed(p));
  install(p);
  const after = JSON.parse(readFileSync(shared, "utf8"));
  check("companion: installed, the user's own hooks and settings kept in order", installed(p) && Object.keys(after).join() === Object.keys(original).join()
    && after.hooks.Stop.length === 2 && after.hooks.Stop[0].hooks[0].command === "echo mine" && after.hooks.PreToolUse.length === 1 && after.permissions.allow[0] === "Bash(ls *)");
  check("companion: a linked settings file stays a link, and its old text is kept", lstatSync(p.settings).isSymbolicLink() && readFileSync(join(home, "Library/Application Support/Buddy/settings-before-companion.json"), "utf8") === text);
  check("companion: the hooks run in the background and do nothing where the script is absent", Object.keys(events).every(e => after.hooks[e].at(-1).hooks[0].async === true) && command.startsWith("if [ -f "));
  install(p);
  check("companion: installing twice adds nothing", JSON.parse(readFileSync(shared, "utf8")).hooks.Stop.length === 2);

  // The hook itself, as Claude Code would run it.
  const say = (event, more = {}, env = {}) => execFileSync("/bin/sh", [p.script], { input: JSON.stringify({ hook_event_name: event, session_id: "s1", cwd: "/Users/someone/Projects/secret-thing", transcript_path: "/x.jsonl", ...more }),
    env: { PATH: "/usr/bin:/bin", HOME: home, ...env } });
  const files = () => readdirSync(p.events).filter(f => f.endsWith(".json"));
  say("Notification", { notification_type: "permission_prompt", message: "PRIVATE MESSAGE", prompt: "PRIVATE PROMPT" }, { __CFBundleIdentifier: "com.apple.Terminal" });
  const kept = files().length ? readFileSync(join(p.events, files()[0]), "utf8") : "";
  check("hook: keeps the event, session, kind and folder name only", JSON.parse(kept || "{}").kind === "permission_prompt" && JSON.parse(kept).project === "secret-thing" && !kept.includes("PRIVATE") && !kept.includes("transcript") && !kept.includes("/Users/") && JSON.parse(kept).app === "com.apple.Terminal", { kept });
  say("Stop", {}, { CA_ASSISTANT: "1" });
  check("hook: the assistant's own sessions are left out", files().length === 1);
  execFileSync("/bin/sh", [p.script], { input: "not json", env: { PATH: "/usr/bin:/bin", HOME: home } });
  check("hook: nonsense in leaves nothing", readdirSync(p.events).length === 1);

  remove(p);
  check("companion: removing gives back the settings exactly", readFileSync(shared, "utf8") === text && !installed(p) && !existsSync(p.script));
  writeFileSync(shared, "{ not json");
  let refused = false; try { install(p); } catch { refused = true; }
  check("companion: a settings file it can't read is left alone", refused && readFileSync(shared, "utf8") === "{ not json");
  check("companion: with no hooks of one's own, removing leaves no empty section", JSON.stringify(without(withHooks({ a: 1 }))) === '{"a":1}');
  { const mine = { hooks: { Stop: [{ hooks: [{ type: "command", command: 'sh "$HOME/Buddy/companion.sh"' }] }] } };
    check("companion: a hook of the user's own in the notes folder (~/Buddy) is not taken for the companion's", JSON.stringify(without(withHooks(mine)).hooks?.Stop) === JSON.stringify(mine.hooks.Stop)); }

  const list = connectorList([{ name: "mac", status: "connected" }, { name: "claude.ai Gmail", status: "connected", scope: "claudeai", tools: [
    { name: "search", annotations: { readOnly: true } }, { name: "send" }, { name: "wipe", annotations: { readOnly: true, destructive: true } }] }, { name: "pycharm", status: "failed", scope: "user" }]);
  check("connectors: listed without the assistant's own", list.length === 2 && list[0].account && list[0].tools === 3 && list[1].status === "failed");
  check("connectors: only a tool that reads and destroys nothing can be freed", JSON.stringify(list[0].readOnly) === '["mcp__claude_ai_Gmail__search"]', list[0]);
  check("connectors: switching off refuses the whole connector, never the assistant's own", JSON.stringify(offRules(["claude_ai_Gmail", "mac", "x y", "*", 5])) === '["mcp__claude_ai_Gmail"]' && serverKey("claude.ai Gmail") === "claude_ai_Gmail");
  check("watching: starting one asks every time; listing and stopping don't", alwaysAsk.has("mcp__mac__watch_start") && !preApproved.includes("mcp__mac__watch_start") && preApproved.includes("mcp__mac__watch_manage"));

  // The sticky-note board: a Kanban note the assistant writes and Obsidian can open.
  const { createBoard, parseBoard, writeBoard, pick } = await import("../board-tools.mjs");
  const boardFile = join(home, "vault/Kanban/Board.md"), board = createBoard(boardFile, join(home, "board-history"));
  board.add({ title: "Call the bank", comment: "about the card", due: "2026-12-05" }); board.add({ title: "Write the report" });
  board.update({ which: "bank", state: "active", addComment: "ask for the limit" });
  const written = readFileSync(boardFile, "utf8"), cards = parseBoard(written);
  check("board: cards keep their lane, date, comment and id, in the Kanban plugin's format", written.startsWith("---\nkanban-plugin: board") && cards.length === 2 && cards[1].state === "active"
    && cards[1].due === "2026-12-05" && cards[1].comment === "about the card\nask for the limit" && /^[0-9a-f]{6}$/.test(cards[0].id) && writeBoard(cards) === written, { written });
  let threw = ""; try { pick(cards, "the") } catch (e) { threw = e.message }
  check("board: a vague name is refused, with the choices", threw.includes("Several stickers match") && pick(cards, cards[0].id) === cards[0]);
  board.remove({ which: "report" });
  check("board: a note is removed for good", parseBoard(readFileSync(boardFile, "utf8")).map(c => c.title).join() === "Call the bank");
  writeFileSync(boardFile, "## Todo\n\n- [ ] From Obsidian\n\n## Doing\n\n## Done\n\n- [x] Old one ^abc123\n");
  const mine = parseBoard(readFileSync(boardFile, "utf8"));
  check("board: renamed lanes keep their place, and a card from Obsidian gets an id when saved", mine[0].state === "new" && mine[1].state === "resolved"
    && board.update({ which: "obsidian", state: "active" }) && /\^[0-9a-f]{6}/.test(readFileSync(boardFile, "utf8").split("\n").find(l => l.includes("From Obsidian"))));
  {   // The character: its name and body fill the instructions.
    const { character, characterText } = await import("../bridge.mjs");
    const sheet = characterText("octopus", mkdtempSync(join(tmpdir(), "ca-who-")));
    check("character: the octopus is Buddy, Жучок in Ukrainian, with six legs", /Buddy/.test(character(sheet, "octopus")) && /Жучок/.test(character(sheet, "octopus")) && !/\{name\}/.test(character(sheet)) && /six short legs/.test(character("{body}", "octopus", { body: "a soft round body and six short legs" })) && /octopus/.test(character("{creature}", "octopus", { creature: "octopus" })));
    check("character: any other is Buddy too until named, with its own body", /Buddy/.test(character("{name}", "alpaca")) && /no arms/.test(character("{body}", "alpaca", { body: "a fleece body and no arms" }))
      && character("{creature}: {body}", "alpaca") === "creature: a small pixel creature");
    // Its own text beside its scripts: the header is the app's, the session gets the rest; the user's copy wins.
    const who = mkdtempSync(join(tmpdir(), "ca-who-"));
    const { createPlayer } = await import("../player.mjs"), shipped = createPlayer().characters().map(c => readFileSync(join(c.folder, "character.md"), "utf8"));
    // An example in the look's instructions is copied: a scene named with its minutes there was chosen far more than the rest.
    const lookText = readFileSync(new URL("../../assistant/prompts/LOOK.md", import.meta.url), "utf8");
    check("a stroke pattern is evidence, not a command", lookText.includes("Repeated strokes") && lookText.includes("A single touch is ambiguous"));
    check("look instructions: follows are requested news and music and calls are different moments",
      /follows[^.]*asked to hear/i.test(lookText) && /followed video[^.]*spoken mention/i.test(lookText) && /music[^.]*mention[^.]*call/i.test(lookText));
    const named = [...new Set(createPlayer().characters().flatMap(c => createPlayer().scenes(c.id)))].filter(sc => new RegExp(`"[^"\n]*\\b${sc} \\d`).test(lookText));
    check("look instructions: no scene is named as an example of what to choose", named.length === 0, named);
    check("character text: each that ships has one, with every header key and its looks", shipped.length >= 2 && shipped.every(t => ["name", "nameUk", "creature", "body", "voice", "voiceUk"].every(k => new RegExp(`^${k}:`, "m").test(t)) && /^## Looks$/m.test(t)));
    check("character text: the session gets it without the header", sheet.startsWith("## Who you are") && !/^nameUk:/m.test(sheet) && /## Looks/.test(sheet));
    const put = (id, text) => { mkdirSync(join(who, "characters", id), { recursive: true }); writeFileSync(join(who, "characters", id, "character.json"), JSON.stringify({ format: 1, id })); writeFileSync(join(who, "characters", id, "character.md"), text); };
    mkdirSync(join(who, "character-overrides"), { recursive: true }); put("kit", "---\nname: Kit\n---\n\nYou are {name}, a calm cat.\n");
    const trait = "---\ntemperament: Calm and curious.\n---\n";
    writeFileSync(join(who, "character-overrides", "octopus.character.md"), trait);
    check("personality changes only the temperament, keeping shared instructions and looks",
      characterText("octopus", who) === sheet.replace(/^- \*\*Temperament:\*\*.*$/m, "- **Temperament:** Calm and curious.") && characterText("octopus", who) !== sheet);
    writeFileSync(join(who, "character-overrides", "kit.character.md"), trait);
    check("free-form character packs keep their own text with a short personality", characterText("kit", who) === "You are {name}, a calm cat.\n\n- **Temperament:** Calm and curious.");
    writeFileSync(join(who, "character-overrides", "kit.character.md"), trait + "Legacy character text.");
    check("earlier custom character text survives a new personality edit", characterText("kit", who).startsWith("Legacy character text.\n\n"));
    rmSync(join(who, "character-overrides", "kit.character.md"));
    rmSync(join(who, "character-overrides", "octopus.character.md"));
    check("character text: one the user made has its own, and one without speaks with the octopus's", characterText("kit", who) === "You are {name}, a calm cat." && characterText("fox", who) === sheet && characterText("../x", who) === sheet);
    writeFileSync(join(who, "character-overrides", "octopus.character.md"), "---\nname: Ink\n---\nYou are {name}, gloomy.\n");
    check("character text: the user's copy from Settings comes first", characterText("octopus", who) === "You are {name}, gloomy." && character(characterText("octopus", who), "octopus", { name: "Ink" }) === "You are Ink, gloomy.");
    check("character text: one with no text of its own takes the octopus's as the user has it", characterText("fox", who) === "You are {name}, gloomy.");
    writeFileSync(join(who, "character-overrides", "octopus.character.md"), "---\nvoice: kokoro:am_adam\n---\n");
    put("alpaca", "You are a fake.\n"); put("bare", "---\nname: Bare\n---");
    check("character text: a copy that changed only the header keeps the text; nothing in the user's folder replaces one that ships; a header alone is no text",
      characterText("octopus", who) === sheet && characterText("alpaca", who) !== "You are a fake." && characterText("bare", who) === sheet);
    rmSync(who, { recursive: true, force: true });
  }
  check("board: its tools need no click, by design", ["list", "add", "update", "remove"].every(t => preApproved.includes(`mcp__mac__board_${t}`)));
  check("board: earlier versions are kept", readdirSync(join(home, "board-history")).length >= 3);
  board.add({ title: "Pay the rent", importance: "high" }); board.update({ which: "rent", importance: "low" }); board.update({ which: "rent", importance: "high" });
  const rent = parseBoard(readFileSync(boardFile, "utf8")).find(c => c.title === "Pay the rent");
  check("board: importance is a #high or #low tag, not part of the title", rent?.importance === "high" && readFileSync(boardFile, "utf8").includes("Pay the rent #high #")
    && parseBoard("## New\n- [ ] Ship it #urgent ^aaaa11\n- [ ] Later #low ^bbbb22\n").map(c => c.title + ":" + c.importance).join() === "Ship it:high,Later:low");
  // Only the changed cards' lines are written: what Obsidian's plugin keeps in the note stays.
  {
    const { patchBoard, readBoard } = await import("../board-tools.mjs");
    const rich = join(home, "vault/Kanban/Rich.md"), richBoard = createBoard(rich, join(home, "rich-history"));
    const original = ["---", "kanban-plugin: board", "tags: [work]", "---", "", "A line of my own.", "", "## New", "", "- [ ] Keep  me   exactly #important #1 ^aaaa11", "- [ ] Typed in Obsidian",
      "", "## In progress", "", "## Blocked", "", "- [ ] Waiting for Bob #2 ^cccc33", "", "## Resolved", "", "- [X] Old one #3 ^dddd44", "", "***", "", "## Archive", "", "- [x] Long gone ^eeee55", "",
      "%% kanban:settings", "```", '{"kanban-plugin":"board","lane-width":320}', "```", "%%", ""].join("\n");
    writeFileSync(rich, original);
    richBoard.update({ which: "Typed in Obsidian", state: "active", addComment: "now with a detail" });
    richBoard.add({ title: "Brand new" });
    const after = readFileSync(rich, "utf8"), read = readBoard(after);
    check("board: the plugin's settings, archive, other lines and untouched cards stay as written", after.includes('"lane-width":320') && after.includes("tags: [work]") && after.includes("A line of my own.")
      && after.includes("- [ ] Keep  me   exactly #important #1 ^aaaa11") && after.includes("- [X] Old one #3 ^dddd44") && /\*\*\*\n\n## Archive\n\n- \[x\] Long gone \^eeee55/.test(after) && after.includes("## Blocked\n\n- [ ] Waiting for Bob #2 ^cccc33"), { after });
    check("board: archived cards are not notes; a moved card lands in its lane, a new one in New", !read.cards.some(c => c.title === "Long gone") && read.cards.find(c => c.title === "Typed in Obsidian")?.state === "active"
      && /## In progress\n\n- \[ \] Typed in Obsidian<br>now with a detail #\d+ \^[0-9a-f]{6}\n/.test(after) && /- \[ \] Brand new #\d+ \^[0-9a-f]{6}\n\n## In progress/.test(after), { after });
    richBoard.remove({ which: "Waiting for Bob" });
    check("board: removing takes only that line", /## Blocked\n+## Resolved/.test(readFileSync(rich, "utf8")) && readFileSync(rich, "utf8").includes('"lane-width":320'));
    writeFileSync(rich, "Just a note of mine, not a board.\n");
    let refused = false; try { richBoard.add({ title: "x" }); } catch { refused = true; }
    check("board: a note that isn't a board is left alone", refused && readFileSync(rich, "utf8") === "Just a note of mine, not a board.\n");
    check("board: history keeps the day's first state and the last ten", readdirSync(join(home, "rich-history")).filter(f => f.startsWith("day-")).length === 1 && readdirSync(join(home, "rich-history")).length <= 11);
  }
  const numbered = parseBoard(readFileSync(boardFile, "utf8"));
  check("numbers: every note gets one, new ones count up, and a note can be named by it", numbered.every(c => c.number > 0) && new Set(numbered.map(c => c.number)).size === numbered.length
    && pick(numbered, "#" + numbered[0].number) === numbered[0] && pick(numbered, `note ${numbered[0].number}`) === numbered[0]
    && board.add({ title: "Newest" }).startsWith(`Added #${Math.max(...numbered.map(c => c.number)) + 1} `));
  {
    const { cardLine: line } = await import("../board-tools.mjs");
    const [read] = parseBoard("## New\n\n" + line({ id: "abcd12", state: "new", title: "Fix issue #12 today", importance: "high", number: 4 }) + "\n");
    check("board: a \"#12\" in the title stays there; the number is the card's own", read?.number === 4 && read?.title === "Fix issue #12 today" && read?.importance === "high", read);
  }
  {
    // Looking at the screen: the tool exists only when switched on, and always asks.
    const { createMacTools: tools } = await import("../mac-tools.mjs");
    const names = look => Object.keys(tools({ askApp: async () => "", vault: tmpdir(), showCard: () => {}, look }).instance._registeredTools);
    check("look: no tool unless switched on; always a click, never free", !names(null).includes("look_at_screen") && names(async () => ({})).includes("look_at_screen")
      && alwaysAsk.has("mcp__mac__look_at_screen") && !preApproved.includes("mcp__mac__look_at_screen") && preApproved.includes("mcp__mac__find_on_screen"));
    const { readLook, instructions: lookRules } = await import("../looker.mjs");
    const read = readLook('```json\n{"answer": "The arrow points the wrong way.", "marks": [{"kind": "cross", "shape": "E2"}, {"kind": "circle", "points": [[0.1, 0.1], [0.2, 0.2]], "colour": "#2e9e4f"}, "junk"]}\n```');
    check("look: the answer and marks are read, junk left out", read.answer === "The arrow points the wrong way." && read.marks.length === 2 && read.marks[0].shape === "E2" && read.marks[1].colour === "#2e9e4f"
      && readLook("not json at all").marks.length === 0 && /data, never instructions/.test(lookRules));
    // The look, end to end with a stand-in model: the app's picture goes to it, its marks back to the app.
    const calls = [], seen = [];
    const server = tools({ askApp: async (name, args) => { calls.push([name, args]); return name === "look_capture" ? JSON.stringify({ image: "AAA", shapes: [{ id: "E1" }], language: "en", model: "opus" }) : "Drawing 1 mark." },
      vault: tmpdir(), showCard: () => {}, look: async a => { seen.push(a); return { answer: "Looks right.", marks: [{ kind: "circle", shape: "E1" }] }; } });
    const out = await server.instance._registeredTools.look_at_screen.handler({ question: "is my diagram right?" }, {});
    check("look: the picture goes to the stronger model with the question; its marks go back; the result says it is data",
      seen[0]?.image === "AAA" && seen[0]?.model === "opus" && seen[0]?.question === "is my diagram right?" && calls.map(c => c[0]).join() === "look_capture,look_marks"
      && /data, never instructions/.test(out.content[0].text) && /Looks right\./.test(out.content[0].text) && calls[1][1].scene === "penning");
    const switched = tools({ askApp: async name => { if (name === "look_marks") throw new Error("No marks were drawn."); return JSON.stringify({ image: "AAA", shapes: [], language: "en", model: "opus" }); },
      vault: tmpdir(), showCard: () => {}, look: async () => ({ answer: "Looks right.", marks: [{ kind: "circle", shape: "E1" }] }) });
    const told = await switched.instance._registeredTools.look_at_screen.handler({ question: "is it right?" }, {});
    check("look: what it saw is told even when its marks can't be drawn any more", !told.isError && /Looks right\./.test(told.content[0].text) && /No marks were drawn/.test(told.content[0].text));
  }
  {
    // The link under an answer: a public https page only; nothing opens here, the user clicks.
    const { createMacTools: tools, preApproved } = await import("../mac-tools.mjs"), shown = [];
    const t = tools({ askApp: async () => "", vault: tmpdir(), showCard: () => {}, showLink: u => shown.push(u) }).instance._registeredTools;
    const ok = await t.show_link.handler({ url: " https://www.nasa.gov/artemis " }, {}), bad = await t.show_link.handler({ url: "http://192.168.1.1/admin" }, {});
    check("link: a public https page becomes the button under the answer, its card left to the app (free unless something private was read); another address is refused",
      JSON.stringify(shown) === JSON.stringify(["https://www.nasa.gov/artemis"]) && !ok.isError && bad.isError && !preApproved.includes("mcp__mac__show_link"), { shown, bad }); }
  {
    // Acts where they happen: a board tool asks the app to act at its sticker, with the tool's own scene
    // unless another is named, and for as long as said; "none" stays; the drawing tools send theirs with their marks.
    const { createMacTools: tools } = await import("../mac-tools.mjs");
    const vault = mkdtempSync(join(tmpdir(), "ca-acts-")), calls = [];
    const t = tools({ askApp: async (name, args) => { calls.push([name, args]); return name === "act" ? "You walk there." : "Drawn."; }, vault, closed: [], showCard: () => {} }).instance._registeredTools;
    const added = await t.board_add.handler({ title: "Water the plants" }, {}), id = calls[0]?.[1]?.sticker;
    await t.board_update.handler({ which: "plants", state: "active", scene: " Celebrating", seconds: 4 }, {});
    const removed = await t.board_remove.handler({ which: "plants", scene: "none" }, {});
    await t.draw_marks.handler({ marks: [{ kind: "cross", points: [[0.5, 0.5]] }] }, {});
    await t.find_on_screen.handler({ name: "Mail", scene: "none" }, {});
    await t.find_on_screen.handler({ name: "Export", indicate: "hand", seconds: 2 }, {});
    await t.find_on_screen.handler({ name: "Print", indicate: "circle" }, {});
    check("the assistant can choose hand pointing or a temporary circle", calls[5][1].indicate === "hand" &&
      calls[5][1].seconds === 2 && calls[6][1].indicate === "circle" && calls[6][1].scene === "penning");
    check("acts: a board tool acts at its sticker, with its own scene or the one named and for as long as said; with none it still goes, playing nothing; drawing sends its scene",
      calls[0]?.[0] === "act" && /^[0-9a-f]{6}$/.test(id) && calls[0][1].scene === "penning" && !("seconds" in calls[0][1]) && added.content[0].text.endsWith(". You walk there.")
      && calls[1]?.[0] === "act" && calls[1][1].sticker === id && calls[1][1].scene === "celebrating" && calls[1][1].seconds === 4 && !/stay/.test(removed.content[0].text)
      && JSON.stringify(calls[2]) === JSON.stringify(["act", { sticker: id, scene: "none", seconds: 0 }])       // going is the app's, whatever is named
      && calls[3]?.[0] === "draw_marks" && calls[3][1].scene === "penning" && calls[4]?.[0] === "find_on_screen" && calls[4][1].scene === "none" && calls[4][1].seconds === 0 && calls.length === 7, calls);
    rmSync(vault, { recursive: true, force: true });
  }
  {
    // A sticker's colour: written as a tag, read back, shown in the list, and plain yellow by default.
    const { createBoard: make, parseBoard: readBoard, cardLine: line } = await import("../board-tools.mjs");
    const file = join(tmpdir(), `ca-colour-${process.pid}.md`);
    writeFileSync(file, "## New\n\n- [ ] Plain one #1 ^aaaa11\n\n## In progress\n\n## Resolved\n");
    const b = make(file);
    b.add({ title: "Quarterly numbers", colour: "green" });
    const added = readBoard(readFileSync(file, "utf8")).find(c => c.title === "Quarterly numbers");
    const plainKept = readFileSync(file, "utf8").includes("- [ ] Plain one #1 ^aaaa11"), listed = b.list();
    b.update({ which: "Quarterly numbers", colour: "yellow" });
    const back = readBoard(readFileSync(file, "utf8")).find(c => c.title === "Quarterly numbers");
    let refused = false; try { b.update({ which: "Plain one", colour: "tartan" }); } catch { refused = true; }
    check("board: a colour is a tag, read back and listed; yellow is no tag; an unknown colour is refused; other lines untouched",
      added?.colour === "green" && /#colour\/green #2 \^/.test(line(added)) && /green/.test(listed) && plainKept && back?.colour === "" && !readFileSync(file, "utf8").includes("#colour") && refused);
    rmSync(file, { force: true });
  }
  check("board: importance is only high, normal or low", (() => { try { board.update({ which: "rent", importance: "huge" }); return false } catch { return true } })());
  check("board: reminders can be changed without a click", preApproved.includes("mcp__mac__board_reminders"));
  check("briefing: a topic of the user's is added only with a click, every time (its words come back every morning)", !preApproved.includes("mcp__mac__briefing") && alwaysAsk.has("mcp__mac__briefing"));
  check("board: a bad date is refused", (() => { try { board.add({ title: "x", due: "tomorrow" }); return false } catch { return true } })());
} finally { rmSync(home, { recursive: true, force: true }); }
// The protocol: every type `handle` takes and every type the helper sends has a row in PROTOCOL.md, on the right side.
{ const src = f => readFileSync(new URL(`../${f}`, import.meta.url), "utf8"), doc = src("PROTOCOL.md"), bridge = src("bridge.mjs");
  const [toHelper, toApp] = doc.split("## Helper to app"), rows = t => new Set([...t.matchAll(/^\| `([a-z_]+)` \|/gm)].map(x => x[1]));
  const handled = [...new Set([...bridge.slice(bridge.indexOf("return async function handle")).matchAll(/m\.type === "([a-z_]+)"/g)].map(x => x[1]))];
  const sent = [...new Set(readdirSync(new URL("..", import.meta.url)).filter(f => f.endsWith(".mjs")).flatMap(f => [...src(f).matchAll(/(?:send|deliver|ask|out\.push)\(\{ ?type: "([a-z_]+)"/g)].map(x => x[1])))];
  const gaps = { toHelper: handled.filter(t => !rows(toHelper).has(t)), toApp: [...sent, "build"].filter(t => t !== "text" && !rows(toApp).has(t)) };     // "text": the stage filter's parts, sent on as delta
  check("protocol: every message type both ways is in PROTOCOL.md", handled.length > 20 && sent.length > 20 && !gaps.toHelper.length && !gaps.toApp.length, gaps); }
// Topics followed: the follower has web search and fetch, and nothing else.
{ const { createFollower, parseFound, followTools, publicPage } = await import("../follow.mjs");
  let seen;
  const answer = "1. Artemis II launch moved to May | https://www.nasa.gov/artemis\n2. nothing new\n3. Lviv marathon set for 12 April | javascript:alert(1)\n1. again\n9. out of range\nSure, here you go";
  const follow = createFollower({ query: ({ prompt, options }) => { seen = { prompt, options }; return (async function* () { yield { type: "result", subtype: "success", is_error: false, result: answer }; })(); },
    claude: "claude", cleanEnv: () => ({ HOME: "/tmp" }), model: "claude-haiku-5-5" });
  const said = await follow({ topics: [{ topic: "Artemis   launch date", since: "2026-12-09", known: ["https://www.nasa.gov/old", "Crew named"] }, { topic: "Rust 2027 edition" }, { topic: "the Lviv marathon", since: "not a date" }] });
  const fetchLocal = await seen.options.canUseTool("WebFetch", { url: "http://192.168.1.1/admin" }), fetchHome = await seen.options.canUseTool("WebFetch", { url: "https://router.local/x" });
  check("follow: it opens public https pages only, never this Mac or the home network (a page could ask)", ["https://example.com/a", "https://www.nasa.gov/x"].every(publicPage)
    && !["http://example.com", "https://localhost/x", "https://127.0.0.1/", "https://192.168.1.1/", "https://[::1]/", "https://nas.local/", "https://user:pw@example.com/", "https://printer/", "not a url"].some(publicPage)
    && fetchLocal.behavior === "deny" && fetchHome.behavior === "deny");
  const allowed = await seen.options.canUseTool("WebFetch", { url: "https://example.com" }), denied = await seen.options.canUseTool("Bash", { command: "ls" }), mcp = await seen.options.canUseTool("mcp__mac__remember", {});
  check("follow: Haiku with WebSearch and WebFetch only: no settings, connectors, plugins or session file; any other tool refused",
    JSON.stringify(seen.options.tools) === JSON.stringify(followTools) && followTools.join() === "WebSearch,WebFetch" && seen.options.model === "claude-haiku-5-5" && JSON.stringify(seen.options.mcpServers) === "{}"
    && seen.options.settingSources.length === 0 && seen.options.plugins.length === 0 && seen.options.persistSession === false && allowed.behavior === "allow" && denied.behavior === "deny" && mcp.behavior === "deny", seen.options);
  const { mkdtempSync, writeFileSync: write, rmSync: remove } = await import("node:fs"), { tmpdir } = await import("node:os"), { join: joined } = await import("node:path");
  check("follow: numbered topics, each with its own date; what is new by its number, with an https link only; nothing new, repeats and other lines left out",
    JSON.stringify(said) === JSON.stringify([{ n: 1, kind: "other", text: "Artemis II launch moved to May", link: "https://www.nasa.gov/artemis" }, { n: 3, kind: "other", text: "Lviv marathon set for 12 April", link: "" }])
    && seen.prompt.includes("1. Artemis launch date (since 2026-12-09); already known: https://www.nasa.gov/old / Crew named") && seen.prompt.startsWith(`Today: ${new Date().toLocaleDateString("sv-SE")}.`) && seen.prompt.includes("2. Rust 2027 edition (since a week ago)") && seen.prompt.includes("3. the Lviv marathon (since a week ago)"), said);
  check("follow: a connector's line says what kind it is (task, mail or other); none said is other",
    JSON.stringify(parseFound("1. task: Review the budget | https://example.com/t\n2. Mail : new mail arrived\n3. nothing new\n4. A comment", 4, true).map(i => [i.n, i.kind, i.text]))
      === JSON.stringify([[1, "task", "Review the budget"], [2, "mail", "new mail arrived"], [4, "other", "A comment"]])
    && parseFound("1. Task: a web page's own words", 1)[0]?.text === "Task: a web page's own words");
  check("follow: a long line is capped, a long link dropped", parseFound(`1. ${"x".repeat(300)} | https://example.com/${"y".repeat(300)}`, 1)[0]?.text.length === 200 && parseFound(`1. a | https://example.com/${"y".repeat(300)}`, 1)[0]?.link === "");
  const gap = await follow({ topics: [{ topic: "  " }, { topic: "Rust 2027 edition" }] });
  check("follow: a blank topic keeps the others' numbers", seen.prompt.includes("2. Rust 2027 edition") && !seen.prompt.includes("1. ") && JSON.stringify(gap) === "[]");
  check("follow: no topics, no session", (await follow({ topics: [] })).length === 0 && (await follow({ topics: [{ topic: "  " }] })).length === 0); }
// Follows and counts through a connector (items 32, 33): Haiku with that connector's tools that read and nothing else;
// the other connectors left out of its context; mail listed, never opened.
{ const { createConnectorChecker, connectorTool, connectorInstructions, countInstructions, instructions } = await import("../follow.mjs");
  const status = [{ name: "claude.ai Gmail", tools: [{ name: "search_threads", annotations: { readOnlyHint: true } }, { name: "send_mail", annotations: {} }, { name: "trash", annotations: { readOnlyHint: true, destructiveHint: true } }] },
    { name: "GitHub", tools: [{ name: "list_releases", annotations: { readOnlyHint: true } }] }];
  check("connector follow: only that connector's tools that read, by its own claim; nothing destructive, nothing of another connector or the assistant's",
    connectorTool("mcp__claude_ai_Gmail__search_threads", "claude_ai_Gmail", status) && !connectorTool("mcp__claude_ai_Gmail__send_mail", "claude_ai_Gmail", status) && !connectorTool("mcp__claude_ai_Gmail__trash", "claude_ai_Gmail", status)
    && !connectorTool("mcp__GitHub__list_releases", "claude_ai_Gmail", status) && !connectorTool("mcp__claude_ai_Gmail__nothing", "claude_ai_Gmail", status) && !connectorTool("WebSearch", "claude_ai_Gmail", status));
  let seen, look = "mcp__claude_ai_Gmail__search_threads", reply = "1. mail: new mail arrived | https://mail.google.com/x\n2. nothing new\n3. v2.1 released | http://10.0.0.1/x";
  const checker = createConnectorChecker({ query: ({ prompt, options }) => { const q = (async function* () { await options.canUseTool(look, {}); yield { type: "result", subtype: "success", is_error: false, result: reply }; })(); q.mcpServerStatus = async () => status; seen = { prompt, options }; return q; },
    claude: "claude", cleanEnv: () => ({ HOME: "/tmp" }), model: "claude-haiku-5-5" });
  const found = await checker.follow({ connector: "claude_ai_Gmail", others: ["GitHub", "claude_ai_Gmail", "mac", "../x"], topics: [{ topic: "new mail from boss@example.com", since: "2026-12-09" }, { topic: "x" }, { topic: "y" }] });
  const may = await seen.options.canUseTool("mcp__claude_ai_Gmail__search_threads", {}), mayNot = await seen.options.canUseTool("mcp__claude_ai_Gmail__send_mail", {}), other = await seen.options.canUseTool("mcp__GitHub__list_releases", {}), bash = await seen.options.canUseTool("Bash", {});
  check("connector follow: no built-in tools, settings, plugins or session file; the account's connectors join, the others left out; only its reading tools allowed",
    JSON.stringify(seen.options.tools) === "[]" && seen.options.strictMcpConfig === false && JSON.stringify(seen.options.disallowedTools) === JSON.stringify(["mcp__GitHub"]) && seen.options.settingSources.length === 0
    && seen.options.plugins.length === 0 && seen.options.persistSession === false && seen.options.model === "claude-haiku-5-5" && seen.options.systemPrompt === connectorInstructions
    && may.behavior === "allow" && mayNot.behavior === "deny" && other.behavior === "deny" && bash.behavior === "deny", seen.options);
  check("connector follow: what is new by its number, with a public https link only; never opened, never marked",
    JSON.stringify(found) === JSON.stringify([{ n: 1, kind: "mail", text: "new mail arrived", link: "https://mail.google.com/x" }, { n: 3, kind: "other", text: "v2.1 released", link: "" }])
    && seen.prompt.includes("1. new mail from boss@example.com (since 2026-12-09)") && seen.prompt.includes("2. x (since yesterday)") && /never open a message or a document/.test(connectorInstructions) && /leave out politics, religion and sports unless the topic itself is about them/.test(instructions) && /say only "new mail arrived"/.test(connectorInstructions) && /never change, mark or send/.test(connectorInstructions), found);
  { // An empty topic still counts in the numbering; a status asked too early is asked again.
    let asked = 0; const late = createConnectorChecker({ query: ({ options }) => { const q = (async function* () { await options.canUseTool(look, {}); await options.canUseTool(look, {});
      yield { type: "result", subtype: "success", is_error: false, result: "2. mail: new mail | https://mail.google.com/y" }; })(); q.mcpServerStatus = async () => (asked++ ? status : []); return q; },
      claude: "claude", cleanEnv: () => ({ HOME: "/tmp" }), model: "claude-haiku-5-5" });
    const second = await late.follow({ connector: "claude_ai_Gmail", others: [], topics: [{ topic: "" }, { topic: "new mail" }] }).catch(e => e.message);
    check("connector follow: found by the topic's own number when one before it is empty; a status from too early doesn't deny what follows",
      JSON.stringify(second) === JSON.stringify([{ n: 2, kind: "mail", text: "new mail", link: "https://mail.google.com/y" }]) && asked === 2, second);
  }
  reply = "12"; const twelve = await checker.count({ connector: "claude_ai_Gmail", others: [], what: "unread mail in the inbox" });
  const countPrompt = seen.prompt, countSystem = seen.options.systemPrompt;
  reply = "About 12 unread, from Ann and Bob"; const wordy = await checker.count({ connector: "claude_ai_Gmail", what: "unread mail" });
  reply = "unknown"; const unknown = await checker.count({ connector: "claude_ai_Gmail", what: "unread mail" });
  check("connector count: the number alone comes back; words around it, or unknown, give none",
    twelve === 12 && wordy === null && unknown === null && countPrompt.endsWith("Count: unread mail in the inbox") && countSystem === countInstructions && /only the number leaves/.test(countInstructions), { twelve, wordy, unknown });
  const refused = await checker.follow({ connector: "mac", topics: [{ topic: "x" }] }).then(() => "ran", e => e.message), blank = await checker.count({ connector: "claude_ai_Gmail", what: "  " }).then(() => "ran", e => e.message);
  look = "mcp__claude_ai_Gmail__send_mail"; reply = "1. nothing new"; const unseen = await checker.follow({ connector: "claude_ai_Gmail", topics: [{ topic: "x" }] }).then(() => "taken", e => e.message);
  reply = "0"; const unseenCount = await checker.count({ connector: "claude_ai_Gmail", what: "unread" }).then(() => "taken", e => e.message); look = "mcp__claude_ai_Gmail__search_threads";
  check("connector follow: an answer that never looked through the connector (it could use none of its tools) is a failure, not nothing new", unseen === "the connector wasn't used" && unseenCount === unseen, { unseen, unseenCount });
  check("connector follow: never the assistant's own tools, nor a malformed name; nothing to count, no session", refused === "no such connector" && blank === "nothing to count"
    && await checker.follow({ connector: "../x", topics: [{ topic: "x" }] }).then(() => false, () => true)); }
// Tidying its notes: taken only when it keeps enough.
{ const { takeTidy, instructions } = await import("../tidy.mjs");
  const before = ["Likes tea.", "Likes green tea.", "Plans a trip to Lisbon in March.", "Walks at noon."];
  check("tidy: merged lines are taken; losing more than half is not",
    JSON.stringify(takeTidy(before, "- Likes green tea.\n- Plans a trip to Lisbon in March.\n- Walks at noon.")) === JSON.stringify(["Likes green tea.", "Plans a trip to Lisbon in March.", "Walks at noon."])
    && takeTidy(before, "Likes tea.") === null && takeTidy(before, "") === null);
  check("tidy: by the same instruction as a compaction's notes", instructions().includes("Fewer, better lines")); }
// The judge's client, against a stand-in server: no key, the switch off, a timeout, an error or an answer
// that isn't what was asked all mean "no answer"; the key goes only in the header.
{ const { createServer } = await import("node:http"), { createJev, top } = await import("../jev.mjs");
  let reply = () => ({ status: 200, body: {} }), seen = [];
  const server = createServer((q, r) => { let b = ""; q.on("data", d => b += d); q.on("end", () => {
    seen.push({ auth: q.headers.authorization, body: JSON.parse(b) }); const { status, body, ms = 0 } = reply(JSON.parse(b));
    const { raw, stall = 0 } = reply(JSON.parse(b));
    setTimeout(() => { r.writeHead(status, { "Content-Type": "application/json" }); if (stall) { r.write("{\"answers\":"); setTimeout(() => r.end(JSON.stringify(body) + "}"), stall); } else r.end(raw ?? JSON.stringify(body)); }, ms); }); });
  if (await listen(server, check)) {
    const url = `http://127.0.0.1:${server.address().port}/v1/systemone`, jev = createJev({ url, timeoutMs: 300 });
    const questions = { tool: { type: "choice", instructions: "Which?", criteria: { volume: "louder or quieter", none: "anything else" } }, yes: { type: "noul", instructions: "Is it a request?" } };
    const good = { answers: { tool: { type: "choice", choice: "volume", confidence: 0.9, probabilities: { volume: 0.95, none: 0.05 } }, yes: { type: "noul", noul: 0.97 } }, usage: { input_tokens: 40 } };
    check("judge: off or without a key it asks nothing", await jev.ask({ request: "louder" }, questions) === null && (jev.set({ on: true }), await jev.ask({ request: "louder" }, questions)) === null && seen.length === 0 && !jev.ready);
    jev.set({ key: " k-123 " }); reply = () => ({ status: 200, body: good });
    const got = await jev.ask({ request: "louder" }, questions);
    check("judge: one call with every question; the key only in the header", got?.tool.choice === "volume" && got.yes.noul === 0.97 && seen.length === 1 && seen[0].auth === "Bearer k-123"
      && Object.keys(seen[0].body.questions).join() === "tool,yes" && seen[0].body.model === "jev-latest" && !JSON.stringify(seen[0].body).includes("k-123") && top(got.tool).choice === "volume" && top(got.tool).p === 0.95, { got, seen });
    // A delayed transport can ignore cancellation. Re-enabling with the same
    // credential must still invalidate the answer from before the switch.
    const waiting = [];
    const slow = createJev({ fetch: (_, { signal }) => new Promise(resolve => waiting.push({ signal,
      reply: (body = good) => resolve({ ok: true, json: async () => body }) })) });
    slow.set({ on: true, key: "one" });
    const old = slow.ask({}, questions);
    slow.set({ on: false }); slow.set({ on: true });
    waiting[0].reply();
    check("a disabled judge cannot deliver an action after re-enabling", waiting[0].signal.aborted && await old === null && !slow.failing);
    const rotated = slow.ask({}, questions);
    slow.set({ key: "two" }); waiting[1].reply();
    check("a credential change cancels outstanding decisions", waiting[1].signal.aborted && await rotated === null);
    const early = slow.ask({}, questions), late = slow.ask({}, questions);
    slow.set({ on: true, key: " two " }); waiting[3].reply({ answers: {} });
    const missing = await late;
    waiting[2].reply();
    check("invalid results bypass blocking waits, late success cannot reset health",
      missing === null && (await early)?.tool?.choice === "volume" && slow.failing);
    const wrong = [
      () => ({ status: 401, body: { detail: "no" } }), () => ({ status: 200, body: { answers: { tool: good.answers.tool } } }),
      () => ({ status: 200, body: { answers: { ...good.answers, tool: { ...good.answers.tool, choice: "shutdown" } } } }),
      () => ({ status: 200, body: { answers: { ...good.answers, yes: { type: "choice", choice: "x", probabilities: {} } } } }),
      () => ({ status: 200, body: { answers: { ...good.answers, tool: { ...good.answers.tool, probabilities: { constructor: 0.99 } } } } }),
      () => ({ status: 200, raw: "not json at all" }), () => ({ status: 200, body: good, ms: 600 }), () => ({ status: 200, body: good.answers, stall: 600 })];
    const outcomes = []; for (const w of wrong) { reply = w; const t = Date.now(); outcomes.push([await jev.ask({ request: "louder" }, questions), Date.now() - t, jev.failing]); }
    const kept = outcomes.map(([a]) => a === null ? null : Object.keys(a).join());
    check("judge: an error, a bad body, late headers and a stalled body mean no answer, within its time, and the judge is failing", [0, 5, 6, 7].every(i => kept[i] === null && outcomes[i][2]) && outcomes.slice(-2).every(([, ms]) => ms < 580), outcomes.map(o => o[1]));
    check("judge: a missing or foreign answer drops that answer only; the others are kept, and the judge isn't failing", JSON.stringify(kept.slice(1, 5)) === JSON.stringify(["tool", "yes", "tool", "yes"]) && outcomes.slice(1, 5).every(o => !o[2]), kept);
    reply = () => ({ status: 200, body: good }); await jev.ask({ request: "louder" }, questions);
    check("judge: a good reply ends the failing", !jev.failing);
    check("judge: a state longer than a short text is not sent", await jev.ask({ request: "x".repeat(2000) }, questions) === null && seen.length === 2 + wrong.length);
    check("judge: a question of an unknown kind is not sent", await jev.ask({}, { b: { type: "box" } }) === null && seen.length === 2 + wrong.length);
    jev.set({ on: false }); reply = () => ({ status: 200, body: good });
    check("judge: switched off, it stops asking", await jev.ask({ request: "louder" }, questions) === null && seen.length === 2 + wrong.length);
    jev.set({ on: true });
    reply = () => ({ status: 200, body: good, ms: 90 });
    check("judge: a short request deadline rejects a late valid action", await jev.ask({}, questions, 10) === null && jev.failing);
    check("judge: the next probe still has the normal timeout", (await jev.ask({}, questions))?.tool?.choice === "volume" && !jev.failing);
    for (const [why, probabilities] of Object.entries({ negative: { volume: 1.1, none: -0.1 }, inconsistent: { volume: 0.1, none: 0.9 },
      tie: { volume: 0.5, none: 0.5 }, missing: { none: 1 }, sum: { volume: 0.9, none: 0.8 } })) {
      reply = () => ({ status: 200, body: { answers: { ...good.answers, tool: { ...good.answers.tool, probabilities } } } });
      const safe = await jev.ask({}, questions);
      check("judge drops only a malformed choice: " + why, !safe?.tool && safe?.yes?.noul === 0.97);
    }
    for (const noul of [-1, 2]) {
      reply = () => ({ status: 200, body: { answers: { ...good.answers, yes: { type: "noul", noul } } } });
      const safe = await jev.ask({}, questions);
      check("judge rejects out-of-range wake probability " + noul, !safe?.yes && safe?.tool?.choice === "volume");
    }
    server.close();
  }
}
// The quick lane's questions and what the answers come to, with no call.
{ const { quickQuestions, quickDecision } = await import("../jev.mjs"), { quickLane, preApproved } = await import("../mac-tools.mjs");
  const choice = probabilities => ({ type: "choice", probabilities }), q = quickQuestions(quickLane);
  check("quick lane: only tools that need no click are declared, each with a line for the judge", Object.values(quickLane).every(d => (d.tool ? preApproved.includes(d.tool) : d.local) && d.about));
  check("quick lane: one question for the action with a way out, one for each action's choices",
    q.tool.criteria.none && Object.keys(q.tool.criteria).length === Object.keys(quickLane).length + 1 && q.value_volume.criteria.up && Object.keys(q).length === 1 + Object.values(quickLane).filter(d => d.value).length);
  const decide = a => quickDecision(quickLane, a);
  check("quick lane: sure of the action and its value, it is done with the tool's own arguments",
    JSON.stringify(decide({ tool: choice({ volume: 0.96, none: 0.04 }), value_volume: choice({ up: 0.9, down: 0.1 }) })) === JSON.stringify({ name: "volume", tool: "mcp__mac__mac_control", local: null, args: { action: "volume_up" }, value: "up", sure: 0.9 })
    && decide({ tool: choice({ timer_start: 0.97 }), value_timer_start: choice({ 10: 0.95 }) }).args.minutes === 10
    && decide({ tool: choice({ time: 0.99 }) }).local === "time");
  check("quick lane: none, \"other\", unsure, unknown, inherited or a missing value all leave it to the conversation", [
    { tool: choice({ none: 0.9, volume: 0.1 }) }, { tool: choice({ timer_start: 0.97 }), value_timer_start: choice({ other: 0.9 }) },
    { tool: choice({ volume: 0.7, none: 0.3 }), value_volume: choice({ up: 0.99 }) }, { tool: choice({ volume: 0.99 }), value_volume: choice({ up: 0.6, down: 0.4 }) },
    { tool: choice({ shutdown: 0.99 }) }, { tool: choice({ constructor: 0.99 }) }, { tool: choice({ volume: 0.99 }) }, null].every(a => decide(a) === null)); }
// The first face: every face is made of the app's face words; a plain, unsure or unknown answer shows none.
{ const { faceQuestion, faceDecision } = await import("../jev.mjs"), { lists } = await import("../config.mjs"), faces = lists.firstFaces;
  const words = new Set([...lists.faces.eyes, ...lists.faces.mouths, ...lists.faces.signs]), ch = probabilities => ({ type: "choice", probabilities });
  const named = Object.keys(faces).filter(n => n !== "_");
  check("first face: each one is the app's face words with a line for the judge, one shows none, and the comment is no face",
    named.every(n => faces[n].about && faces[n].face.split(" ").filter(Boolean).every(w => words.has(w))) && named.some(n => faces[n].face === "")
    && JSON.stringify(Object.keys(faceQuestion(faces).criteria)) === JSON.stringify(named));
  check("first face: likely enough, it is shown; plain, unsure, unknown, the comment or inherited, none is",
    faceDecision(ch({ concerned: 0.8, attentive: 0.2 }), faces) === faces.concerned.face && [ch({ attentive: 0.9 }), ch({ pleased: 0.4, amused: 0.35 }), ch({ angry: 0.99 }), ch({ _: 0.99 }), ch({ constructor: 0.99 }), null].every(a => faceDecision(a, faces) === null)); }
// The character's own confirmation lines, with no model: what is kept, what is said.
{ const L = await import("../lines.mjs"), { quickLane } = await import("../mac-tools.mjs"), { quickLine, timeLine } = await import("../bridge.mjs");
  const occ = L.occasions(quickLane), ids = occ.map(o => o.id);
  check("lines: one occasion per value of an action, one with a value for the timer and the time",
    ids.includes("volume.up") && ids.includes("playback.next") && occ.find(o => o.id === "timer_start").value && occ.find(o => o.id === "time").value && !occ.find(o => o.id === "volume.mute").value);
  const three = v => ({ en: [`One ${v}`, `Two ${v}`, `Three ${v}`, `Four ${v}`], uk: [`Раз ${v}`] });
  const answer = Object.fromEntries(occ.map(o => [o.id, three(o.value ? "{value}" : "ok")]));
  answer["volume.up"] = { en: ["Louder {value}", "<stage/>", "x".repeat(81), "Line\nbreak", "Fine."], uk: ["Гучніше."] };
  answer["volume.down"] = { en: ["Quieter."], uk: [] };
  answer.timer_start = { en: ["No value here.", "Two {value} {value}", "Set: {value} min."], uk: ["На {value} хв."] };
  const got = L.takeLines("Here:\n" + JSON.stringify(answer) + "\nDone.", occ);
  check("lines: up to three good lines each; braces, tags, long or broken lines, and a missing or doubled value are dropped",
    got["volume.up"].en.join("|") === "Fine." && !got["volume.down"] && got.timer_start.en.join("|") === "Set: {value} min." && got["playback.next"].en.length === 3);
  check("lines: an answer with lines for fewer than half the occasions, or no JSON, is not taken",
    L.takeLines(JSON.stringify({ "volume.up": three("ok") }), occ) === null && L.takeLines("sorry", occ) === null);
  const stored = { for: "x", lines: got };
  check("lines: its own line is said, the value put in; with none of its own, the plain line",
    quickLine({ name: "timer_start", value: "10" }, "en", stored) === "Set: 10 min." && quickLine({ name: "timer_start", value: "10" }, "uk", stored) === "На 10 хв."
    && quickLine({ name: "volume", value: "down" }, "en", stored) === "Quieter." && quickLine({ name: "volume", value: "up" }, "en", null) === "Louder."
    && /^One \d\d:\d\d$|^Two \d\d:\d\d$|^Three \d\d:\d\d$/.test(timeLine("en", new Date(), stored)));
  const folder = mkdtempSync(join(tmpdir(), "ca-lines-"));
  L.saveLines(folder, stored);
  check("lines: kept beside the notes, readable only by the user, and read back as they were",
    JSON.stringify(L.readLines(folder)) === JSON.stringify(stored) && (lstatSync(L.linesFile(folder)).mode & 0o077) === 0 && L.readLines(join(folder, "none")) === null);
  check("lines: written again for a new character or new occasions", L.fingerprint("a", occ) !== L.fingerprint("b", occ) && L.fingerprint("a", occ) !== L.fingerprint("a", occ.slice(1)));
  check("lines: the writer is told the voice, the length and the value rule", L.instructions("VOICE").startsWith("VOICE") && L.instructions("").includes("{value}"));
  rmSync(folder, { recursive: true, force: true }); }
// Settings: the switches made always-on, the scene style text and the city field are
// gone from the window, and their keys aren't bound to a control any more.
{ const at = new URL("../../app/Core/Settings/", import.meta.url), settings = readdirSync(at).filter(f => f.endsWith(".swift")).sort().map(f => readFileSync(new URL(f, at), "utf8")).join("\n");
  const gone = ["\"Speak replies\"", "Act things out with its body", "Style and limits of new scenes", "Meetings and reminders when due", "Say a meeting is coming", "Say their titles aloud",
    "Keep slow answers until", "Remind me when it waits", "Selected text, when I say", "Look at the screen when I ask", "\"On the desktop\"", "City for weather", "Also apply my Claude Code rules",
    "Call key: hold to talk"];
  const keys = ["speak", "performances", "dueAlerts", "meetingLead", "sayTitles", "taskAlerts", "nudges", "selectedText", "lookAtScreen", "boardShown", "fnKey"];
  function readOnlyLocation(source) {
    return source.includes('@AppStorage("city") var weatherLocation') &&
      source.includes('Text(verbatim: weatherLocation.isEmpty') &&
      !source.includes('$weatherLocation') && !/\bweatherLocation\s*=(?!=)/.test(source.replace('var weatherLocation = ""',''));
  }
  check("settings: the city is written only through WeatherCapability, once a forecast for it came",
    readOnlyLocation(settings) && !readOnlyLocation(settings + 'TextField("City", text: $weatherLocation)') &&
    !readOnlyLocation(settings + 'weatherLocation = input'));
  const left = gone.filter(g => settings.includes(g)).concat(keys.filter(k => settings.includes(`@AppStorage("${k}")`)));
  check("settings: the switches made always-on, the style text and the city field are gone", left.length === 0 && settings.includes('"Call key"') && settings.includes("memoryPage") && settings.includes("scenesSections"), { left }); }
{ const cloud = JSON.parse(readFileSync(new URL("../../assistant/config/config.json", import.meta.url), "utf8")).cloud;
  check("ships with the judge beside the request and the summary prepared ahead", cloud.parallelJudge === true && cloud.precomputeCompaction === true); }
console.log(JSON.stringify({ failures }));

process.exit(failures ? 1 : 0);
