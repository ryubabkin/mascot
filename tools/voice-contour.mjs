// Developer check for synthetic Ukrainian speech. PCM lives only in this process.
// Measures pitch trends, not pronunciation or whether a question sounds natural.
import assert from "node:assert/strict";
import { spawn } from "node:child_process";
import { createInterface } from "node:readline";

function pitch(samples, rate) {
  const mean = samples.reduce((a,b)=>a+b,0) / samples.length;
  const x = samples.map(s=>s-mean);
  const energy = x.reduce((a,b)=>a+b*b,0);
  if (energy < .04) return 0;
  let best = .38 * energy, peak = 0, last = 0, prior = 0;
  for (let lag = Math.floor(rate/450)-1; lag <= Math.ceil(rate/115)+1; lag++) {
    let sum = 0;
    for (let i=lag;i<x.length;i++) sum += x[i]*x[i-lag];
    if (last > prior && last >= sum && last > best) { best = last; peak = lag-1; }
    prior = last; last = sum;
  }
  return peak ? rate / peak : 0;
}

function trend(samples, rate) {
  const size = Math.round(rate*.04), voiced = [];
  const end = samples.length - samples.length%size;
  for (let i=Math.max(0,end-16*size); i<end; i+=size) {
    const hz = pitch(samples.slice(i,i+size),rate);
    if (hz) voiced.push(hz);
  }
  if (voiced.length < 6) return null;
  const median = pair => pair.sort((a,b)=>a-b).slice(pair.length/2-1,pair.length/2+1).reduce((a,b)=>a+b)/2;
  return +(median(voiced.slice(-2))/median(voiced.slice(0,4))).toFixed(2);
}

if (process.argv[2] === "--selftest") {
  const tone = hz => Float64Array.from({length:8000},(_,i)=>.5*Math.sin(2*Math.PI*hz*i/16000));
  const pair = (a,b) => trend(Float64Array.from([...tone(a),...tone(b)]),16000);
  assert.equal(pair(0,0),null);
  assert(pair(200,300)>1.4 && pair(300,200)<.75 && pair(200,200)===1);
} else if (process.argv[2] === "--local") {
  const speech = spawn(process.execPath, ["speak.mjs"], {cwd:new URL("../tts/",import.meta.url),stdio:["pipe","pipe","inherit"]});
  const lines = createInterface({input:speech.stdout})[Symbol.asyncIterator]();
  const prompts = ["Ти вже готовий.", "Ти вже готовий?", "Тобі показати малюнок?",
    "Коли починається зустріч?", "Відкрити YouTube на Android?", "Компанія Anthropic випустила нову модель Claude Opus."];
  try {
    let id = 0;
    for (let run=1;run<=2;run++) for (const text of prompts) {
      speech.stdin.write(JSON.stringify({id:++id,text,voice:"F1",engine:"supertonic",speed:1})+"\n");
      let r;
      do { r=JSON.parse((await lines.next()).value); } while (r.id !== id);
      assert(r.audio && r.engine==="supertonic",r.error);
      const wav=Buffer.from(r.audio,"base64"), rate=wav.readUInt32LE(24);
      assert(wav.toString("ascii",36,40)==="data" && rate>=8000 && wav.length>44);
      const pcm=Float64Array.from({length:(wav.length-44)/2},(_,i)=>wav.readInt16LE(44+2*i)/32768);
      assert(pcm.some(x=>Math.abs(x)>.01),"silent output");
      console.log({run,text,seconds:+(pcm.length/rate).toFixed(2),endRatio:trend(pcm,rate)});
    }
  } finally { speech.stdin.end(); speech.kill(); }
} else throw Error("Choose --selftest or --local");
