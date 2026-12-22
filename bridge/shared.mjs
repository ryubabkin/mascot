// Small things several parts of the helper need, each in one place.
import { randomUUID } from "node:crypto";
import { mkdirSync, renameSync, rmSync, writeFileSync } from "node:fs";
import { homedir } from "node:os";
import { basename, dirname, join } from "node:path";

export const home = homedir();
export const expand = p => String(p).replace(/^~(?=$|\/)/, home);

// A path as one shell word: in single quotes, each quote inside closed and opened again.
export const shellWord = s => `'${String(s).replace(/'/g, `'\\''`)}'`;

// The work's result, or `late` once ms have passed: a value, or a function whose result (or error) is taken instead.
export function within(work, ms, late) {
  let timer;
  const over = new Promise((take, fail) => { timer = setTimeout(() => { try { take(typeof late === "function" ? late() : late); } catch (e) { fail(e); } }, ms); });
  return Promise.race([work, over]).finally(() => clearTimeout(timer));
}
export const tooLate = why => () => { throw new Error(why); };

// Written beside the file and moved over it, so a reader (or a crash) never meets half a file. Private unless a mode is given.
export function writeSafely(file, data, mode = 0o600) {
  mkdirSync(dirname(file), { recursive: true });
  const fresh = join(dirname(file), `.${basename(file)}.${randomUUID()}.tmp`);
  try { writeFileSync(fresh, data, { flag: "wx", mode }); renameSync(fresh, file); }
  finally { rmSync(fresh, { force: true }); }
}
