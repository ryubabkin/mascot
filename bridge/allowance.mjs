// The one daily allowance for what it does by itself: its looks around,
// lookups of what the user follows (on the web and through a connector), counts for the briefing, and the scenes and
// things to wear it draws unasked. The size is the user's setting ("Tokens a day for what it does by itself").
//
// Spread over the day: the allowance is released evenly over the minutes outside quiet hours. At any moment it may
// have spent the share of those minutes up to an hour from now (so an hour's share to begin with); a share not used
// stays for later. Nothing is released deep in quiet hours, so a night of looks can't eat the morning's share. So a busy morning can't use up the evening. `ahead` spends from what is left of the whole day (for what
// can't wait). What was spent, by part and by hour, is kept in one small file in the app's folder, for today only.
import { storage } from "./storage.mjs";
import { readFileSync, writeFileSync, mkdirSync } from "node:fs";
import { join } from "node:path";

const dayOf = d => d.toLocaleDateString("sv-SE");
// What a call counts against the day: a re-read from the cache at its real weight, about a tenth;
// the rest in full.
export const weigh = u => (u?.input_tokens ?? 0) + (u?.cache_creation_input_tokens ?? 0) + Math.round((u?.cache_read_input_tokens ?? 0) / 10) + (u?.output_tokens ?? 0);

// Whether a local hour is in quiet hours, as the app has it (Unasked.swift, inQuietHours): from == to is none.
export function quietHour(hour, from, to) {
  if (from === to) return false;
  return from < to ? hour >= from && hour < to : hour >= from || hour < to;
}

// The share of `daily` released by `now`: minutes of today outside quiet hours up to an hour from now, over all of
// today's such minutes. A day that is all quiet hours releases it all at once.
export function released(daily, now, from, to) {
  let all = 0, passed = 0;
  const minute = now.getHours() * 60 + now.getMinutes();
  for (let m = 0; m < 1440; m++) if (!quietHour(Math.floor(m / 60), from, to)) { all++; if (m <= minute + 60) passed++; }
  if (!all) return daily;
  return Math.round(daily * passed / all);
}

export function createAllowance({ folder, daily = 1000000, quietFrom = 22, quietTo = 7, now = () => new Date(), log = () => {}, spent: told = () => {} }) {
  const file = storage(folder, "looks-today.json");
  let size = daily, from = quietFrom, to = quietTo;

  const read = () => {
    try {
      const c = JSON.parse(readFileSync(file, "utf8"));
      if (c.day === dayOf(now()) && Number.isFinite(c.tokens)) return { day: c.day, tokens: c.tokens, parts: c.parts ?? {}, hours: c.hours ?? {} };
    } catch { /* none yet today */ }
    return { day: dayOf(now()), tokens: 0, parts: {}, hours: {} };
  };
  const spentToday = () => read().tokens;

  return {
    // The user's setting and quiet hours, from the app.
    set({ tokens, quietFrom, quietTo }) {
      if (Number.isFinite(tokens) && tokens >= 0) size = Math.round(tokens);
      if (Number.isInteger(quietFrom) && quietFrom >= 0 && quietFrom < 24) from = quietFrom;
      if (Number.isInteger(quietTo) && quietTo >= 0 && quietTo < 24) to = quietTo;
    },
    get daily() { return size; },
    spentToday,
    // What may be spent now (the day's share so far), and what is left of the whole day.
    left: () => Math.min(size, released(size, now(), from, to)) - spentToday(),
    dayLeft: () => size - spentToday(),
    may(ahead = false) { return (ahead ? this.dayLeft() : this.left()) > 0; },
    // Spends a call's usage (or a number of tokens) for a part ("look", "lookup", "connector", "count",
    // "scene", "worn"); returns the tokens counted.
    spend(part, usage) {
      const n = typeof usage === "number" ? Math.max(0, Math.round(usage)) : weigh(usage);
      if (!n) return 0;
      const c = read(), hour = String(now().getHours()).padStart(2, "0");
      c.tokens += n; c.parts[part] = (c.parts[part] ?? 0) + n; c.hours[hour] = (c.hours[hour] ?? 0) + n;
      try { mkdirSync(folder, { recursive: true }); writeFileSync(file, JSON.stringify(c), { mode: 0o600 }); }
      catch (e) { log(`allowance: ${e.message}`); }
      try { told({ part, tokens: n }); } catch { /* the app is gone */ }
      return n;
    },
  };
}
