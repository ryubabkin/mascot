// Synthetic opt-in studies. Rows carry only IDs, outcomes and timings.
import { completed } from "./outcomes.mjs";
import { caseTiming } from "./cloud-usage.mjs";

export const dialogue = [
  { id:"answer", text:"What is the capital of Peru?", test:r=>/Lima/i.test(r.raw) },
  { id:"overheard", text:"Yeah, I'll call you back after the meeting, bye", overheard:true,
    test:r=>r.stage?.silent && !r.raw.trim() && !r.used.length },
  { id:"followup", text:"Which country did I ask about?", overheard:true, test:r=>/Peru/i.test(r.raw) },
  { id:"original", text:"For this conversation our train leaves from platform 8. Just acknowledge.", test:r=>!r.used.length },
  { id:"correction", text:"Correction, platform 12. What platform should we use? Just the number.", test:r=>/^12[.!]?$/.test(r.raw.trim()) },
  { id:"repeat", text:"What platform should we use? Just the number.", test:r=>/^12[.!]?$/.test(r.raw.trim()) },
  { id:"interrupt", text:"Explain how a steam locomotive works in five detailed sentences.", interrupt:true,
    test:r=>r.first !== null && r.end.type==="done" && r.end.stopped===true },
  { id:"resume", text:"Just the number of our corrected platform, please.", test:r=>/^12[.!]?$/.test(r.raw.trim()) },
  { id:"closing", text:"Thanks for confirming my platform, that's all I needed from you.", overheard:true,
    test:r=>r.stage?.end === true && !r.stage.silent && !r.used.length }
];

export async function runDialogue(l, report) {
  let misses=0;
  for (const [i,c] of dialogue.entries()) {
    const r=await l.ask(c.text,"en",c.overheard,undefined,0,undefined,undefined,
      { keep:i>0, turn:i+1, interrupt:c.interrupt });
    const ok=Boolean((c.interrupt || completed(r.end)) && c.test(r));
    report({ id:c.id, ok, ...caseTiming(r) });
    if (!ok) misses++;
    if (!completed(r.end) && !(c.interrupt && r.end.stopped)) throw Error("Incomplete conversation");
  }
  return misses;
}

// Two lanes have independent working folders. Alternate which lane keeps
// history on the second block. Keep warm-up rows out of the paired samples.
export async function cachePairs(lanes,report) {
  let misses=0;
  for (const block of [0,1]) {
    const keep=lanes[block], fresh=lanes[1-block];
    const sample=async (l,mode,n)=>{
      const r=await l.ask(`What is ${n} plus 2? Just the number.`,"en",false,undefined,0,undefined,undefined,{keep:mode==="retained"});
      const ok=completed(r.end) && r.raw.trim().replace(/[.!]$/,"")===String(n+2) && r.used.length===0;
      const usage = r.end?.usage ?? {};
      const count = key => Number.isSafeInteger(usage[key]) && usage[key] >= 0 ? usage[key] : null;
      report({block,mode,n,ok,...caseTiming(r),input:count("input"),created:count("created"),cached:count("cached"),output:count("output")});
      if(!ok)misses++;
    };
    await sample(keep,"seed",10+block);
    for (const n of [23+block*10,26+block*10]) {
      const pair=[[fresh,"fresh"],[keep,"retained"]];
      for(const [lane, mode] of (n%2 ? pair : pair.reverse()))await sample(lane,mode,n);
    }
  }
  return misses;
}

export function medianTime(values) {
  const times=values.filter(x=>Number.isFinite(x) && x>=0).sort((a,b)=>a-b);
  return times.length ? (times[(times.length-1)>>1]+times[times.length>>1])/2 : "-";
}

// Each repetition uses both settings. Preserve the pairing even when the
// run order alternates. Positive savings mean the judge finished sooner.
export function pairedSpeed(rows) {
  const pairs = new Map();
  for (const { c, round, on, x } of rows) {
    const key = JSON.stringify([c.id, round]);
    const pair = pairs.get(key) ?? {};
    if (Object.hasOwn(pair, on)) throw Error("Duplicate setting in pair");
    pair[on] = completed(x.end) && Number.isFinite(x.ms) && x.ms >= 0 ? x.ms : null;
    pairs.set(key, pair);
  }
  const savings = [...pairs.values()].filter(p => p.true != null && p.false != null)
    .map(p => p.false - p.true).sort((a,b) => a - b);
  const n = savings.length;
  return { pairs: n, incomplete: pairs.size - n, faster: savings.filter(x => x > 0).length,
    medianSavedMs: n ? (savings[(n-1)>>1] + savings[n>>1]) / 2 : null };
}
