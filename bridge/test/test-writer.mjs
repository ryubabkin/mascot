// The scene writer, without a model: a made-up model answers. Usage: node test/test-writer.mjs
// With "cloud" it also asks the real model for one new scene (the builder's default model), which must run.
import { removeOnExit } from "./isolate.mjs";
import { mkdtempSync, readFileSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createPlayer } from "../player.mjs";
import { inflateSync } from "node:zlib";
import { createWriter, guideFor, readReply, readRepair, readVerdict, criticFor, readWorn } from "../writer.mjs";
import { parseStage } from "../stage-filter.mjs";
import { createHash } from "node:crypto";
import { gif, sheet, reviewFrames, reviewPlan } from "../frames.mjs";
import { findProgram, loadConfig } from "../config.mjs";

let failures = 0;
const check = (name, pass, extra = {}) => { if (!pass) failures++; console.log(JSON.stringify({ test: name, pass: Boolean(pass), ...extra })); };
const player = createPlayer();
{
  const patch = Array.from({length:320},(_,i)=>["r",i%20-4,Math.floor(i/20)-9,1,1,"#"+(i*44131).toString(16).padStart(6,"0"),1]);
  const clip = {fps:15, frames:[patch,patch,patch.slice(0,301),patch]};
  const bytes = gif(clip,{scale:2});
  check("palette overflow and repeated-frame delays preserve the original GIF bytes",
    createHash("sha256").update(bytes).digest("hex") === "ebb80caf6e03b6f0d1860b872ae974542fcac65441652481ab0e0d78a30adb99");
}
const good = `scene = { name: "tail wave", about: "waves an arm", occasions: "a greeting", when: "any", seconds: 2, draw(t, k, d, creature) { creature({ rightArm: d.step(t, 4) % 2 ? 0.5 : 1.5 }); } };`;
const broken = `scene = { name: "oops", about: "fails", when: "any", seconds: 2, draw(t, k, d, creature) { nothing.here(); } };`;

// A model that says the next line of its list to each message, and remembers what it was told.
// The critic is a session of its own (its task begins "You check"): it says the next of its own lines, or "ok".
function pretend(lines, verdicts = []) {
  const told = [], systems = [], shown = [], critics = [], inputs = [];
  const query = ({ prompt, options }) => {
    const critic = options.systemPrompt.startsWith("You check");
    (critic ? critics : systems).push(options);
    const it = (async function* () {
      yield {type:"system",subtype:"init"};
      for await (const u of prompt) {
        const content = u.message.content;
        if (!critic) inputs.push(content);
        (critic ? shown : told).push(!critic && Array.isArray(content) ? content.find(x => x.type === "text")?.text : content);
        const text = critic ? verdicts.shift() ?? "ok" : lines.shift() ?? "none";
        if (text === "fail") throw new Error("no critic");
        if (text === "error") { yield { type: "result", subtype: "error_during_execution", is_error: true, result: "boom", usage: { input_tokens: 1000, output_tokens: 0 } }; continue; }
        yield { type: "assistant", message: { content: [{ type: "text", text }] } };
        yield { type: "result", subtype: "success", result: text, usage: critic ? { input_tokens: 500, output_tokens: 100 } : { input_tokens: 1000, cache_read_input_tokens: 2000, output_tokens: 100 } };
      }
    })();
    it.close = () => {};
    return it;
  };
  return { query, told, systems, shown, critics, inputs };
}
const writerWith = (lines, style = "", verdicts = []) => { const p = pretend(lines, verdicts); return { ...p, writer: createWriter({ query: p.query, claude: "claude", cleanEnv: () => ({}), models: { sonnet: "s", opus: "o" }, player, style: () => style }) }; };
const ask = { character: "octopus", wanted: "wave", model: "sonnet" };
{
  const w = writerWith([good, good, good], "", ["broken: misses its grip", "ok", "ok"]);
  await w.writer.write(ask);
  await w.writer.write({...ask, wanted:"a different action"});
  check("the rejected sheet is visible to this repair alone and never reused as approval",
    typeof w.inputs[0] === "string" && w.inputs[1][0].source.data === w.shown[0][0].source.data &&
    JSON.parse(w.told[1]).review.includes("actual pose") && JSON.parse(w.told[1]).wanted === ask.wanted &&
    criticFor({manual:{}}).includes("either hand is valid") && w.shown.length === 3 && JSON.parse(w.shown[0][1].text).marks &&
    w.systems.length === 2 && typeof w.inputs[2] === "string");
  w.writer.close();
}
{
  const order = [];
  const probe = { ...player,
    async manual(character) {
      order.push("start");
      const result = await player.manual(character);
      order.push("ready");
      return result;
    },
    script(...args) { order.push("example"); return player.script(...args); }
  };
  const w = createWriter({query:pretend(["none"]).query, claude:"claude", models:{sonnet:"s"}, player:probe});
  await w.write(ask);
  check("example reads overlap manual lookup", order[0] === "start" && order[1] === "example" && order.at(-1) === "ready");
  w.close();
}
{
  const stage = parseStage('scene="new" from="Tail Wave" during="working" what="wave"');
  check("only a new scene can carry a reference and a local waiting gesture", stage.from === "tail wave" && stage.during === "working" &&
    !parseStage('scene="working" from="x"').from && !parseStage('scene="new" during="new"').during);
  const patch = JSON.stringify({edits:[["tail wave","slow wave"],["seconds: 2","seconds: 3"]]});
  const {writer, told, critics, systems} = writerWith([patch,good,good]);
  const variation = await writer.write({...ask,source:good});
  await writer.write(ask);
  await writer.write({...ask,unasked:true,source:good});
  check("a variation uses the selected source in isolation and still passes visual review",
    JSON.parse(told[0]).source === good && !JSON.parse(told[2]).source && systems.length === 3 &&
    systems[0].systemPrompt.includes("Variation request") && !systems[1].systemPrompt.includes("Variation request") &&
    critics.length === 3 && variation.film?.seconds === 3 && variation.script.includes("slow wave") &&
    Number.isInteger(variation.timing.writer_init_ms));
  writer.close();
}
{
  const first = JSON.stringify({edits:[["tail wave","slow wave"]]});
  const fix = JSON.stringify({edits:[["slow wave","fixed wave"]]});
  const {writer,told,critics} = writerWith([first,fix], "", ["broken: misplaced arm","ok"]);
  const r = await writer.write({...ask,source:good});
  check("a rejected variation is repaired against the composed script and reviewed again",
    critics.length === 2 && JSON.parse(told[1]).script?.includes("slow wave") && r.script?.includes("fixed wave"));
  writer.close();
}
{
  const w = writerWith([good,good,good], "", ["fail","broken: grip","ok","ok"]);
  const request = {...ask,source:good};
  const held = await w.writer.write(request);
  const fixed = await w.writer.write(request);
  const fresh = await w.writer.write(ask);
  check("a held variation repair leaves no script in the next ordinary session",
    held.blocked && fixed.script === good && fresh.timing.writer_reused === 0 && w.systems.length === 3);
  w.writer.close();
}
{
  const next = good.replace("tail wave","next wave");
  const {writer,systems,critics} = writerWith([good,next,good,good]);
  const first = await writer.write({...ask, examples:["old","recent"]});
  const second = await writer.write({...ask, wanted:"another wave", examples:["recent",good]});
  const third = await writer.write({...ask, examples:["recent",good]});
  check("one approved addition reuses the writer once, each scene gets its own critic",
    systems.length === 2 && critics.length === 3 && first.timing.writer_reused === 0 &&
    second.timing.writer_reused === 1 && third.timing.writer_reused === 0 &&
    second.timing.writer_cached === 2000 && second.timing.writer_output === 100 && systems[1].systemPrompt.includes("tail wave"));
  writer.close();
}
{
  const agent = pretend(Array(12).fill(good));
  let style = "";
  const writer = createWriter({query:agent.query,cleanEnv:()=>({}),models:{sonnet:"s",opus:"o"},player,style:()=>style});
  const original = {...ask,examples:["old","recent"]};
  await writer.write(original);
  const changed = {...ask,examples:["edited",good]};
  const edits = [changed, {...changed,lessons:"Do not repeat."}, {...changed,model:"opus"},
    {...changed,worn:["hat"]}, {...changed,unasked:true}, {...changed,unasked:true,examples:[good,good]}];
  const responses = [];
  for(const item of edits) responses.push(await writer.write(item));
  style = "No props.";
  responses.push(await writer.write(edits.at(-1)));
  check("changed examples, lessons, model, costume, request type or style start fresh",
    responses.every(r=>r.timing?.writer_reused === 0) && agent.systems.at(-1).systemPrompt.includes(style));
  writer.close();
}
{
  const {writer,systems} = writerWith([good,good],"",["fail","ok"]);
  const held = await writer.write(ask);
  const different = await writer.write({...ask,lessons:"Use a different grip."});
  check("changed guidance never resumes a held draft",held.blocked && different.tokens === 1300 && systems.length === 2);
  writer.close();
}
{
  const {writer,systems} = writerWith([good,good,good],"",["broken: fix","ok","ok"]);
  await writer.write(ask);
  const changed = await writer.write({...ask,examples:[good]});
  check("a corrected draft cannot extend the session across an example change", systems.length === 2 && changed.timing.writer_reused === 0);
  writer.close();
}

{
  const { writer, told } = writerWith([]);
  const order = ["running", "later", "one", "two", "three", "four"];
  await Promise.all(order.map((wanted, i) => writer.write({ ...ask, wanted, unasked: i < 2 })));
  const actual = told.map(line => JSON.parse(line).wanted);
  check("requested scenes pass queued background work without starving or losing it",
    actual.join() === "running,one,two,three,later,four", { actual });
  writer.close();
}

check("reply: a script, or nothing; a pick is no longer read", readReply("none").none && readReply("mood: juggling").none && readReply("scene: Tail Wave").none
  && readReply("```js\n" + good + "\n```\n").script === good.trim() && readReply("I can't do that.").none);

{ const { writer, told } = writerWith(["mood: juggling"]); const r = await writer.write({ ...ask, worn: ["hat", "../x", 7], known: ["mood: juggling"] });
  check("writer: a pick is nothing", r.none === true && !r.pick);
  const sent = JSON.parse(told[0]);
  check("writer: what is wanted goes as data, with what it wears, and nothing about scenes it has", sent.wanted === "wave" && !("known" in sent) && !("may_invent" in sent) && JSON.stringify(sent.wearing) === '["hat"]'); writer.close(); }
{ const { writer, systems } = writerWith([good], "No food. Thick outlines."); const r = await writer.write({ ...ask, lessons: "1. I keep props small.", examples: ["scene = { name: \"mine\" };"] });
  check("writer: a new script comes back with its film", r.script === good && r.film?.frames.length === 30 && r.film.name === "tail wave" && r.film.when === "any");
  const sys = systems[0].systemPrompt;
  check("writer: its guide holds the character's manual, the user's style, its lessons and examples", sys.includes("leftArm, rightArm") && sys.includes("No food. Thick outlines.") && sys.includes("I keep props small.") && sys.includes('name: "mine"') && sys.includes("dunks"));
  check("writer: it has no tools, settings or memory, and uses the builder's model", systems[0].tools.length === 0 && systems[0].settingSources.length === 0 && systems[0].persistSession === false && systems[0].model === "s"); writer.close(); }
{ const { writer, told } = writerWith([broken, good]); const r = await writer.write(ask);
  check("writer: a script that fails is sent back once to be mended", r.script === good && r.film && told.length === 2 && /failed/.test(told[1])); writer.close(); }
{ const bare = good.replace('occasions: "a greeting", ', ""), mute = good.replace('about: "waves an arm", ', "");
  for (const [what, first] of [["occasions", bare], ["about", mute]]) { const { writer, told } = writerWith([first, good]); const r = await writer.write(ask);
    check(`writer: a scene with no ${what} is sent back once to be mended`, r.script === good && told.length === 2 && new RegExp(what).test(told[1]), { told: told.slice(1) }); writer.close(); } }
{ const { writer } = writerWith([broken, broken]); const r = await writer.write(ask);
  check("writer: a script that still fails gives nothing", r.none === true && !r.film); writer.close(); }
{ const { writer } = writerWith([`scene = { name: "x", seconds: 2, draw() { while (true) {} } };`, "none"]); const r = await writer.write(ask);
  check("writer: a script that never ends gives nothing", r.none === true); writer.close(); }
// Costumes: a thing to wear, written once, tried on, looked at, mended once.
{ const costume = `worn = { name: "santa hat", about: "a red hat with a white bobble", on: "head", controls: { coat: "#c8312b" }, draw(d, t, points) { d.px(points.top.x - 2, points.top.y - 2, 4, 1.5, "#ee1111"); } };`;
  check("costume: a reply is a script with its name, what it is and its spot; anything else is nothing",
    readWorn(costume).name === "santa hat" && readWorn(costume).on === "head" && readWorn(costume).about === "a red hat with a white bobble" && readWorn("none").none
    && readWorn(costume.replace('on: "head"', 'on: "body"')).none && readWorn(costume.replace('name: "santa hat", ', "")).none);
  const { writer, systems, told, shown } = writerWith([costume], "No food.");
  const r = await writer.wear({ character: "octopus", wanted: "a Santa costume", model: "sonnet" });
  const sent = JSON.parse(told[0]);
  check("costume: written from its own guide with the coat control, the user's style and what it has; tried on and looked at once",
    r.script === costume && r.name === "santa hat" && sent.wanted === "a Santa costume" && sent.has.includes("hat") && systems[0].systemPrompt.includes("coat (rest") && systems[0].systemPrompt.includes("No food.")
    && systems[0].systemPrompt.includes("woolly hat") && systems[0].tools.length === 0 && shown.length === 1 && JSON.parse(shown[0][1].text).mixedPoses && !JSON.parse(shown[0][1].text).marks && r.tokens > 0, { r: Object.keys(r), sent });
  const mended = writerWith([costume.replace("points.top.x", "nowhere.x"), costume]), m2 = await mended.writer.wear({ character: "octopus", wanted: "a Santa costume" });
  const broken2 = writerWith([costume, costume], "", ["broken: the hat floats off its head", "broken: still"]), m3 = await broken2.writer.wear({ character: "octopus", wanted: "a Santa costume" });
  check("costume: one that fails or that the critic stops is sent back once; still broken, nothing", m2.script === costume && mended.told.length === 2 && /failed/.test(mended.told[1]) && m3.none === true && broken2.told.length === 2 && broken2.shown.length === 2); }
{ const p = pretend([]); const w = createWriter({ query: () => { throw new Error("no model"); }, claude: "claude", cleanEnv: () => ({}), models: { sonnet: "s" }, player });
  check("writer: when the model can't be reached, nothing is shown", (await w.write(ask)).none === true); }
{
  const w = writerWith(["1. Keep contact on the working surface."]);
  const judged = Array.from({length:24}, (_,i) => ({verdict:"rejected", reason:"feedback " + i,
      script:"example " + i + " " + "x".repeat(6000)}));
  await w.writer.lessons({...ask, judged});
  await w.writer.lessons({...ask, judged, comparison:"working example"});
  check("a played assignment shares the same three-script lesson budget",
    w.told[1].includes("working example") && w.told[1].includes("example 22 ") &&
    !w.told[1].includes("example 21 ") && w.told[1].includes("feedback 0"));
  check("scene lessons retain earlier corrections with only the latest three scripts",
    w.told[0].includes("feedback 0") && w.told[0].includes("feedback 23") && w.told[0].includes("example 21 ") &&
    !w.told[0].includes("example 20 ") && w.told[0].length < 21000 &&
    w.systems[0].systemPrompt.includes("A removal alone does not ban a topic"));
  w.writer.close();
}
{ const { writer, told, systems } = writerWith(["1. I keep the prop at my eye. The far one was rejected."]);
  const text = await writer.lessons({ character: "octopus", lessons: "1. Old note.", model: "opus", judged: [{ verdict: "rejected", reason: "the spyglass is far from an eye", about: "spyglass", script: good }, { verdict: "kept", script: good }, { verdict: "trial", script: good }, "junk"] });
  check("writer: lessons are written from the verdicts, the reasons and the notes so far", text.startsWith("1. I keep the prop") && told[0].includes("REJECTED (the user's reason: the spyglass is far from an eye)") && !told[0].includes("KEPT") && told[0].includes("Old note.") && !told[0].includes("TRIAL") && systems[0].model === "o");
  check("writer: with nothing judged, the notes stay as they are", await writer.lessons({ character: "octopus", lessons: "1. Old note.", judged: [] }) === "1. Old note."); writer.close(); }
{
  const tile = (x,y,colour="#125baa") => ["r",x,y,1,1,colour,1];
  const row = step => [
    ...Array.from({length:5}, (_,i) => tile(i*3,step*3,"#55440"+i)),
    tile(0,5+step/4),tile(4,5+step/4),
    tile(step,-4,"#abcdef"),["r",-1,-5,4,3,"#112233",1],
    tile(step,-7,"#123456"),tile(4-step,-7,"#123456")
  ];
  const frames = [0,0,0,0,1,0].map(row);
  const s = sheet({frames},{measure:true}), marks = s.marks;
  check("the same image records a two-pixel transient shift across rows even beside five larger movements",
    s.png.equals(sheet({frames}).png) && Object.keys(marks).length === 4 &&
    JSON.stringify(marks["#125baa 8x8"]) === '{"1":[[68,132],[100,132]],"5":[[68,134],[100,134]]}', {marks});
  const flipped = sheet({frames:[row(1),row(0)]},{measure:true});
  check("centres follow the picture order even when motion reverses",
    JSON.stringify(flipped.marks["#125baa 8x8"]) === '{"1":[[68,134],[100,134]],"2":[[68,132],[100,132]]}');
  const alone = sheet({frames:[row(0).slice(7),row(1).slice(7)]},{measure:true});
  check("hidden paint, inconsistent clusters and stills make no motion claims",
    !Object.keys(alone.marks).length && !Object.keys(sheet({frames:[row(0),row(0)]},{measure:true}).marks).length);
}
{ const film = await player.filmOf("octopus", good, {}, ["hat"]), s = sheet(film), raw = inflateSync(s.png.subarray(s.png.indexOf("IDAT") + 4, s.png.length - 16)), row = s.width * 3 + 1;
  const at = (x, y) => [...raw.subarray(y * row + 1 + x * 3, y * row + 4 + x * 3)], colours = new Set(); for (let y = 0; y < s.height; y += 4) for (let x = 0; x < s.width; x += 4) colours.add(at(x, y).join());
  check("frames: a film becomes one small picture of six frames, the creature in each", s.png.subarray(1, 4).toString() === "PNG" && s.width === 768 && s.height === 352 && s.frames === 6 && raw.length === row * s.height && colours.size > 4
    && at(4, 4).join() === "228,228,228" && [0, 1, 2].every(i => at(i * 256 + 128, 100).join() !== "228,228,228" && at(i * 256 + 128, 176 + 100).join() !== "228,228,228"), { bytes: s.png.length }); }
{
  const frames = Array.from({ length: 60 }, () => [["r", 1, 1, 10, 6, "#ffaaff", 1]]);
  frames[17] = [];
  const picked = reviewFrames({ frames });
  check("critic samples endpoints and a one-frame disappearance", picked.length === 6 && picked[0] === frames[0] && picked.at(-1) === frames.at(-1) && picked.includes(frames[17]));
}
{
  const frames = Array.from({length:60}, (_, i) => [
    ["r", i < 5 ? 0 : 6, 0, 6, 6, "#0044ff", 1],
    ...(i === 12 ? [] : [["r", 14, 3, 3, 3, "#ff0000", 1]]),
    ...(i === 40 ? [] : [["r", 19, 3, 2, 2, "#000000", 1]])
  ]);
  const original = reviewFrames({frames});
  const plan = reviewPlan({frames}), ids = plan.samples.map(f => frames.indexOf(f));
  check("an otherwise duplicated pose reveals the second lost object and changes the approval receipt",
    !original.includes(frames[40]) && ids.join() === "0,4,5,12,40,59" && plan.policy !== String(reviewFrames), {ids});
  const outfit = { frames, poses:[frames, frames, frames] };
  check("costume evidence and its receipt remain unchanged", reviewPlan(outfit).policy === String(reviewFrames) &&
    reviewFrames(outfit).every((f,i) => f === reviewPlan(outfit).samples[i]));
  const unique = frames.map((f,i)=>[...f,["r",i/10,8,1,1,"#123456",1]]);
  check("distinct evidence keeps its old receipt", reviewPlan({frames:unique}).policy === String(reviewFrames));
}
{
  // Same controlled flag gesture as the live critic trial. Freeze the
  // unrelated leg twitches so only the one lost grip differs.
  const script = `scene={name:"flag",about:"raises and keeps holding a red flag",occasions:"celebration",seconds:4,draw(t,k,d,creature){
const i=Math.round(t*15);
const {right:h}=creature({rightArm:i<5?4:0,legMotion:'still',eyes:i===12?'closed':'happy',hop:i===12?1.2:0});
d.px(h.x-.22,h.y-7,.45,7.4,'#332211');
d.px(h.x,h.y-7,5,3,'#cc0000');
}}`;
  const film = await player.filmOf("octopus", script);
  const frames = film.frames.map((_,i) => structuredClone(film.frames[i<5 ? 0 : i===12 ? 12 : 5]));
  const original = sheet({frames:reviewFrames({frames})}).png;
  for (const command of frames[40].slice(-2)) command[1] += 4;
  const plan = reviewPlan({frames});
  const agent = pretend([script, "none"], ["broken: flag floats away"]);
  const w = createWriter({query:agent.query, claude:"claude", models:{sonnet:"s", opus:"o"},
    player:{...player, filmOf:async () => ({...film, frames})}});
  const verdict = await w.write({...ask, wanted:film.about});
  w.close();
  check("the critic sees a flag slipping from the hand for one frame within its existing picture",
    sheet({frames:reviewFrames({frames})}).png.equals(original) &&
    !sheet({frames:plan.samples}).png.equals(original) && plan.samples.length === 6 &&
    plan.samples.includes(frames[40]) && !verdict.film && verdict.blocked &&
    agent.shown[0][0].source.data === sheet({frames:plan.samples},{scale:16}).png.toString("base64"));
}
for (const repeat of [false, true]) for (const duration of [1, 2, 4, 8]) {
  const frames = Array.from({ length: 60 }, (_, i) => [
    ["r", repeat ? 8 * (Math.floor(i / 5) % 2) : (i < 10 ? 0 : 8), 0, 7, 6, "#0044ff", 1],
    ...(i >= 22 && i < 22 + duration ? [] : [["r", 18, 4, 2, 2, "#ff0000", 1]])
  ]);
  const ids = reviewPlan({ frames }).samples.map(f => frames.indexOf(f));
  const change = repeat ? (duration === 8 ? 30 : 5) : 10;
  check(`critic sees a prop lost for ${duration} frames during ${repeat ? "repeated" : "single"} movement, still six chronological frames`,
    ids.length === 6 && ids.every((i,n) => !n || i > ids[n-1]) && [0,change-1,change,59].every(i => ids.includes(i)) &&
    ids.some(i => i >= 22 && i < 22 + duration), {ids});
}
{
  const reviewFile = join(removeOnExit(mkdtempSync(join(tmpdir(), "buddy-review-"))), "reviews.json");
  const agent = pretend([good], ["ok", "broken: hat hides eyes", "fail", "ok"]);
  let policy = "";
  const make = () => createWriter({ query: agent.query, claude: "claude", cleanEnv: () => ({}),
    models: { sonnet: "s", opus: "o" }, player: createPlayer(), style: () => policy, reviewFile });
  const writer = make(), fresh = await writer.write(ask);
  writer.close();
  const replay = make(), input = { ...ask, script: good };
  const approved = await replay.replay(input, () => false);
  check("same approved scene survives a helper restart with no extra model call",
    fresh.script === good && approved.film && approved.tokens === 0 && agent.shown.length === 1 &&
    JSON.parse(readFileSync(reviewFile))[0]?.match(/^[a-f0-9]{64}$/) != null);
  const changed = await replay.replay({ ...input, worn: ["hat"] }, () => true);
  const unseen = await replay.replay({ ...input, worn: ["hat"] }, () => true);
  check("a new costume needs review, rejection and outage never expose a film", changed.blocked && unseen.blocked && !changed.film && !unseen.film && agent.shown.length === 3);
  const disabled = () => false;
  check("different scripts, inputs and characters cannot borrow approval offline",
    (await replay.replay({ ...input, script: good + "\n" }, disabled)).blocked &&
    (await replay.replay({ ...input, given: { dir: 1 } }, disabled)).blocked &&
    (await replay.replay({ ...input, character: "alpaca" }, disabled)).blocked);
  policy = "Avoid green";
  const held = await replay.replay(input, disabled);
  const [a, b] = await Promise.all([replay.replay(input, () => true), replay.replay(input, () => true)]);
  check("a policy change invalidates the receipt and matching replays share one review",
    held.blocked && a.film && b.film && a.tokens + b.tokens === 600 && agent.shown.length === 4);
  const again = await replay.replay(input, disabled);
  policy = "New limit";
  const stopped = await replay.replay(input, disabled);
  check("even a hot receipt rechecks the full policy before showing a film",
    again.tokens === 0 && again.film === a.film && stopped.blocked && !stopped.film);
  replay.close();
}
check("scenes and outfits need visible action and working contact", criticFor({manual:{}}).includes("Follow the working end") &&
  criticFor({manual:{}}).includes("essential action") && guideFor({manual:{}}).includes("effect follows that contact"));
check("scene instructions and review cover real contact and release", ["across the face", "release"].every(term =>
  [criticFor({ manual: {} }), guideFor({ manual: {} })].every(prompt => prompt.includes(term))) &&
  criticFor({ manual: {} }).includes("unsupported prop"));
check("writer plans two simultaneous contacts in the same coordinates",
  ["reachable coordinates", "moving tip’s path", "supporting tip"].every(term=>guideFor({manual:{}}).includes(term)));
check("writer checks visible contact against the drawn object",
  ["final drawing order", "in front of the surface", "object's geometry", "manufacture a target"].every(term=>guideFor({manual:{}}).includes(term)));
check("check structural continuity separately from the action, allowing intended gaps",
  guideFor({manual:{}}).includes("shared joints") && guideFor({manual:{}}).includes("pixel rounding") &&
  ["Trace the solid silhouette", "missing solid joint", "intended gaps", "alongside missed contact"].every(term=>criticFor({manual:{}}).includes(term)));
check("critic refers to the enlarged panels when comparing measured marks", criticFor({manual:{}}).includes("512 by 352"));
check("critic requires explicit approval", readVerdict("ok").ok && readVerdict("OK, looks fine").unseen && readVerdict("").unseen
  && readVerdict("broken: the creature is cut off <at> the left\nmore").broken === "the creature is cut off at the left" && readVerdict("```\nBroken: x\n```").broken === "x");
check("critic: its task holds the character and the user's limits", criticFor({ manual: { name: "Octo", about: "An octopus." }, style: "No food." }).includes("animation of Octo") && criticFor({ manual: { name: "Octo", about: "" }, style: "No food." }).includes("No food.") && !criticFor({ manual: { name: "", about: "" } }).includes("{"));
{ const { writer, shown, critics } = writerWith([good], "No food.", ["ok"]); const r = await writer.write({ ...ask, worn: ["hat"] });
  const note = JSON.parse(shown[0]?.[1]?.text ?? "{}");
  check("critic: it sees the frames once, what was wanted and what is worn, with no tools, on the stronger model", r.script === good && shown.length === 1 && shown[0][0].type === "image" && shown[0][0].source.data.length > 500 && note.wanted === "wave" && note.shows === "waves an arm" && note.wearing[0] === "hat"
    && critics[0].tools.length === 0 && critics[0].model === "o" && critics[0].systemPrompt.includes("No food.") && typeof r.looked === "number"); writer.close(); }
{ const { writer } = writerWith([good, good], "", ["ok", "ok"]); const r = await writer.write(ask), second = await writer.write(ask);
  check("cost: a scene tells what writing it and checking it spent, cached reads at a tenth, as the allowance counts; the next in the same session only its own",
    r.script === good && r.tokens === 1300 && r.criticTokens === 600 && second.tokens === 1300 && second.criticTokens === 600, { r, second }); writer.close(); }
{ const { writer } = writerWith([good, good], "", ["broken: a second hat", "ok"]); const r = await writer.write(ask);
  check("a successful repair retains both visual verdicts", r.timing.review_pass === 1 &&
    r.timing.review_reject === 1 && r.timing.review_unseen === 0);
  check("writer usage includes the correction without counting critic tokens", r.timing.writer_cached === 4000 && r.timing.writer_output === 200);
  check("cost: a scene mended once tells the sum of both tries, each counted once", r.script === good && r.tokens === 2600 && r.criticTokens === 1200, r); writer.close(); }
{ const { writer } = writerWith([broken, "error"]); const r = await writer.write(ask);
  check("cost: a scene whose writer failed still tells what it spent", r.none === true && r.tokens === 2300 && r.criticTokens === 0, r); writer.close(); }
{ const { writer, told, shown } = writerWith([good, good], "", ["broken: a second hat on top of the first", "ok"]); const r = await writer.write(ask);
  check("critic: a scene it stops is sent back once to be mended, with what is wrong", r.script === good && r.film && told.length === 2 && /a second hat/.test(told[1]) && shown.length === 2); writer.close(); }
{ const a = writerWith([broken, broken, good], "", ["ok"]), r = await a.writer.write(ask), b = writerWith([broken, broken, broken, good]), gone = await b.writer.write(ask);
  check("a script that fails is mended twice at most, before any review", r.script === good && r.timing.repairs === 2 && a.shown.length === 1 && !gone.script && b.told.length === 3 && b.shown.length === 0, { r: r.timing, told: b.told.length });
  check("a second repair is given the script as it stands", !("script" in JSON.parse(a.told[1])) && JSON.parse(a.told[2]).script === broken);
  a.writer.close(); b.writer.close(); }
{ const a = writerWith([good, broken, good], "", ["broken: missed contact", "ok"]), r = await a.writer.write(ask), b = writerWith([good, broken, good, good], "", ["broken: missed contact", "broken: again"]), gone = await b.writer.write(ask);
  check("a mended picture that doesn't run is mended too; the picture itself only once", r.script === good && r.timing.repairs === 2 && a.shown.length === 2 && !gone.script && b.told.length === 3 && b.shown.length === 2, { r: r.timing, told: b.told.length });
  a.writer.close(); b.writer.close(); }
{ const seen = [], w = createWriter({ query: p => { seen.push(p.options); throw new Error("no"); }, claude: "claude", cleanEnv: () => ({}), models: { sonnet: "s" }, player });
  await w.write(ask).catch(() => {}); check("a scene is written at low effort", seen[0]?.effort === "low", { effort: seen[0]?.effort }); w.close(); }
for (const verdict of ["ok", "broken: still disconnected", "fail"]) {
  const fixed = good.replace("tail wave", "fixed wave");
  const {writer, told, shown} = writerWith([broken, good, fixed], "", ["broken: missed contact", verdict]);
  const r = await writer.write(ask);
  check("script repair then one visual repair requires fresh approval " + verdict,
    told.length === 3 && /missed contact/.test(told[2]) && shown.length === 2 && r.timing.repairs === 2 &&
    (verdict === "ok" ? r.script === fixed && r.film && r.timing.review_pass === 1 : !r.film && !r.script));
  writer.close();
}
for (const same of [true, false]) {
  const { writer, told, shown } = writerWith([good, good, good], "", ["broken: frozen", "broken: grip slips", "ok"]);
  const blocked = await writer.write(ask);
  const again = await writer.write(same ? ask : { ...ask, wanted: "another action" });
  check("an explicit retry alone gets the latest critique and still needs approval " + same,
    blocked.blocked && !blocked.film && again.film && shown.length === 3 && told.length === 3 &&
    (same ? /grip slips/.test(JSON.parse(told[2]).previousReview) : !JSON.parse(told[2]).previousReview));
  writer.close();
}
{ const { writer } = writerWith([good, good], "", ["broken: nothing moves", "broken: nothing moves"]); const r = await writer.write(ask);
  check("two rejections and no pass", r.timing.review_reject === 2 && r.timing.review_pass === 0);
  check("critic: one it stops twice is not shown", r.none === true && r.blocked === true && !r.film); writer.close(); }
{ const { writer, systems } = writerWith([good], "", ["fail"]); const r = await writer.write(ask);
  writer.close();
  const retried = await writer.write(ask);
  check("an unavailable review is separate from a rejection and from the retry", r.timing.review_unseen === 1 &&
    r.timing.review_reject === 0 && r.timing.review_pass === 0 &&
    retried.timing.review_unseen === 0 && retried.timing.review_pass === 1);
  check("review retry after idle skips writer startup", systems.length === 1 && retried.timing.write_ms === 0 && retried.criticTokens === 600);
  check("critic outage holds the draft for review on retry", r.blocked && !r.script && retried.script === good && retried.tokens === 0); writer.close(); }
{ const { writer, told } = writerWith([good], "No food.", ["fail"]); const r = await writer.write(ask);
  check("critic with user limits: a scene nobody looked at is held back, and not sent to be mended", r.none === true && r.blocked === true && !r.script && told.length === 1, r); writer.close(); }
check("guide: \"$&\" or a slot's name inside a filled part stays as written",
  guideFor({ manual: { name: "a$&b", about: "", controls: "x {style} $' y" }, style: "z" }, "{name}|{controls}|{style}") === "a$&b|x {style} $' y|\n## The user's own notes on style and limits: these come before everything above about taste, and a limit is a rule\nz\n");
{ const { writer, systems } = writerWith([good]); await writer.write({ ...ask, examples: ["scene = { name: \"older\" };", "scene = { name: \"newest\" };"] }); const sys = systems[0].systemPrompt;
  check("writer: its newest own example and a shipped one, not the older own one", sys.includes('name: "newest"') && sys.includes("dunks") && !sys.includes('name: "older"')); writer.close(); }
{ const p = pretend([good]), w = createWriter({ query: p.query, claude: "claude", cleanEnv: () => ({}), models: { sonnet: "s", opus: "o" }, player: { ...player, script() { throw new Error("none"); } }, style: () => "" });
  await w.write({ ...ask, examples: ["scene = { name: \"older\" };", "scene = { name: \"newest\" };"] }); const sys = p.systems[0].systemPrompt;
  check("writer: a character with none of the shipped scenes still gets two examples, its own", sys.includes('name: "newest"') && sys.includes('name: "older"')); w.close(); }
{
  const agent = pretend([good,good], ["fail","broken: lost contact","ok"]);
  const slow = async function* (params) {
    for await (const event of agent.query(params)) {
      if (event.type === "result") await new Promise(resolve => setTimeout(resolve, 8));
      yield event;
    }
  };
  const writer = createWriter({ query: slow, claude:"claude", cleanEnv:()=>({}), models:{sonnet:"s",opus:"o"}, player });
  const [held, repaired] = await Promise.all([writer.write(ask),writer.write(ask)]);
  const t = repaired.timing;
  check("elapsed stages include queue, writer, both reviews and correction with no private fields",
    held.timing.write_ms >= 5 && t.queue_ms >= 5 && t.write_ms === 0 && t.review_ms >= 10 &&
    t.render_ms >= 0 && t.repair_ms >= 5 && t.repairs === 1 && Object.keys(t).length === 12 && t.writer_cached === 2000 && t.writer_output === 100 &&
    repaired.script === good && JSON.parse(agent.told[1]).script === good && agent.shown.length === 3, {t});
  writer.close();
}
check("guide: two examples at most, the character's newest own one first", guideFor({ manual: { name: "", about: "", controls: "" }, examples: ["A1", "B2", "C3"] }, "{examples}") === "A1\n\nB2");
check("guide: a made-up character name or missing parts do no harm", guideFor({ manual: { name: "", about: "", controls: "" } }, "{name}|{about}|{controls}|{style}|{lessons}|{examples}") === "a small creature||||" + "|(none yet)");

{
  const edits = (...pairs) => JSON.stringify({ edits:pairs });
  const fix = edits(["0.5 : 1.5","0.8 : 1.8"]);
  const fixed = good.replace("0.5 : 1.5", "0.8 : 1.8");
  const patch = (...pairs) => readRepair(edits(...pairs), good);
  check("literal, unordered edits stay relative to one draft",
    patch(["1.5","$&"],["tail wave","1.5"]).script === good.replace("1.5", () => "$&").replace("tail wave","1.5"));
  check("no guessing at missing, repeated, overlapping or malformed edits",
    [patch(["missing","x"]), readRepair(edits([" ","x"]),"scene=1 +2"), patch(["a","x"]), patch(["tail wave","x"],["tail","y"]),
     patch(["tail wave","x"],["missing","y"]), patch(["tail wave",3]), patch(["scene =","other ="]),
     patch(["tail wave","tail wave"]), patch(), readRepair('{"edits":',good), readRepair("none",good),
     readRepair(edits(["a","b"]),"scene = 'aa'"), readRepair(edits(["aa","b"]),"scene = 'aaa'"),
     readRepair(edits(["a","b"]),"scene = 'a"+"z".repeat(60000)+"'"),
     readRepair(edits(["x","yy"]),"scene = 'x"+"z".repeat(59989)+"'")].every(r=>r.none && !r.script));
  const many = Array.from({length:13}, (_, i) => ["[" + i + "]","x"]);
  const long = good + "// " + many.map(([s]) => s).join("");
  check("the edit limit applies only to local repairs",
    readRepair(edits(...many.slice(0,12)),long).script === good + "// " + "x".repeat(12) + "[12]" &&
    readRepair(edits(...many),long).none && readRepair(JSON.stringify({edits:[["tail","x"]],other:true}),good).none);
  check("a full rewrite is still an option",readRepair(good,broken).script === good);
  const { writer, told, shown } = writerWith([good, fix], "", ["broken: the grip slips", "ok"]);
  const r = await writer.write(ask);
  check("a localized correction is rendered and reviewed again before release",r.script === fixed &&
    r.film?.frames.length === 30 && r.timing.review_pass === 1 && r.timing.review_reject === 1 &&
    shown.length === 2 && shown[0][0].source.data !== shown[1][0].source.data &&
    told.length === 2 && JSON.parse(told[1]).failed.includes("grip slips") &&
    JSON.parse(told[1]).do.includes("edits") && !told[0].includes("edits"));
  writer.close();
  for (const [reply, times] of [[fix,2], [edits(["missing","x"]),1], ["none",1]]) {
    const w = writerWith([good,reply], "", ["broken: grip", "broken: grip"]);
    const result = await w.writer.write(ask);
    check("a second rejection, ambiguous edit or refusal releases nothing", result.blocked && !result.script &&
      !result.film && w.shown.length === times && w.told.length === 2);
    w.writer.close();
  }
  const invalid = writerWith([good, edits(["d.step", "d.missing"])], "", ["broken: grip","ok"]);
  const failed = await invalid.writer.write(ask);
  check("a patch cannot bypass the player", failed.none && !failed.film && invalid.shown.length === 1);
  invalid.writer.close();
  const held = writerWith([good,fix], "", ["broken: grip","fail","ok"]);
  const wait = await held.writer.write(ask), resume = await held.writer.write(ask);
  check("review outage holds only the corrected draft for the matching retry",
    wait.blocked && !wait.film && resume.script === fixed && held.told.length === 2 &&
    held.shown.length === 3 && held.shown[1][0].source.data === held.shown[2][0].source.data);
  held.writer.close();
}

{
  const agent = pretend(['worn = {name:"cap", on:"head"}', "1. New notes."]);
  let release, began = false;
  const rendering = new Promise(resolve => { release = resolve; });
  const delayedWriter = createWriter({query:agent.query,models:{sonnet:"s"},patience:30,
    player:{manual:async()=>({}),worn:()=>[],tryWorn:()=>{began=true; return rendering;}}});
  const late = await delayedWriter.wear(ask);
  const next = await delayedWriter.lessons({...ask,judged:[{verdict:"rejected",script:good}]});
  release({frames:[[]]});
  await new Promise(resolve=>setImmediate(resolve));
  check("an expired render cannot start a critic or consume the next queued result",
    began && late.none && next === "1. New notes." && !agent.critics.length && agent.systems.length===2);
  delayedWriter.close();

  for (const kind of ["wear","lessons"]) {
    const agent = pretend([]);
    let release;
    const manual = new Promise(resolve => { release = resolve; });
    const delayed = createWriter({query:agent.query, models:{sonnet:"s"}, patience:15,
      player:{manual:()=>manual, worn:()=>[]}});
    await delayed[kind]({...ask, judged:[{script:good,verdict:"rejected"}]});
    release({});
    await new Promise(resolve=>setImmediate(resolve));
    check(kind+" expiry cannot start a paid request after late manual loading", agent.systems.length === 0);
    delayed.close();
  }
}
if (process.argv[2] === "cloud") {
  const { query } = await import("./cloud-usage.mjs"), config = loadConfig();
  const env = () => Object.fromEntries(["HOME", "USER", "LOGNAME", "SHELL", "LANG", "TMPDIR", "PATH"].filter(k => process.env[k]).map(k => [k, process.env[k]]));
  const real = createWriter({ query, claude: findProgram("claude") ?? "claude", cleanEnv: env, models: config.builder.models, player });
  const started = Date.now();
  const r = await real.write({ character: "octopus", wanted: "plays a little guitar", model: "sonnet" });
  console.log("SCENE_TIMING", JSON.stringify(r.timing));
  check("cloud: asked for something new, it writes a scene that runs", r.script && r.film?.frames.length >= 30 && r.film.name, { seconds: (Date.now() - started) / 1000, name: r.film?.name, about: r.film?.about, why: r.why });
  real.close();
}
console.log(JSON.stringify({ failures }));
process.exit(failures ? 1 : 0);
