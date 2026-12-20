// Imported first by every test: a test run by hand gets folders of its own, as under check.sh, so it never reads the
// user's settings or Claude Code settings, nor writes to the app's real data folder. What a test makes with
// removeOnExit goes when it ends, also when it is stopped or timed out.
import { mkdtempSync, mkdirSync, writeFileSync, rmSync } from "node:fs";
import { homedir } from "node:os";
import { realpathSync } from "node:fs";
import { resolve } from "node:path";
import { tmpdir } from "node:os";
import { join } from "node:path";

const made = [];
export const removeOnExit = path => { made.push(path); return path; };
process.on("exit", () => { for (const p of made) { try { rmSync(p, { recursive: true, force: true }); } catch { /* already gone */ } } });
// A test with a handler of its own keeps it: this one only ends a test that has none.
for (const signal of ["SIGINT", "SIGTERM", "SIGALRM", "SIGHUP"]) process.on(signal, () => { if (process.listenerCount(signal) === 1) process.exit(130); });

if (process.env.CA_USER_FOLDER) {
  const actual = p => { try { return realpathSync(p); } catch { return resolve(p); } };
  const live = actual(join(homedir(), "Library/Application Support/Buddy")).toLowerCase();
  const requested = actual(process.env.CA_USER_FOLDER).toLowerCase();
  if (requested === live || requested.startsWith(live + "/")) throw Error("Unsafe test folder");
}
if (!process.env.CA_USER_FOLDER) {
  const base = removeOnExit(mkdtempSync(join(tmpdir(), "ca-test-")));
  const user = join(base, "user"), notes = join(base, "notes");
  mkdirSync(user); mkdirSync(notes);
  // The same as check.sh writes: a closed place, and a pretend local model nothing listens for.
  writeFileSync(join(user, "config.json"), JSON.stringify({ vault: notes, blockedInVault: ["Personal/Money/Accounts"],
    local: { configDir: join(base, "local-config"), model: "test-model", url: "http://127.0.0.1:9" } }));
  process.env.CA_USER_FOLDER = user;
}
// A file that is not there: no rules of the user's.
process.env.CA_CLAUDE_SETTINGS ||= join(process.env.CA_USER_FOLDER, "claude-settings.json");
