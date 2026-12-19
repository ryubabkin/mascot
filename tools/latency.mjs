// Local diagnostic. Only numeric timings and counts leave the parser.
import { createReadStream } from "node:fs";
import { createInterface } from "node:readline";
import { homedir } from "node:os";
import { join } from "node:path";
import assert from "node:assert/strict";

function day(time) {
  const d = new Date(time);
  return [d.getFullYear(), d.getMonth() + 1, d.getDate()].map(n => String(n).padStart(2, "0")).join("-");
}
const timing = n => Number.isFinite(n) && n >= 0;

async function report(lines, date) {
  const rows = [], playback = { en: [], uk: [] };
  const diagnostics = { contact: {}, travel: { left: 0, right: 0, wrong: 0 },
    voice: { match: 0, mismatch: 0, unavailable: 0, unverified: 0 },
    briefing: [], boundaries: [], delivery: { interrupted: 0, spoken: 0, acknowledged: 0 } };
  const number = n => timing(n) ? n : 0;
  const holds = n => Number.isInteger(n) && n >= 0 && n <= 7;
  let current;
  for await (const line of lines) {
    let e;
    try { e = JSON.parse(line); } catch { continue; }
    if (!e || typeof e.time !== "string") continue;
    // These events can precede a conversation, or follow its last turn.
    if (["contact","travel","voice route","briefing topic","attention boundary","delivery"].includes(e.event)) {
      if (day(e.time) !== date) continue;
      if (e.event === "contact" && ["pencil","erase","writing","sticker"].includes(e.kind)) {
        const c = diagnostics.contact[e.kind] ??= { samples: 0, misses: 0, worstPoints: 0, poseChanges: 0 };
        c.samples += number(e.samples);
        c.misses += number(e.misses);
        c.worstPoints = Math.max(c.worstPoints, number(e.gap_pt));
        c.poseChanges += number(e.pose_changes);
      } else if (e.event === "travel" && ["left","right"].includes(e.kind)) {
        diagnostics.travel[e.kind]++;
        if (!e.ok) diagnostics.travel.wrong++;
      } else if (e.event === "voice route" && ["en","uk"].includes(e.kind)) {
        if (["match","mismatch","unavailable","unverified"].includes(e.outcome)) diagnostics.voice[e.outcome]++;
        if (timing(e.ms)) playback[e.kind].push(e.ms);
      } else if (e.event === "briefing topic" &&
                 ["planned","opening","started","skipped","interrupted","spoken","acknowledged","expired"].includes(e.outcome)) {
        diagnostics.briefing.push({ slot: number(e.slot), total: number(e.total), stage: e.outcome });
      } else if (e.event === "attention boundary" && holds(e.holds)) {
        diagnostics.boundaries.push({ sleep: !!(e.holds & 1), call: !!(e.holds & 2),
          sharing: !!(e.holds & 4), pending: number(e.pending) });
      } else if (e.event === "delivery" && ["interrupted","spoken","acknowledged"].includes(e.kind)) {
        diagnostics.delivery[e.kind]++;
      }
      continue;
    }
    if (e.event === "request") {
      current = Number.isSafeInteger(e.turn) && day(e.time) === date ? { turn: e.turn } : null;
      if (current) {
        if (timing(e.voice_to_request_ms)) current.voice_to_request_ms = e.voice_to_request_ms;
        rows.push(current);
      }
      continue;
    }
    if (!current || e.turn !== current.turn) continue;
    if (e.event === "latency" && ["delta","tool","phrase","buffer","playback"].includes(e.kind) && timing(e.ms)) {
      current[e.kind] ??= e.ms;
    } else if (e.event === "compacted") {
      current.compacted = true;
      if (timing(e.compact_ms)) current.compact_ms = e.compact_ms;
    } else if (e.event === "done" || e.event === "quick") {
      for (const k of ["first_ms","sdk_text_ms","visible_ms","waited","judge_ms","prefetch_ms"])
        if (timing(e[k])) current[k] = e[k];
    }
  }
  const paired = rows.filter(r => timing(r.phrase) && r.playback >= r.phrase);
  const phases = {};
  function measure(name, values) {
    const v = values.filter(timing).sort((a,b) => a-b), n = v.length;
    if (n) phases[name] = { n, median: (v[(n-1)>>1] + v[n>>1])/2, max: v[n-1] };
  }
  for (const k of ["waited","judge_ms","prefetch_ms","sdk_text_ms","visible_ms","first_ms","delta","tool","phrase","compact_ms"])
    measure(k, rows.map(r => r[k]));
  measure("stage_filter", rows.map(r => r.visible_ms - r.sdk_text_ms));
  // All three timestamps use the same monotonic clock. Old logs have no
  // delta or timed tool. Never infer a delay from an untagged tool event.
  const spoken = paired.filter(r => r.delta <= r.phrase);
  const before = spoken.filter(r => r.tool < r.delta);
  measure("delta_to_phrase", spoken.map(r => r.phrase - r.delta));
  measure("tool_to_delta", before.map(r => r.delta - r.tool));
  const voice = paired.filter(r => timing(r.voice_to_request_ms));
  measure("voice_to_request", voice.map(r => r.voice_to_request_ms));
  measure("voice_to_playback", voice.map(r => r.voice_to_request_ms + r.playback));
  measure("playback", paired.map(r => r.playback));
  measure("phrase_to_playback", paired.map(r => r.playback - r.phrase));
  const buffered = paired.filter(r => r.phrase <= r.buffer && r.buffer <= r.playback);
  measure("phrase_to_buffer", buffered.map(r => r.buffer - r.phrase));
  measure("buffer_to_playback", buffered.map(r => r.playback - r.buffer));
  measure("queue_to_playback_en", playback.en);
  measure("queue_to_playback_uk", playback.uk);
  return { date, diagnostics, requests: rows.length, paired: paired.length,
    beforeSpeech: { measured: spoken.length, earlierTool: before.length,
      slowWithEarlierTool: before.filter(r => r.playback >= 6000).length },
    noPlayback: rows.filter(r => !timing(r.playback)).length,
    unpairedPlayback: rows.filter(r => timing(r.playback)).length - paired.length, phases,
    slow: paired.filter(r => r.playback >= 6000).map(r => ({ ...r, afterPhrase: r.playback-r.phrase })) };
}

if (process.argv[2] === "--selftest") {
  const time = "2026-12-18T12:00:00";
  const data = [
    { event:"request", turn:1 }, { event:"latency", turn:1, kind:"playback", ms:8000 },
    { event:"request", turn:2 }, { event:"latency", turn:1, kind:"phrase", ms:25 },
    { event:"latency", turn:1, kind:"playback", ms:140 },
    { event:"request", turn:1, voice_to_request_ms:1300 }, { event:"latency", turn:1, kind:"phrase", ms:6000 },
    { event:"tool", ms:100 }, { event:"latency", turn:1, kind:"tool", ms:1050 },
    { event:"latency", turn:1, kind:"tool", ms:2040 }, { event:"latency", turn:1, kind:"delta", ms:5700 },
    { event:"latency", turn:1, kind:"phrase", ms:6200 }, { event:"latency", turn:1, kind:"buffer", ms:6600 },
    { event:"compacted", turn:1, compact_ms:4500 }, { event:"done", turn:1, sdk_text_ms:5200, visible_ms:5300 },
    { event:"latency", turn:1, kind:"playback", ms:6700 },
  ];
  const r = await report(["bad", ...data.map(e => JSON.stringify({ time, ...e, text:"secret" }))], day(time));
  assert.deepEqual(r.phases.voice_to_playback, { n:1, median:8000, max:8000 });
  assert.equal(r.phases.voice_to_request.median,1300);
  const typed = await report(data.map(e => JSON.stringify({ ...e, time, voice_to_request_ms:"1300" })), day(time));
  assert.equal(typed.phases.voice_to_playback,undefined);
  assert.deepEqual([r.requests,r.paired,r.noPlayback,r.unpairedPlayback],[3,1,1,1]);
  assert.deepEqual([r.phases.stage_filter.median,r.phases.phrase_to_buffer.max,r.phases.buffer_to_playback.max],[100,600,100]);
  assert.ok(r.slow.length === 1 && r.slow[0].compacted && r.slow[0].afterPhrase === 700);
  assert.deepEqual([r.phases.delta_to_phrase.max,r.phases.tool_to_delta.median],[300,4650]);
  assert.deepEqual(r.beforeSpeech,{ measured:1, earlierTool:1, slowWithEarlierTool:1 });
  const after = await report(data.map(e => JSON.stringify({ time, ...e, ...(e.kind === "tool" ? { ms:5800 } : {}) })), day(time));
  assert.equal(after.beforeSpeech.earlierTool,0);
  assert.equal(after.phases.tool_to_delta,undefined);
  assert.ok(!JSON.stringify(r).includes("secret"));
  const sample = await report([
    {event:"contact", kind:"pencil", samples:3, misses:1, gap_pt:5},
    {event:"travel", kind:"left", ok:false},
    {event:"voice route", kind:"uk", outcome:"match", ms:250},
    {event:"briefing topic", slot:2, total:4, outcome:"interrupted"},
    {event:"attention boundary", holds:6, pending:1},
    {event:"delivery", kind:"spoken"},
    {event:"contact", kind:"secret"}, {event:"briefing topic", outcome:"secret"},
    {event:"travel", kind:"right", ok:false, time:"2024-01-01"}
  ].map(e => JSON.stringify({ time, detail:"secret", ...e })), day(time));
  const d = sample.diagnostics;
  assert.deepEqual([d.contact.pencil.worstPoints, d.travel.wrong, d.voice.match, sample.phases.queue_to_playback_uk.median], [5,1,1,250]);
  assert.deepEqual(d.briefing, [{slot:2, total:4, stage:"interrupted"}]);
  assert.deepEqual(d.boundaries, [{sleep:false, call:true, sharing:true, pending:1}]);
  assert.equal(d.delivery.spoken, 1);
  assert.ok(!JSON.stringify(sample).includes("secret"));
  console.log("PASS paired timing, overlapping requests, restart and privacy");
} else {
  const date = process.argv[2] ?? day(Date.now());
  if (!/^\d{4}-\d\d-\d\d$/.test(date)) throw Error("Expected YYYY-MM-DD");
  const input = createReadStream(process.argv[3] ?? join(homedir(), "Library/Logs/Buddy-usage.jsonl"));
  console.log(JSON.stringify(await report(createInterface({ input }), date), null, 2));
}
