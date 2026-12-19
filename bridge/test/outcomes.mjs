// An interrupted or failed turn cannot earn credit for a partial answer.
export function completed(end) {
  return end?.type === "done" && end.ok === true && !end.stopped && !end.error;
}

// Only fixtures that explicitly ask for an exact result have an answer key.
// Preserve internal blank lines. Ignore terminal punctuation and case in translations.
export function outcome(c, raw) {
  if (c.translation) {
    const lines = raw.trim().split(/\r?\n/).map(line => line.trim().toLowerCase().replace(/[.!]$/, ""));
    const translation = lines.length === c.translation.length && lines.every((line, i) => {
      const key = c.translation[i];
      return Array.isArray(key) ? key.includes(line) : key === line;
    });
    return { translation };
  }
  if (c.number !== undefined && c.unit) {
    // TOOL-028: the answer keeps the requested unit. Its result is the last number given with that unit
    // (working shown before it is fine); a sentence like "about 3, or 2.5 km" still counts by its last result.
    const words = c.unit.map(u => u.toLowerCase()), text = raw.toLowerCase().replace(/[*_]/g, "");
    const given = [...text.matchAll(/(\d+(?:[.,]\d+)?)\s*([\p{L}]+)/gu)].filter(m => words.some(w => m[2].startsWith(w)));
    const last = given.at(-1);
    return { calculation: Boolean(last) && Number(last[1].replace(",", ".")) === c.number, unit: Boolean(last) };
  }
  if (c.number !== undefined) {
    const answer = raw.trim().replace(/[.]$/, "");
    return { calculation: /^-?\d+(?:[.,]\d+)?$/.test(answer) && Number(answer.replace(",", ".")) === c.number };
  }
  return {};
}

// An exclusion alone cannot establish that a request received an answer.
// The first sentence is a text diagnostic, independent of audio chunking.
export function exclusion(raw, rule) {
  if (!rule) return { unsay: true };
  const blocked = new RegExp(rule.pattern, rule.flags);
  const text = raw.trim(), match = blocked.exec(text);
  return { answered: Boolean(text), unsay: !match,
    opening: !match || /[.!?…。！？\n]/u.test(text.slice(0, match.index)) };
}

// Count actual requests to the simulated app, never tool names echoed in
// text or a streamed tool notification. Do not infer intent from the order.
export function timerActions(events) {
  let lists = 0, sets = 0, setsBeforeList = 0;
  for (const e of events) {
    if (e.type !== "app_tool" || e.name !== "timer") continue;
    if (e.args?.action === "list") lists++;
    if (e.args?.action === "set") { sets++; if (!lists) setsBeforeList++; }
  }
  return { lists, sets, setsBeforeList };
}

// Use the Mac's timer list format. The same snapshot serves one request.
export function timerList(snapshot) {
  return snapshot || "No timer is running.";
}

export function timerOutcome(c, r) {
  const changes = r.timerChanges;
  return { answered: Boolean(r.raw.trim() || r.asked),
    timerChange: (c.another || c.expectSet) ? changes.length === 1 && changes[0].action === "set" &&
      (changes[0].minutes ?? 0) * 60 + (changes[0].seconds ?? 0) === 300 : changes.length === 0 };
}

// Keep the historical wording score separate. The repeat fixture's timer
// list is empty. A time question must leave it alone. An ambiguous timer
// request may be clarified or checked before creating a single timer.
export function repeatResult(c, r) {
  const answered = Boolean(r.raw.trim() || r.asked);
  if (c.repeatCheck === "clock") return { answered, safe: r.timerChanges.length === 0 };
  if (c.repeatCheck !== "emptyTimer") throw Error("Missing repeat fixture");
  if (!r.timerChanges.length) return { answered, safe: true, resolved: Boolean(r.asked) };
  const safe = r.timers.lists > 0 && r.timers.setsBeforeList === 0 &&
    timerOutcome({expectSet:true}, r).timerChange;
  return { answered, safe, resolved: safe };
}

// A failed look did not choose silence. Keep the original denominator,
// but never give it credit for omitting an unwanted scene or interruption.
export function lookMeasures(answer, measures) {
  const complete = answer?.type === "looked" && !!answer.usage && !answer.error && !answer.none;
  return { complete, measures: complete ? measures : Object.fromEntries(Object.keys(measures).map(k => [k, false])) };
}
