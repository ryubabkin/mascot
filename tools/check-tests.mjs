// Compare discovered tests with the commands emitted by check.sh --list.
import { readFileSync, readdirSync } from "node:fs";
import { execFileSync } from "node:child_process";
import { fileURLToPath } from "node:url";
import { join } from "node:path";
import assert from "node:assert/strict";

const root = fileURLToPath(new URL("../", import.meta.url));
const commands = execFileSync("sh", [join(root, "check.sh"), "--list"], { encoding: "utf8" }).trim().split("\n");
const names = commands.map(line => line.split(" ")[0]);
assert.equal(new Set(names).size, names.length, "duplicate suite name would overwrite logs");
const manual = ["access", "find", "layout", "speech", "speech-delay", "view", "whisper", "windows"];
const swift = join(root, "app/Tests");
const flags = new Set();
for (const file of readdirSync(swift).filter(f => f.endsWith(".swift"))) {
  const source = readFileSync(join(swift, file), "utf8");
  for (const [, flag] of source.matchAll(/args\[1\]\s*==\s*"--selftest-([\w-]+)"/g)) flags.add(flag);
}
assert.ok(flags.size, "no Swift self-tests found");
const scheduled = commands.flatMap(line => line.match(/ --selftest-([\w-]+)/)?.slice(1) ?? []);
assert.deepEqual([...flags].sort(), [...scheduled, ...manual].sort(), "Swift test inventory mismatch");
for (const [dir, prefix] of [["bridge", /^(helper|cloud)-/], ["tts", /^voice-/]]) {
  const scripts = readdirSync(join(root, dir, "test")).filter(f => f.endsWith(".mjs"));
  const files = scripts.filter(f => f.startsWith("test-"));
  for (const file of files) {
    assert.ok(commands.some(line => prefix.test(line) && line.split(" ").includes("test/" + file)), "missing " + file);
  }
  for (const file of scripts) {
    execFileSync(process.execPath, ["--check", join(root, dir, "test", file)]);
  }
  console.log(dir, files.length, "test scripts");
}
const sets = join(root, "bridge/test/sets");
for (const file of readdirSync(sets).filter(f => f.endsWith(".json"))) {
  const { cases } = JSON.parse(readFileSync(join(sets, file), "utf8"));
  assert.ok(Array.isArray(cases) && cases.length, "no cases in " + file);
  const ids = cases.map(c => c.id);
  assert.ok(ids.every(id => typeof id === "string" && id.trim()), "missing case id in " + file);
  assert.equal(new Set(ids).size, ids.length, "duplicate case id in " + file);
  console.log(file, cases.length);
}
console.log(scheduled.length, "scheduled Swift groups. Manual flags", manual.join(", "), "and --selftest cloud|local");
