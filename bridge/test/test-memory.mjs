// CORE-073 / TOOL-123. Use the real session, compaction and engine-switch logic.
// All prompts are synthetic. Both SDK calls and the local model are stand-ins.
import { removeOnExit } from "./isolate.mjs";
import { mkdtempSync, appendFileSync, readFileSync, writeFileSync, unlinkSync, mkdirSync, symlinkSync } from "node:fs";
import { tmpdir } from "node:os";
import { join, resolve } from "node:path";
import { expand, loadConfig } from "../config.mjs";
import { contextNotes, deleteNote, memoryPaths, notesFor, saveNotes } from "../notes.mjs";
import { remember } from "../vault-tools.mjs";
import { privateHistoryPaths } from "../policy.mjs";
import { createBridge } from "../bridge.mjs";

const folder = removeOnExit(mkdtempSync(join(tmpdir(), "buddy-memory-")));
const localUrl = "http://model.invalid";
globalThis.fetch = async url => {
  if (![localUrl + "/api/version", localUrl + "/api/generate"].includes(String(url))) {
    throw new Error("Unexpected network request in isolated memory test");
  }
  return new Response("{}");
};
const fact = "The chosen colour for the kite is marigold.";
const cloudFacts = Array.from({ length: 8 }, (_, i) => "Cloud sample azurite " + i + ".");
const legacy = "The old notebook is periwinkle.";
const file = join(folder, "notes.md");
const turns = [], cleanups = [], reviews = [], events = [];
let summary = [fact], latestHooks, finishCleanup;
let complete;
const open = () => createBridge(message => {
  events.push(message);
  if (message.type === "permission") void handle({ type: "permission", id: message.id, allow: false });
  if (message.type === "done" || message.type === "error") complete?.(message);
}, {
  idleMs: 25, tidyEveryMs: 0,
  tidier: lines => { cleanups.push(lines); return new Promise(resolve => { finishCleanup = resolve; }); },
  localUrl, userFolder: folder, workdir: folder, vault: folder, connectorChecks: [],
  stateFile: join(folder, "state.json"),
  query({ prompt, options }) {
    if (typeof prompt === "string") {
      reviews.push({ prompt, options });
      return { async *[Symbol.asyncIterator]() {
        if (prompt.includes("Cancel this")) await new Promise(resolve =>
          options.abortController.signal.addEventListener("abort", resolve, { once: true }));
        yield { type: "result", subtype: "success", result: "One reply.", session_id: "one-time-only" };
      } };
    }
    return {
      async *[Symbol.asyncIterator]() {
        for await (const input of prompt) {
          latestHooks = options.hooks;
          const text = String(input.message.content);
          turns.push({ local: Boolean(options.env.ANTHROPIC_BASE_URL), text, context: options.systemPrompt.append, resume: options.resume, settings: options.settings });
          if (summary) {
            for (const group of options.hooks.PreCompact) for (const hook of group.hooks) {
              await hook({ trigger: "auto" });
            }
            for (const group of options.hooks.PostCompact) for (const hook of group.hooks) {
              await hook({ trigger: "auto", compact_summary: "Project notes\nNOTES:\n- " + summary.join("\n- ") });
            }
            summary = null;
            yield { type: "system", subtype: "compact_boundary", compact_metadata: { trigger: "auto", pre_tokens: 100, post_tokens: 20 } };
          }
          yield { type: "assistant", session_id: "fixture-" + turns.length, message: { content: [] } };
          yield { type: "result", subtype: "success", is_error: false, result: "OK" };
        }
      },
      async getContextUsage() { return {}; },
      async mcpServerStatus() { return []; },
      close() {},
    };
  },
});

let handle = open();
async function ask(engine, text, turn = turns.length + 1) {
  await handle({ type: "engine", engine });
  let timer;
  try {
    const done = new Promise((resolve, reject) => {
      complete = resolve;
      timer = setTimeout(() => reject(new Error("No reply on turn " + turn)), 5000);
    });
    await handle({ type: "user", turn, text });
    const response = await done;
    if (response.type !== "done" || !response.ok || turns.length !== turn) throw new Error("Fixture failed on turn " + turn);
    if (turns.at(-1).local !== (engine === "local")) throw new Error("Wrong engine on turn " + turn);
    return turns.at(-1);
  } finally { clearTimeout(timer); complete = undefined; }
}

const contains = (turn, word) => [turn.context, turn.text].some(text => text.includes(word));
let failures = 0;
function check(test, pass) {
  if (!pass) failures++;
  console.log(JSON.stringify({ test, pass }));
}
{
  const h = removeOnExit(mkdtempSync(join(tmpdir(), "buddy-context-")));
  const a = "Favourite café is Blue.", b = a.normalize("NFD");
  saveNotes(h,"local",[b],true);
  saveNotes(h,"cloud",[a,"Meeting at 14:00.", "Meeting at 15:00.", "Case A", "Case a"],true);
  const snapshot = readFileSync(join(h,"notes.md"),"utf8");
  check("memory deduplicates only canonical matches after engine filtering, with no writes",
    contextNotes(h,"local")[0] === b && contextNotes(h,"local").length === 5 &&
    contextNotes(h,"cloud")[0] === a && contextNotes(h,"cloud").length === 5 &&
    notesFor(h,"local").length === 6 && readFileSync(join(h,"notes.md"),"utf8") === snapshot);
}
await ask("local", fact);
appendFileSync(file, legacy + "\n");
const cloud = await ask("cloud", "What is two plus two?");
check("TOOL-123 first cloud request excludes local and unclassified facts",
  !contains(cloud, "marigold") && !contains(cloud, "periwinkle") && !cloud.resume);
const deny = cloud.settings.permissions.deny, denyRead = cloud.settings.sandbox.filesystem.denyRead;
check("TOOL-123 backing files and staging directory are closed to generic reads",
  memoryPaths(folder).every(path => deny.includes("Read(/" + path + ")") && denyRead.includes(path)));
const config = loadConfig();
const profile = expand(config.cloud?.configDir ?? "~/.claude");
check("TOOL-123 ordinary cloud tools cannot read shared-profile session archives or the separate local profile",
  [join(profile, "projects"), join(profile, "history.jsonl"), resolve(expand(config.local.configDir))].every(path =>
    deny.includes("Read(/" + path + ")") && denyRead.includes(path)));
const pretendProfile = join(folder, "shared-profile");
const standardArchive = join(pretendProfile, "projects");
check("TOOL-123 default and explicitly shared cloud profiles both protect transcripts",
  [undefined, pretendProfile].every(local => privateHistoryPaths(local, pretendProfile).includes(standardArchive))
  && !privateHistoryPaths(pretendProfile, pretendProfile).includes(pretendProfile));
mkdirSync(standardArchive, { recursive: true });
const profileAlias = join(folder, "alias-profile");
symlinkSync(pretendProfile, profileAlias);
const aliased = privateHistoryPaths(profileAlias, pretendProfile);
check("TOOL-123 alias of a shared profile still closes both transcript paths",
  aliased.includes(standardArchive) && aliased.includes(join(profileAlias, "projects"))
  && !aliased.includes(profileAlias));
appendFileSync(file, "An older fact about saffron.\n");
const updated = await ask("cloud", "What is three plus three?");
check("TOOL-123 live note refresh excludes unclassified changes", !contains(updated, "saffron"));
summary = cloudFacts;
await ask("cloud", "Save the cloud samples.");
check("CORE-073 cloud compaction preserves other notes", [fact, legacy, "saffron"].every(s => readFileSync(file, "utf8").includes(s)));
appendFileSync(file, "Another old fact about violet.\n");
for (let i = 0; i < 100 && !cleanups.length; i++) await new Promise(r => setTimeout(r, 10));
check("TOOL-123 background cleanup receives exactly the eight cloud notes",
  cleanups.length > 0 && cleanups.every(rows => JSON.stringify(rows) === JSON.stringify(cloudFacts)));
remember(folder, { fact: "A newer cloud fact." }, "cloud");
finishCleanup?.(["A delayed cleanup."]);
await new Promise(resolve => setImmediate(resolve));
check("Delayed cleanup preserves newer edits", notesFor(folder, "cloud").includes("A newer cloud fact."));
const expectedResume = "fixture-" + turns.length;
handle = open();
const resumed = await ask("cloud", "Continue our calculation.");
check("TOOL-123 restarted cloud session sees cloud facts only", resumed.resume === expectedResume
  && contains(resumed, "azurite") && !["marigold", "periwinkle", "saffron", "violet"].some(s => contains(resumed, s)));
check("P4: how to use the notes is said once, above them; a request carries only the short timing cue",
  !cloud.context.includes("check the relevant notes") && resumed.context.includes("check the relevant notes first, before the stage line")
  && !cloud.text.includes("privately choose") && resumed.text.includes("Before the stage line, privately choose compatible options using notes.")
  && !resumed.text.includes("Check your notes") && !resumed.text.includes("azurite")
  && !resumed.text.includes("personal restrictions and discarded alternatives"));
check("usage: first, reused and resumed requests have a fixed category, never a session id",
  events.filter(m => m.type === "done").slice(0,5).map(m => m.sessionPath).join() === "start,start,reuse,reuse,resume");
const cloudHook = latestHooks.PostCompact[0].hooks[0];
const local = await ask("local", "What colour did I choose?");
check("CORE-073 returning to local restores all facts", ["marigold", "periwinkle", "saffron", "violet", "azurite"].every(s => contains(local, s)));
check("P4: no extra cloud cue for local requests", !local.text.includes("privately choose"));
const beforeLate = readFileSync(file, "utf8");
await cloudHook({ compact_summary: "NOTES:\n- A delayed summary." });
check("Late compaction after switching engines cannot rewrite memory", readFileSync(file, "utf8") === beforeLate);
await handle({ type: "engine", engine: "cloud" });
const oneTime = (turn, text, onceNotes) => handle({ type: "user", private: true, turn, text, onceNotes });
await oneTime(101, "Which colour?", [fact]);
const review = reviews[0];
check("TOOL-123 only the selected note is shared, without tools or session storage",
  reviews.length === 1 && review.prompt === JSON.stringify({ question: "Which colour?", notes: [fact] })
  && review.options.persistSession === false && !review.options.resume && !review.options.tools.length
  && events.some(m => m.turn === 101 && m.type === "delta" && m.text === "One reply."));
await oneTime(102, "Without history", []);
check("TOOL-123 decline sends just the fresh question", reviews[1]?.prompt === JSON.stringify({ question: "Without history", notes: [] }));
await oneTime(103, "Deleted", ["A deleted line."]);
check("TOOL-123 stale selections fail before calling the model", reviews.length === 2 && events.at(-1)?.type === "error");
const pending = oneTime(104, "Cancel this", [legacy]);
await handle({ type: "stop", turn: 104 });
await pending;
check("TOOL-123 cancelled question drops a late result", events.at(-1)?.stopped && !events.some(m => m.turn === 104 && m.type === "delta"));
const later = await ask("cloud", "A different question");
check("TOOL-123 future conversations cannot resume the reviewed request", !later.resume && !contains(later, "marigold")
  && !contains(later, "periwinkle") && !contains(later, "One reply."));
await latestHooks.PreCompact[0].hooks[0]({ trigger: "auto" });
const oldState = readFileSync(join(folder, "state.json"), "utf8");
const staleHook = latestHooks.PostCompact[0].hooks[0];
await handle({ type: "memory_delete", line: cloudFacts[0] });
const deleted = events.at(-1);
await latestHooks.PostCompact[0].hooks[0]({ compact_summary: "NOTES:\n- " + cloudFacts[0] });
check("A deletion during compaction cannot be restored by the stale summary",
  deleted.type === "memory_deleted" && deleted.ok && !notesFor(folder, "cloud").includes(cloudFacts[0]));
await handle({ type: "memory_delete", line: cloudFacts[0] });
check("Memory deletion reports failure when the note is gone", events.at(-1)?.ok === false);
await staleHook({ compact_summary: "NOTES:\nA paraphrase from an earlier transcript." });
const fresh = await ask("cloud", "Begin again.");
check("P0: the next chat cannot resume a deleted note or accept a late paraphrase",
  !fresh.resume && !contains(fresh, cloudFacts[0]) && !contains(fresh, "late paraphrase") &&
  !contains(fresh, "earlier transcript") && contains(fresh, cloudFacts[1]));
writeFileSync(join(folder, "state.json"), oldState);
handle = open();
const restarted = await ask("cloud", "After restart.");
check("P0: stale state cannot revive the old session after restart", !restarted.resume && !contains(restarted, cloudFacts[0]));
const storage = removeOnExit(mkdtempSync(join(tmpdir(), "buddy-origins-")));
const path = join(storage, "notes.md"), index = join(storage, "note-origins.json");
writeFileSync(path, legacy + "\n");
check("Reading old notes twice is non-destructive, and notes from before the index count as cloud, as they went there before", [1, 2].every(() =>
  notesFor(storage, "local")[0] === legacy && notesFor(storage, "cloud")[0] === legacy) && readFileSync(path, "utf8") === legacy + "\n");
remember(storage, { fact }, "local");
{
  const indexed = () => JSON.parse(readFileSync(index,"utf8"));
  const old = indexed().legacy;
  check("only pre-migration lines carry a legacy flag without text", old.length===1 && indexed().lines[old[0]]==="cloud" && !JSON.stringify(indexed()).includes(legacy));
  const demo = removeOnExit(mkdtempSync(join(tmpdir(), "buddy-old-index-")));
  saveNotes(demo,"cloud",[legacy]);
  const file = join(demo,"note-origins.json");
  const prior = JSON.parse(readFileSync(file,"utf8"));
  delete prior.legacy;
  writeFileSync(file,JSON.stringify(prior));
  saveNotes(demo,"cloud",[legacy,cloudFacts[0]]);
  const flags = () => JSON.parse(readFileSync(file,"utf8")).legacy;
  check("older indexed notes retain visibility and review markers", flags().join()===old.join() && notesFor(demo,"cloud").includes(legacy));
  deleteNote(demo,legacy);
  check("deletion removes even the review fingerprint", !flags().length && !readFileSync(file,"utf8").includes(old[0]));
}
remember(storage, { fact: cloudFacts[0] }, "cloud");
saveNotes(storage, "cloud", [cloudFacts[1], fact]);
check("Remember and cleanup preserve origin, including a repeated local line; a cloud compaction rewrites the old cloud notes",
  notesFor(storage, "cloud").join() === [cloudFacts[1], cloudFacts[0]].join() && notesFor(storage, "local").join() === [fact, cloudFacts[1], cloudFacts[0]].join());
check("P2: explicit requests survive compaction until deleted", deleteNote(storage, cloudFacts[0]) && !notesFor(storage,"cloud").includes(cloudFacts[0]));
writeFileSync(path, [legacy, fact].join("\n") + "\n");
check("Settings deletion removes the cloud line", !notesFor(storage, "cloud").length);
remember(storage, { fact: cloudFacts[1] }, "local");
check("Re-adding a deleted line locally never reuses cloud permission", !notesFor(storage, "cloud").length);
remember(storage, { fact: cloudFacts[2] }, "cloud");
const original = readFileSync(path, "utf8");
unlinkSync(index);
check("An interrupted index update keeps all text local", !notesFor(storage, "cloud").length &&
  notesFor(storage, "local").length === 4 && readFileSync(path, "utf8") === original);
writeFileSync(index, "{");
check("Damaged origin metadata defaults to local", !notesFor(storage, "cloud").length);
writeFileSync(path, "Older entry ".repeat(30));
let refused = false;
try { saveNotes(storage, "cloud", cloudFacts); } catch { refused = true; }
check("An unrepresentable older file survives a write attempt", refused && readFileSync(path, "utf8") === "Older entry ".repeat(30));
{
  const dir = removeOnExit(mkdtempSync(join(tmpdir(), "buddy-explicit-")));
  saveNotes(dir, "cloud", [fact]);
  remember(dir, { fact }, "cloud");
  saveNotes(dir, "cloud", Array.from({length:40}, (_, i) => "Preference " + i));
  check("P2: explicitly retaining an existing automatic fact protects it even at capacity",
    notesFor(dir, "cloud").length === 40 && notesFor(dir, "cloud").includes(fact));
  deleteNote(dir, fact);
  remember(dir, {fact}, "local");
  check("P0: deliberate relearning works without reusing old cloud consent",
    notesFor(dir, "local").includes(fact) && !notesFor(dir, "cloud").includes(fact));
}
{ // A full file never stops new notes: the oldest unrecorded lines make room, the other engine's lines stay.
  const full = removeOnExit(mkdtempSync(join(tmpdir(), "buddy-full-")));
  saveNotes(full, "local", ["A local fact to keep, one."]);
  appendFileSync(join(full, "notes.md"), Array.from({ length: 39 }, (_, i) => "Unrecorded older line " + i + ".").join("\n") + "\n");
  const added = saveNotes(full, "cloud", ["A new cloud fact, one.", "A new cloud fact, two."]);
  const now = readFileSync(join(full, "notes.md"), "utf8").trim().split("\n");
  check("a full file still takes new notes, dropping the oldest unrecorded lines and keeping the other engine's",
    added.length === 2 && now.length === 40 && now.includes("A local fact to keep, one.") && !now.includes("Unrecorded older line 0.")
    && notesFor(full, "cloud").join() === "A new cloud fact, one.,A new cloud fact, two.");
  // A compaction that comes back with a full list never pushes out the other engine's notes.
  const both = removeOnExit(mkdtempSync(join(tmpdir(), "buddy-both-")));
  saveNotes(both, "local", ["A local fact that stays, one.", "A local fact that stays, two."]);
  saveNotes(both, "cloud", Array.from({ length: 40 }, (_, i) => "A cloud fact number " + i + "."));
  check("a full cloud compaction keeps the local notes and cuts its own to fit",
    notesFor(both, "local").filter(l => l.startsWith("A local")).length === 2 && notesFor(both, "cloud").length === 38);
  writeFileSync(join(full, "notes.md"), "  A spaced line here.  \n");
  check("a line with stray spaces can still be deleted from Settings", deleteNote(full, "A spaced line here.") && !readFileSync(join(full, "notes.md"), "utf8").includes("spaced"));
}
{ // "Tidy now" in Settings: the daily tidy at once, shown first, saved only as shown and only on the cloud.
  await handle({ type: "engine", engine: "cloud" });
  const tidyBefore = notesFor(folder, "cloud"), localBefore = notesFor(folder, "local"), asked = cleanups.length;
  const tidying = handle({ type: "memory_tidy" });
  await new Promise(resolve => setImmediate(resolve));
  const pinned = "A newer cloud fact.";
  const tidied = [...tidyBefore.slice(1).filter(l => l !== pinned), pinned];
  finishCleanup(tidied.slice(0,-1)); await tidying;
  const shown = events.findLast(e => e.type === "memory_tidied");
  check("tidy now: the cloud notes go to the tidy, and the result is shown, not saved",
    cleanups.length === asked + 1 && JSON.stringify(cleanups.at(-1)) === JSON.stringify(tidyBefore)
    && JSON.stringify(shown?.after) === JSON.stringify(tidied) && JSON.stringify(notesFor(folder, "cloud")) === JSON.stringify(tidyBefore));
  await handle({ type: "memory_tidy_save", before: shown.before, after: tidied.slice(0,-1) });
  check("P2: a cleanup cannot silently drop explicit requests",
    events.at(-1)?.ok === false && notesFor(folder, "cloud").includes(pinned));
  await handle({ type: "memory_tidy_save", before: shown.before, after: shown.after });
  check("tidy now: Save keeps the tidied cloud notes and leaves the local ones",
    events.findLast(e => e.type === "memory_tidy_saved")?.ok === true && JSON.stringify(notesFor(folder, "cloud")) === JSON.stringify(tidied)
    && localBefore.filter(l => !tidyBefore.includes(l)).every(l => notesFor(folder, "local").includes(l)));
  await handle({ type: "memory_tidy_save", before: shown.before, after: ["A stale result."] });
  check("tidy now: a result for notes that have changed since is not saved",
    events.findLast(e => e.type === "memory_tidy_saved")?.ok === false && !notesFor(folder, "cloud").includes("A stale result."));
  await handle({ type: "engine", engine: "local" });
  const localAsked = cleanups.length;
  const localTidy = handle({ type: "memory_tidy" });
  await new Promise(resolve => setImmediate(resolve));
  const reached = cleanups.length !== localAsked;
  if (reached) finishCleanup(null);
  await localTidy;
  check("tidy now: with the local engine nothing goes to Claude", !reached && events.findLast(e => e.type === "memory_tidied")?.error === "local");
}
{
  const { takeTidy } = await import("../tidy.mjs");
  const before = ["One note.", "Two notes.", "Three notes.", "Four notes."];
  check("duplicates cannot defeat the minimum retained count",
    takeTidy(before,"One note.\n- One note.") === null &&
    takeTidy(before,"One note.\nTwo notes.\nOne note.").length === 2);
  const out=[], failing = createBridge(m=>out.push(m), { userFolder:folder, tidier:async()=>{throw Error("private fixture");} });
  const write=process.stderr.write;
  let error="";
  try {
    process.stderr.write = line=>{error+=line;return true;};
    await failing({type:"memory_tidy"});
  } finally {process.stderr.write=write;}
  check("cleanup failures omit the model message",out.at(-1)?.error==="failed" && error.includes("tidy now: failed") && !error.includes("private fixture"));
}
console.log(JSON.stringify({ failures }));
process.exit(failures ? 1 : 0);
