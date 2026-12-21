import "./isolate.mjs";
import assert from "node:assert/strict";
import {createBridge} from "../bridge.mjs";
import {mkdtempSync, rmSync} from "node:fs";
import {tmpdir} from "node:os";
import {join} from "node:path";

const imitation = '<stage scene="idle"/>\n<invoke name="mcp__mac__look_up"><parameter name="topic">Never replay this</parameter></invoke>';
for (const mode of ["recover", "twice", "started", "ordinary"]) {
  const dir = mkdtempSync(join(tmpdir(),"repair-"));
  const events = [], requests = [];
  const query = ({prompt}) => ({
    async *[Symbol.asyncIterator]() {
      for await (const request of prompt) {
        requests.push(request.message.content);
        assert.ok(requests.length <= 2);
        if (mode === "started") yield {type:"stream_event",event:{type:"content_block_start",content_block:{type:"tool_use"}}};
        const text = mode === "ordinary" ? "A < B" : requests.length === 2 && mode === "recover" ? "Recovered." : imitation;
        for (const ch of text) yield {type:"stream_event",event:{delta:{type:"text_delta",text:ch}}};
        yield {type:"stream_event",event:{type:"content_block_stop"}};
        yield {type:"result",subtype:"success",usage:{input_tokens:10,output_tokens:8},total_cost_usd:requests.length};
      }
    },
    close(){},async interrupt(){},async mcpServerStatus(){return [];},async getContextUsage(){return {};}
  });
  const bridge=createBridge(m=>events.push(m),{query,workdir:dir,vault:dir,userFolder:dir,stateFile:dir+"/state",instructions:"test",connectorChecks:[]});
  try {
    await bridge({type:"user",turn:1,text:"Who is Bruce Lee?"});
    for(let n=0;n<100&&!events.some(e=>e.type==="done");n++) await new Promise(r=>setTimeout(r,10));
    const done=events.find(e=>e.type==="done");
    assert.equal(requests.length,["started","ordinary"].includes(mode)?1:2,mode);
    assert.ok(!JSON.stringify(requests[1]??"").includes("Never replay"));
    assert.equal(events.filter(e=>e.type==="delta").map(e=>e.text).join("").trim(),mode==="ordinary"?"A < B":mode==="recover"?"Recovered.":"");
    assert.ok(!events.some(e=>["app_tool","permission"].includes(e.type)));
    assert.equal(done.ok,mode!=="twice");
    assert.equal(done.usage.input,10*requests.length);
    console.log("PASS",mode);
  } finally { await bridge({type:"new"}); rmSync(dir,{recursive:true,force:true}); }
}
