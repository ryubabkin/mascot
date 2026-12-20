import { removeOnExit } from "./isolate.mjs";
import assert from "node:assert/strict";
import { cpSync, linkSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, symlinkSync, unlinkSync, writeFileSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { join } from "node:path";
import { tmpdir } from "node:os";
import { createPlayer, shippedCharacters } from "../player.mjs";
import { shareCharacter } from "../share.mjs";
import { offer, install } from "../sketch.mjs";

const tmp = removeOnExit(mkdtempSync(join(tmpdir(),"buddy-share-test-")));
const own = join(tmp,"characters"), pack = join(own,"friend"), made = join(tmp,"costumes");
const player = createPlayer({own, made}), secret = "PRIVATE_SENTINEL";
cpSync(join(shippedCharacters,"alpaca"),pack,{recursive:true});
writeFileSync(join(pack,"character.json"), JSON.stringify({format:1,id:"friend",title:secret,voice:secret}));
for (const folder of [join(pack,".private"),join(made,"friend")]) mkdirSync(folder,{recursive:true});
for (const file of ["README.md","character.md",".private/draft.js","notes.md","scenes/.hidden.js","scenes/notes.txt","../other.md","../../costumes/friend/private.js"])
  writeFileSync(join(pack,file),secret);
writeFileSync(join(pack,"LICENSE"),"public license");
const archive = join(tmp,"friend.zip"), out = join(tmp,"recipient"), folder = join(out,"friend.buddy");
writeFileSync(archive,shareCharacter("friend",player));
execFileSync("/usr/bin/unzip",["-q",archive,"-d",out]);
for (const name of readdirSync(out,{recursive:true,withFileTypes:true})) {
  if (name.isDirectory()) continue;
  const path = join(name.parentPath,name.name);
  assert.ok(path.startsWith(folder+"/"));
  assert.match(path.slice(folder.length+1),/^(character\.js(on)?|LICENSE|(scenes|worn)\/[a-zA-Z0-9-]+\.js)$/);
  assert.ok(!readFileSync(path).includes(secret));
}
assert.equal(readFileSync(join(folder,"LICENSE"),"utf8"),"public license");
const card = await offer(folder,{player:createPlayer()});
assert.equal(card.ok,true,card.why);
await install(folder,{into:join(tmp,"installed"),player:createPlayer(),expect:"friend"});
assert.ok(createPlayer({own:join(tmp,"installed")}).characters().some(c=>c.id==="friend"));
// The optional original description is public. Never take local settings, even then.
writeFileSync(join(pack,"character.md"),[
  "---","name: Friend","creature: fox","body: red fur and a white tail","voice: "+secret,
  "voiceUk: "+secret,"extra: "+secret,"---","My companion is a small bird."
].join("\n"));
const preferences = join(tmp,"Personal","Library","friend");
mkdirSync(preferences,{recursive:true});
writeFileSync(join(preferences,"Preferences.md"),secret);
writeFileSync(archive,shareCharacter("friend",player));
assert.ok(!execFileSync("/usr/bin/unzip",["-Z1",archive]).includes("character.md"));
writeFileSync(archive,shareCharacter("friend",player,true));
const original = execFileSync("/usr/bin/unzip",["-p",archive,"friend.buddy/character.md"],{encoding:"utf8"});
assert.match(original,/red fur and a white tail/);
assert.match(original,/companion is a small bird/);
assert.ok(!original.includes(secret));
execFileSync("/usr/bin/unzip",["-oq",archive,"-d",out]);
const recipient = join(tmp,"second");
await install(folder,{into:recipient,player:createPlayer(),expect:"friend"});
const {characterText} = await import("../bridge.mjs");
assert.equal(characterText("friend",join(tmp,"second-profile"),createPlayer({own:recipient})), "My companion is a small bird.");
assert.throws(()=>shareCharacter("../friend",player));
const path = join(pack,"scenes","extra.js");
for (const link of [linkSync,symlinkSync]) {
  link(join(pack,"notes.md"),path);
  assert.throws(()=>shareCharacter("friend",player));
  unlinkSync(path);
}
writeFileSync(archive,shareCharacter("octopus",player));
assert.equal(JSON.parse(execFileSync("/usr/bin/unzip",["-p",archive,"octopus-shared.buddy/character.json"])).id,"octopus-shared");
console.log("PASS character ZIP excludes private files and links, preserves artwork and installs through review");
