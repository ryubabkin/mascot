// Read-only inventory. Report no paths, names, scripts, occasions or user feedback.
import { readFileSync, readdirSync } from "node:fs";
import { homedir } from "node:os";
import { join } from "node:path";
import assert from "node:assert/strict";

function totals(books) {
  const counts = { recorded: 0, unseen: 0, once: 0, repeated: 0, assigned: 0, rejected: 0, unreadable: 0 };
  for (const read of books) {
    let scenes;
    try { scenes = read().scenes; } catch {}
    if (!Array.isArray(scenes)) { counts.unreadable++; continue; }
    for (const s of scenes) {
      if (s?.reflected !== true) continue;
      counts.recorded++;
      if (s.state === "rejected") { counts.rejected++; continue; }
      if (s.uses?.length) counts.assigned++;
      counts[s.shown > 1 ? "repeated" : s.shown === 1 ? "once" : "unseen"]++;
    }
  }
  return counts;
}

if (process.argv[2] === "--selftest") {
  const scenes = [0,1,4].map(shown => ({ reflected: true, shown, name: "private" }));
  scenes[2].uses = ["goodbye"];
  scenes.push({ reflected: true, state: "rejected", shown: 2 }, {shown: 10}, {reflected: false});
  assert.deepEqual(totals([() => ({scenes}), () => JSON.parse("{")]),
    {recorded: 4, unseen: 1, once: 1, repeated: 1, assigned: 1, rejected: 1, unreadable: 1});
} else {
  const dir = join(process.env.CA_USER_FOLDER || join(homedir(), "Library/Application Support/Buddy"), "sketchbook");
  let files = [];
  try { files = readdirSync(dir, {withFileTypes:true}); }
  catch (error) { if (error.code !== "ENOENT") { console.error("Could not read sketchbooks"); process.exit(1); } }
  console.log(totals(files.filter(f => f.isFile() && f.name.endsWith(".json"))
    .map(f => () => JSON.parse(readFileSync(join(dir, f.name), "utf8")))));
}
