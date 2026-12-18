// A control request only. No prompts, tools or user text. Prefer the conversation's
// live transport. Before the first turn keep one idle transport, never one per tick.
import { createHash } from "node:crypto";

export function planSample(usage, info, now = Date.now()) {
  const w = usage?.rate_limits?.five_hour, used = w?.utilization;
  const reset = Date.parse(w?.resets_at);
  if (usage?.rate_limits_available !== true || !Number.isFinite(used) || used < 0 || used > 100 ||
      !Number.isFinite(reset) || reset <= now || typeof info?.email !== "string" || !info.email.trim()) return null;
  const scope = createHash("sha256").update(JSON.stringify([info.email, info.organization ?? ""])).digest("hex").slice(0,24);
  return { scope, reset: reset / 1000, used };
}

export function planWatch(open, timeout = 15000) {
  let idle, busy = false, epoch = 0, last;
  function release() {
    epoch++;
    last = null;
    idle?.close();
    idle = null;
  }
  async function read(q) {
    if (last?.q === q && Date.now() - last.at < 30000) return last.promise;
    const promise = q.usage_EXPERIMENTAL_MAY_CHANGE_DO_NOT_RELY_ON_THIS_API_YET?.({ skipBehaviors: true });
    last = { q, at: Date.now(), promise };
    return promise;
  }
  async function sample(live) {
    if (busy) return;
    busy = true;
    let timer;
    const mine = epoch;
    try {
      const q = live ?? (idle ??= open()).q;
      const [usage,info] = await Promise.race([
        Promise.all([read(q), q.accountInfo()]),
        new Promise((_,reject) => { timer = setTimeout(() => reject(Error("timeout")), timeout); })
      ]);
      if (mine !== epoch) return;
      const result = planSample(usage,info);
      if (!result) release();
      return result;
    } catch {
      if (mine === epoch) { release(); return null; }
    } finally { clearTimeout(timer); busy = false; }
  }
  return { read, release, sample };
}
