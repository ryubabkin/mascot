import { randomUUID } from "node:crypto";
import { receipts } from "./board-receipts.mjs";

// One owner per profile. Commit is synchronous. Only the presentation may
// overlap another edit. An interrupted write is never replayed by recovery.
const active = new Set();
export async function perform(root, commit, present, ask) {
  const log = receipts(root);
  for (const id of log.ids()) {
    if (active.has(id)) {
      if (log.state(id) === "unknown") throw Error("Waiting for verification");
      continue;
    }
    if (log.state(id) === "unknown") {
      active.add(id);
      try {
        const status = await ask?.();
        if (["completed","not_applied"].includes(status)) log.finish(id,status);
      } finally { active.delete(id); }
      throw Error("An earlier edit needs verification. No new change made. Check with the user before any further edits.");
    }
    log.retire(id);
  }
  const id = randomUUID();
  if (!log.reserve(id)) throw Error("Action already reserved");
  active.add(id);
  try {
    let result;
    // The board writer only throws before its atomic rename.
    try { result = commit(); }
    catch (error) { log.finish(id,"not_applied"); throw error; }
    let physical = "unknown", detail = "";
    try {
      log.finish(id,"completed");
      const reply = await present();
      detail = typeof reply === "string" ? reply : reply?.text;
      if (typeof reply?.physicalCompleted === "boolean") {
        physical = reply.physicalCompleted ? "completed" : "incomplete";
        log.motion(id,physical);
      }
    } catch { /* Lost app reply or disk failure cannot undo the edit. */ }
    const warning = physical === "completed" ? "" :
      " Edit committed. Motion " + physical + ". Do not repeat the edit.";
    return { structuredContent:{ id, operation:"completed", physical },
      content:[{ type:"text", text:result + warning + (detail ? " " + detail : "") }] };
  } finally { active.delete(id); }
}
