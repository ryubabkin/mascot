import assert from "node:assert/strict";
import { sceneOnly } from "./session-review.mjs";
const scene = { form:true, scene:false, silent:true, end:true, tool:true };
assert.ok(sceneOnly(scene));
for (const key of ["silent","end","form","tool","translation"])
  assert.equal(sceneOnly({ ...scene, [key]:false }), false);
assert.equal(sceneOnly({ ran:false }), false);
assert.equal(sceneOnly({ ...scene, scene:true }), false);
