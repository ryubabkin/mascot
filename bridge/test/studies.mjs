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
  { id:"resume", text:"Just the number of our corrected platform, please.", test:r=>/^12[.!]?$/.test(r.raw.trim()) }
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
