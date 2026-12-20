// One layout shared with the native app. Keep standalone tools compatible with
// unconverted profiles. Only app startup can publish a new layout.
import { existsSync, readFileSync } from "node:fs";
import { join } from "node:path";
const paths = JSON.parse(readFileSync(new URL("./storage.json", import.meta.url), "utf8"));
const active = new Set();
export function storage(root, name, id) {
  if (!active.has(root) && existsSync(join(root, ".storage-v1"))) active.add(root);
  if (id != null && !/^[a-z0-9-]{1,30}$/.test(id)) throw new Error("Invalid character");
  if (!active.has(root)) return id == null ? join(root, name) :
    join(root, name, id + (name === "character-overrides" ? ".character.md" : name === "sketchbook" ? ".json" : ""));
  if (!paths[name]) throw new Error("Unknown profile entry");
  return join(root, paths[name].replace("{id}", id));
}
