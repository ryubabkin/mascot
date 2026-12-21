import "./isolate.mjs";
import assert from "node:assert/strict";
import {pair, preview, fingerprint} from "../research.mjs";
import {createMacTools, alwaysAsk, preApproved} from "../mac-tools.mjs";
import {tmpdir} from "node:os";
const a={goal:"Compare",first:"Capacity?",second:"Licence?",leftSources:"A p1: 20",rightSources:"B p2: 10"};
const shown=preview(a);
assert.ok(shown.includes(a.first)&&shown.includes(a.second)&&shown.includes("double"));
assert.notEqual(fingerprint(a),fingerprint({...a,first:a.second}));
assert.ok(alwaysAsk.has("mcp__mac__research_pair")&&!preApproved.includes("mcp__mac__research_pair"));
const tools=createMacTools({vault:tmpdir(),askApp:async()=>"",showCard:()=>{}}).instance._registeredTools;
assert.ok((await tools.research_pair.handler(a)).isError);
let live=0, peak=0;
const seen=[];
async function* query({prompt,options}) {
  seen.push({prompt,options});
  live++; peak=Math.max(peak,live);
  await new Promise(resolve=>setTimeout(resolve,15));
  live--;
  yield {type:"result",subtype:"success",result:JSON.parse(prompt).sources,usage:{input_tokens:30,output_tokens:10}};
}
const opts={query,env:{},signal:new AbortController().signal,progress:()=>{},constrained:()=>false};
const report=await pair(opts).run(a);
assert.equal(peak,2); assert.equal(seen.length,2);
assert.ok(seen[0].prompt.includes("A p1")&&!seen[0].prompt.includes("B p2"));
assert.ok(seen[1].prompt.includes("B p2")&&!seen[1].prompt.includes("A p1"));
assert.ok(seen.every(({options:o})=>o.tools.length===0&&o.maxTurns===1&&!o.persistSession));
assert.ok(report.includes("A p1")&&report.includes("B p2")&&report.includes('"reportedWorkerTokens":80'));
peak=0;
await pair({...opts,constrained:()=>true}).run(a);assert.equal(peak,1);
const cancel=pair(opts), pending=cancel.run(a);
cancel.stop(0);
const partial=await pending;
assert.ok(partial.includes("cancelled")&&partial.includes("B p2")&&!partial.includes("A p1"));
await assert.rejects(()=>pair(opts).run({...a,second:a.first}));
const slow=await pair({...opts,timeout:2}).run(a);
assert.ok(slow.includes("time limit")&&slow.includes('"incompleteUsage":true'));
console.log("PASS review, isolation, two lanes, capacity, cancellation, timeout, usage and conflict evidence");

// Exercise the actual bridge gate with a simulated SDK. No live tools or profile.
const {createBridge} = await import("../bridge.mjs");
const {mkdtempSync, rmSync} = await import("node:fs");
const dir=mkdtempSync(tmpdir()+"/pair-");
let main, bridge, grant=false, cards=[], count=0;
const fake=({options,prompt})=>{
  if(typeof prompt==="string"){count++;return query({options,prompt});}
  main=options;
  return {async *[Symbol.asyncIterator](){await new Promise(()=>{});},close(){},async interrupt(){},async mcpServerStatus(){return [];}};
};
try {
  bridge=createBridge(m=>{
    if(m.type==="permission"){
      cards.push(m);
      setTimeout(()=>bridge({type:"permission",id:m.id,allow:grant}),0);
    }
  },{query:fake,workdir:dir,vault:dir,userFolder:dir,stateFile:dir+"/state",instructions:"test",connectorChecks:[]});
  await bridge({type:"user",turn:1,text:"Compare two sources."});
  for(let n=0;!main&&n<60;n++)await new Promise(r=>setTimeout(r,20));
  const call = args=>main.mcpServers.mac.instance._registeredTools.research_pair.handler(args,{});
  const permit = ()=>main.canUseTool("mcp__mac__research_pair",a,{signal:new AbortController().signal});
  assert.equal((await permit()).behavior,"deny");
  assert.ok((await call(a)).isError);
  grant=true;
  assert.equal((await permit()).behavior,"allow");
  assert.ok(cards.at(-1).detail.includes("double")&&!cards.at(-1).sessionRule);
  assert.ok((await call({...a,first:"Different?"})).isError);
  assert.equal(count,0);
  assert.equal((await permit()).behavior,"allow");
  const completed=await call(a);
  assert.ok(!completed.isError,completed.content[0].text);
  assert.equal(count,2);
  assert.ok((await call(a)).isError);
  console.log("PASS one approval, exact pair, no replay");
} finally {
  await bridge?.({type:"stop"});
  rmSync(dir,{recursive:true,force:true});
}
