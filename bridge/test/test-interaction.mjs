// A test-only sorting tray with a sliding divider. No host tool, character
// name, screen coordinate or animation sequence is registered for the tray.
import "./isolate.mjs";
import assert from "node:assert/strict";
import { createPlayer } from "../player.mjs";

const player=createPlayer();
const script=`scene={seconds:2,about:"Test divider",draw(t,k,d,creature){
  const step=Math.round(t*15);
  const progress=Math.max(0,Math.min(1,(step-5-Math.max(0,Math.min(4,step-11)))/12));
  const delta=given.dir*progress;
  const approach=step<5?(step-5)/5:step>21?(21-step)/5:0;
  const p=creature({sway:delta+given.dir*approach,holdRight:2,rightArm:3,look:[given.dir,0]});
  const grip=p.right||p.mouth;
  if (!grip) throw Error("grip unavailable");
  const x=given.start+delta+(given.slip && step===9?1:0);
  const y=given.height+(given.drop && step===17?1:0);
  d.px(x-.25,y-.25,.5,.5,"#11aa33");
  d.px(grip.x,grip.y,.1,.1,"#ff11dd");
  if(step>=5 && step<=21 && given.check) d.contact([grip.x,grip.y],[x,y]);
}};`
const marker=(frame,color)=>frame.find(shape=>shape[5]===color);
for(const id of ["octopus","alpaca"]) {
  await assert.rejects(player.filmOf(id,script.replace("p.right||p.mouth","p.missing")),/grip unavailable/);
  const probe=await player.filmOf(id,script,{dir:1,start:8,height:2});
  const [,start,height]=marker(probe.frames[5],"#ff11dd");
  for (const dir of [-1,1]) {
    const given={start,height,dir,check:1};
    const film=await player.filmOf(id,script,given);
    const track=film.frames.map(frame=>{
      const [,gx,gy]=marker(frame,"#ff11dd"), [,x,y]=marker(frame,"#11aa33");
      return [gx,x+.25,gy,y+.25];
    });
    const gap=([grip,x,gy,y])=>Math.hypot(grip-x,gy-y);
    assert(gap(track[0])>.5 && gap(track[4])<gap(track[0]));
    assert(track.slice(5,22).every(pair=>gap(pair)<.01));
    assert(track.slice(11,16).every(pair=>pair[1]===track[11][1]));
    assert(Math.abs(track[21][1]-start-dir)<.01);
    assert(gap(track.at(-1))>.5 && track.at(-1)[1]===track[21][1]);
    await assert.rejects(player.filmOf(id,script,{...given,drop:1}),/contact missed/);
    await assert.rejects(player.filmOf(id,script,{...given,slip:1}),/contact missed/);
  }
  console.log("PASS",id,"approach, left and right travel, held contact, pause, release, transient slip");
}
