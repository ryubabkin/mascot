// A private, single-host directory. The filename is a host-generated UUID,
// the entire file is a status. Never persist the target or the request.
import { closeSync, constants, fstatSync, fsyncSync, lstatSync, mkdirSync,
  openSync, readFileSync, readdirSync, realpathSync, unlinkSync, writeSync } from "node:fs";
import { join } from "node:path";

const token=/^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$/;
const states=new Map([["?","unknown"],["Y","completed"],["F","completed"],["I","completed"],["N","not_applied"]]);

export function receipts(root) {
  mkdirSync(root,{mode:0o700,recursive:true});
  const dir=lstatSync(root);
  function validate() {
    const now=lstatSync(root);
    if (!now.isDirectory() || now.uid!==process.getuid() || (now.mode&0o077) ||
        now.ino!==dir.ino || now.dev!==dir.dev || realpathSync.native(root)!==root)
      throw Error("Unsafe recovery directory");
  }
  validate();
  function file(id) {
    if (typeof id!=="string" || !token.test(id)) throw Error("Opaque request ID required");
    validate();
    return join(root,id);
  }
  function inspect(id,work) {
    const fd=openSync(file(id),constants.O_RDWR|constants.O_NOFOLLOW|constants.O_NONBLOCK);
    try {
      const info=fstatSync(fd);
      if (!info.isFile() || info.uid!==process.getuid() || info.nlink!==1 || (info.mode&0o077) || info.size>1)
        throw Error("Unsafe recovery record");
      const mark=readFileSync(fd,"utf8");
      return work(fd,states.get(mark)??"unknown",mark);
    } finally { closeSync(fd); }
  }
  function reserve(id) {
    const path=file(id);
    let fd;
    try { fd=openSync(path,"wx",0o600); }
    catch (error) { if (error.code==="EEXIST") return false; throw error; }
    try {
      if (writeSync(fd,"?")!==1) throw Error("Receipt not recorded");
      fsyncSync(fd);
    } finally { closeSync(fd); }
    const parent=openSync(root,constants.O_RDONLY|constants.O_DIRECTORY|constants.O_NOFOLLOW);
    try { fsyncSync(parent); } finally { closeSync(parent); }
    return true;
  }
  const state=id=>inspect(id,(_,value)=>value);
  function finish(id,status) {
    const mark=status==="completed"?"Y":status==="not_applied"?"N":null;
    if (!mark) throw Error("Unconfirmed outcome");
    return inspect(id,(fd,old)=>{
      if (old!=="unknown") return old===status;
      if (writeSync(fd,mark,0)!==1) throw Error("Receipt not confirmed");
      fsyncSync(fd);
      return true;
    });
  }
  // Startup only, before admitting writes. Verification must be read-only
  // under the current grants. Asking never authorises a replay.
  async function recover({verify,ask}) {
    validate();
    for (const id of readdirSync(root)) {
      if (!token.test(id) || state(id)!=="unknown") continue;
      let check;
      try { check=await verify(id); } catch { /* offline or access revoked */ }
      if (check?.id===id && ["completed","not_applied"].includes(check.status)) {
        finish(id,check.status);
      } else if (state(id)==="unknown") {
        await ask(Object.freeze({id,status:"unknown"}));
      }
    }
  }
  function motion(id,status) {
    if (!["completed","incomplete"].includes(status)) throw Error("Invalid motion");
    return inspect(id,(fd,_,mark)=>{
      if (mark!=="Y") throw Error("No committed operation awaiting motion");
      if (writeSync(fd,status==="completed"?"F":"I",0)!==1) throw Error("Motion not recorded");
      fsyncSync(fd);
    });
  }
  const outcome=id=>inspect(id,(_,operation,mark)=>({operation,
    physical:mark==="F"?"completed":mark==="I"?"incomplete":"unknown"}));
  function ids() { validate(); return readdirSync(root).filter(id=>token.test(id)); }
  function retire(id) {
    if (state(id)==="unknown") throw Error("Unverified operation");
    unlinkSync(file(id));
  }
  return Object.freeze({reserve,state,finish,recover,ids,retire,motion,outcome});
}
