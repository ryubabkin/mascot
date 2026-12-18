// The judge: one call to TypeSafe's Jev with several typed questions over one state, and "no answer"
// (null) on any failure: no key, the switch off, a timeout, an error, or no answer that is what was asked. Each
// question stands on its own: one answer that isn't what was asked is dropped, the others are kept.
// Nothing waits on it: whoever asks goes on as if there were no judge when it says nothing.
// The key comes from the app (kept in the Keychain, entered in Settings); the helper keeps it in memory only.
// API: https://docs.typesafe.ai/api.md
export const jevUrl = "https://api.typesafe.ai/v1/systemone";
export const stateMost = 1000;          // characters of state at most, as JSON

export function createJev({ fetch = globalThis.fetch, url = jevUrl, model = "jev-latest", timeoutMs = 800 } = {}) {
  let key = "", on = false, failing = false, latest = 0;
  const pending = new Set();
  const kinds = new Set(["choice", "noul", "score"]);
  // An answer is used only if it came back with its question's own type and plain numbers.
  const fits = (asked, got) => {
    if (asked.type !== got?.type) return false;
    const probability = n => Number.isFinite(n) && n >= 0 && n <= 1;
    if (got.type === "noul") return probability(got.noul);
    const p = got.probabilities;
    if (!p || typeof p !== "object" || Array.isArray(p) || !Object.values(p).every(probability)) return false;
    if (got.type === "choice" && !Object.keys(p).every(k => Object.hasOwn(asked.criteria, k))) return false;
    if (got.type === "score") return Number.isFinite(got.score);
    // A contradictory or ambiguous result cannot authorize an action.
    return Object.hasOwn(p, got.choice) && Math.abs(Object.values(p).reduce((a,b) => a+b, 0) - 1) <= 0.01 &&
      Object.entries(p).every(([k,v]) => k === got.choice || v < p[got.choice]);
  };
  return {
    // From the app: the switch and the key. An empty key, or the switch off: no calls at all.
    set(next) {
      const enabled = typeof next.on === "boolean" ? next.on : on;
      const credential = typeof next.key === "string" ? next.key.trim() : key;
      if (enabled === on && credential === key) return;
      on = enabled; key = credential; failing = false; latest++;
      for (const request of pending) request.abort();
      pending.clear();
    },
    get ready() { return on && key.length > 0; },
    // The last call got no reply (an error, a timeout, a bad body): who would wait for the next one doesn't.
    get failing() { return failing; },
    // questions: { id: { type, instructions, criteria } }. Gives { id: answer } or null; `ms` how long it took.
    async ask(state, questions, deadlineMs = timeoutMs) {
      if (!on || !key) return null;
      const ids = Object.keys(questions ?? {});
      if (!ids.length || !ids.every(id => kinds.has(questions[id]?.type))) return null;
      // "A short text of each request" (Settings): a longer state is not sent at all.
      if (JSON.stringify(state ?? null).length > stateMost) return null;
      const sequence = ++latest;
      const stop = new AbortController(), timer = setTimeout(() => stop.abort(), Math.min(timeoutMs, deadlineMs));
      pending.add(stop);
      let valid = false;
      try {
        const r = await fetch(url, {
          method: "POST", signal: stop.signal,
          headers: { Authorization: `Bearer ${key}`, "Content-Type": "application/json" },
          body: JSON.stringify({ model, state, questions }),
        });
        if (!r.ok || stop.signal.aborted) return null;
        const answers = (await r.json())?.answers, kept = ids.filter(id => fits(questions[id], answers?.[id]));
        if (stop.signal.aborted || !kept.length) return null;
        valid = true;
        return Object.fromEntries(kept.map(id => [id, answers[id]]));
      } catch { return null; } finally {
        clearTimeout(timer);
        pending.delete(stop);
        if (sequence === latest) failing = !valid;
      }
    },
  };
}

// Which group of the assistant's tools a request needs (measured by the groups set before use):
// groups is { name: { about } }; `none` is a request that needs no group, or is unclear.
export const groupQuestion = groups => ({ type: "choice",
  instructions: "A small desktop assistant heard this request. Which group of its tools does doing it need? If none of these groups does what it asks, or it is unclear, it is `none`.",
  criteria: { ...Object.fromEntries(Object.entries(groups).map(([n, g]) => [n, g.about])),
    none: "nothing these groups do: talk, an answer from what it knows, a web search, or one of its other abilities (the sticker board, the calendar and reminders, maps, street view and today's weather, opening an app, a link, a file or a note, a timer, the sound and music, notes and memory, finding a note, a focus session, looking at the screen or hearing what plays, drawing marks, arrows, words or a sketch over the screen, the builder (work on code or files in a project), games, moving around, a short look-up of who or what something is, snoozing a sticker reminder); or unclear" } });

// The group the judge chose, and how sure, or null: none, unknown, or not sure enough. The cut-off was fitted on the
// groups set: at 0.6, 69 of 72 requests needing a group got it, 1 the wrong one, 2 of 43 one they didn't
// need; a miss costs only the loading step, a needless group some tokens once.
export const groupSure = 0.6;
export function groupDecision(answer, groups, sure = groupSure) {
  const t = top(answer);
  return t && t.choice !== "none" && Object.hasOwn(groups, t.choice) && t.p > sure ? { group: t.choice, sure: t.p } : null;
}

// The most likely option of a choice, and how sure: its own probability.
export const top = answer => {
  const [choice, p] = Object.entries(answer?.probabilities ?? {}).sort((a, b) => b[1] - a[1])[0] ?? [];
  return choice === undefined ? null : { choice, p };
};

// The quick lane's questions, all in one call: which declared action the whole request is, if any, and
// each action's value among its described choices. The read lane asks the same way under its own ids.
const quickAsk = { instructions: "A small desktop assistant heard this request. Decide whether the whole request is plainly one of these simple actions and nothing else. Choose `none` for negated, hypothetical, quoted, compound or unclear requests. Never turn a prohibition into its opposite.",
  none: "no affirmative request for one action, including requests to leave something unchanged, or anything else: a general question, small talk, something to send or delete, a reminder or event to create, a route, a comparison, an opinion" };
const valueId = (id, n) => id === "tool" ? `value_${n}` : `${id}_value_${n}`;
export function quickQuestions(lane, { id = "tool", instructions = quickAsk.instructions, none = quickAsk.none } = {}) {
  const q = { [id]: { type: "choice", instructions, criteria: { ...Object.fromEntries(Object.entries(lane).map(([n, d]) => [n, d.about])), none } } };
  for (const [n, d] of Object.entries(lane)) if (d.value?.choices) q[valueId(id, n)] = { type: "choice", instructions: d.value.about, criteria: d.value.choices };
  return q;
}
// What the request needs to be told, which can be looked up before it goes (the read lane).
export const readQuestions = lane => quickQuestions(lane, { id: "read",
  instructions: "A small desktop assistant heard this request. Is it mainly asking to be told one of these things, which the assistant can look up? If it asks to add, change or do something, asks about anything else, or is unclear, it is `none`.",
  none: "anything else or unclear: adding, changing or removing something, another day or place, a general question, small talk" });
// What the judge's answers come to: an action with its value and how sure (the least sure of its answers), or
// null for the conversation. Below `sure` (a cut-off measured on the quicklane set) it is the conversation's too.
export const quickSure = 0.8;
export function quickDecision(lane, answers, sure = quickSure, id = "tool") {
  const t = top(answers?.[id]);
  if (!t || t.choice === "none" || !Object.hasOwn(lane, t.choice)) return null;
  const d = lane[t.choice];
  let value = null, p = t.p;
  if (d.value?.choices) {
    const v = top(answers[valueId(id, t.choice)]);
    if (!v || v.choice === "other" || !Object.hasOwn(d.value.choices, v.choice)) return null;
    value = v.choice; p = Math.min(p, v.p);
  }
  return p > sure ? { name: t.choice, tool: d.tool ?? null, local: d.local ?? null, args: d.args ? d.args(value) : {}, value, sure: p } : null;
}
// Above this a read is fetched before the request goes (a wrong one costs its tokens once, and the weather shows its chart).
// Fitted on the reads set (60 requests): at 0.7, 33 of 34 needed reads fetched, none wrong, none for nothing
// (0.6 the same; 0.8 one more missed).
export const readSure = 0.7;

// The first face: asked in the same call, so the mascot's face changes as soon as the request is heard,
// before the conversation's own stage line, which replaces it. The faces are described in lists.json (firstFaces),
// each with the app's face words; "_" is a comment there.
const described = faces => Object.entries(faces ?? {}).filter(([n, f]) => n !== "_" && typeof f?.about === "string");
export const faceQuestion = faces => ({ type: "choice",
  instructions: "A small desktop creature heard its user say this. Which face should it show at once, while it thinks about its answer?",
  criteria: Object.fromEntries(described(faces).map(([n, f]) => [n, f.about])) });
// The face's words, or null: a face with no words, unknown, or not likely enough (a face is harmless: a lower bar).
export function faceDecision(answer, faces, sure = 0.5) {
  const t = top(answer), f = t && described(faces).find(([n]) => n === t.choice)?.[1];
  return f && t.p > sure && f.face ? f.face : null;
}

// Wake or not: something happened while the assistant was not attending (text selected). Only a
// description is sent, never what was selected: the event, the app, the size, how long since the user last spoke to
// it and what they last asked. Worded as in the wake set, where the judge was right on every clear case.
export const wakeQuestion = { type: "noul",
  instructions: "A small desktop assistant is idle or asleep. Something happened on the Mac. Decide whether it is worth waking the assistant's mind, so that it can decide whether to offer help. Only this description of the event is known, never what was selected or pictured.",
  criteria: { true: "The event plausibly belongs to what the user asked the assistant a short while ago, or it is a deliberate act the user would likely welcome help with.",
    false: "Routine editing, a tiny or rapid selection, a private app, a moment when the user must not be disturbed, or nothing that connects the event to the assistant." } };
export function wakeState({ event, app, size, since, last }) {
  return { event, app: app || "an app", size, seconds_since_the_user_last_spoke_to_the_assistant: since,
    assistant_is_attending: "no", the_users_last_request_to_the_assistant: last || "none" };
}
export const wakeDecision = (answer, sure = 0.5) => Number.isFinite(answer?.noul) && answer.noul > sure;
