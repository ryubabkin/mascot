import "./isolate.mjs";
import assert from "node:assert/strict";
import { randomUUID } from "node:crypto";
import { realpathSync, readFileSync } from "node:fs";
import { join } from "node:path";
import { receipts } from "../board-receipts.mjs";
import { perform } from "../board-action.mjs";

const root=join(realpathSync(process.env.CA_USER_FOLDER),randomUUID());
let edits=0;
const commit=()=>{ edits++; return "Private target"; };
for (const [reply,physical] of [
  [()=>{throw Error("lost before contact");},"unknown"],
  [()=>({physicalCompleted:false,text:"Stopped during motion"}),"incomplete"],
  [()=>({physicalCompleted:true}),"completed"]
]) {
  const before=edits;
  const result=await perform(root,commit,reply);
  const {id}=result.structuredContent;
  const check=value=>assert.deepEqual(value,{operation:"completed",physical});
  check(receipts(root).outcome(id));
  assert.deepEqual(result.structuredContent,{id,operation:"completed",physical});
  assert.throws(()=>check({operation:"completed",physical:physical==="completed"?"unknown":"completed"}));
  assert.equal(edits,before+1);
  assert.equal(readFileSync(join(root,id)).length,1);
}
const id=randomUUID();
receipts(root).reserve(id);
let questions=0;
for (const answer of [undefined,"completed"]) {
  await assert.rejects(perform(root,commit,()=>{},()=>{ questions++; return answer; }),/verification/);
}
assert.equal(questions,2);
assert.equal(edits,3);
assert.deepEqual(receipts(root).outcome(id),{operation:"completed",physical:"unknown"});
await assert.rejects(perform(root,()=>{throw Error("validation");},()=>assert.fail()),/validation/);
assert.equal(receipts(root).state(receipts(root).ids()[0]),"not_applied");
console.log("PASS separate edit and motion outcomes across restart");
