import assert from "node:assert/strict";
import { sceneOnly } from "./session-review.mjs";
const scene = { form:true, scene:false, silent:true, end:true, tool:true };
assert.ok(sceneOnly(scene));
for (const key of ["silent","end","form","tool","translation"])
  assert.equal(sceneOnly({ ...scene, [key]:false }), false);
assert.equal(sceneOnly({ ran:false }), false);
assert.equal(sceneOnly({ ...scene, scene:true }), false);

import { matchesScene, withLastReply } from "./session-review.mjs";
assert.ok(matchesScene(["nod"], "nodding"));
assert.ok(!matchesScene(["nod"], "nodding", true));
assert.ok(!matchesScene(["nod"], "dancing"));
assert.ok(matchesScene(["none"], ""));
const base = { systemPrompt:{append:"base"} };
assert.equal(withLastReply(base, ""), base);
assert.ok(withLastReply(base, 'Hi "there"').systemPrompt.append.endsWith(JSON.stringify('Hi "there"') + "."));
assert.equal(base.systemPrompt.append, "base");
