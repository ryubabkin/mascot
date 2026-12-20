// A public character archive has a narrower contract than a personal backup.
// Build from regular script files, never by archiving the source directory.
import { closeSync, constants, fstatSync, lstatSync, mkdirSync, mkdtempSync, openSync, readFileSync,
  readdirSync, rmSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { tmpdir } from "node:os";
import { fileURLToPath } from "node:url";
import { execFileSync } from "node:child_process";
import { characterId, limits, playerFor, required } from "./player.mjs";
import { userFolder } from "./config.mjs";

function regular(file, max, shipped) {
  const fd = openSync(file, constants.O_RDONLY | constants.O_NOFOLLOW | constants.O_NONBLOCK);
  try {
    const st = fstatSync(fd);
    if (!st.isFile() || (!shipped && st.nlink !== 1) || st.size > max) throw Error("Unsafe character file");
    return readFileSync(fd);
  } finally { closeSync(fd); }
}

// Only on explicit request. Read the original pack, never the merged user profile.
// Personal voice IDs, custom header fields and legacy overrides have no place here.
function publicDescription(bytes) {
  const source = bytes.toString("utf8").replaceAll("\r\n","\n");
  const match = source.match(/^---\n([\s\S]*?)\n---\n([\s\S]*)$/);
  if (!match || !match[2].trim()) throw Error("Missing character description");
  const fields = match[1].split("\n").filter(line => /^(name|nameUk|creature|body):/.test(line));
  return ["---",...fields,"---","",match[2].trim(),""].join("\n");
}

export function shareCharacter(id, player = playerFor(userFolder), includeOriginal = false) {
  if (!characterId(id)) throw Error("Invalid character");
  const pack = player.characters().find(c => c.id === id);
  if (!pack || !lstatSync(pack.folder).isDirectory()) throw Error("Character unavailable");
  const root = pack.folder;
  const manifest = JSON.parse(regular(join(root, "character.json"), 4000, pack.shipped));
  if (manifest.id !== id || manifest.format !== 1) throw Error("Invalid character manifest");
  // Built-ins cannot be overwritten on the receiving Mac.
  const publicId = pack.shipped ? id.slice(0, 23) + "-shared" : id;
  const parent = mkdtempSync(join(tmpdir(), "buddy-share-"));
  const folder = publicId + ".buddy";
  try {
    const output = join(parent, folder);
    mkdirSync(output, { mode:0o700 });
    // Use the pack ID only. Never serialize an entire manifest, overrides or prose.
    writeFileSync(join(output,"character.json"), JSON.stringify({ format:1, id:publicId, title:id, titleUk:id }, null, 2));
    const copy = (file, limit = limits.script) => writeFileSync(join(output,file),regular(join(root,file),limit,pack.shipped));
    copy("character.js");
    const entries = readdirSync(root);
    if (includeOriginal && entries.includes("character.md")) {
      const bytes = regular(join(root,"character.md"),16000,pack.shipped);
      writeFileSync(join(output,"character.md"),publicDescription(bytes));
    }
    for (const file of ["LICENSE","LICENSE.txt","LICENSE.md"]) if (entries.includes(file)) copy(file,16000);
    for (const kind of ["scenes","worn"]) {
      if (kind === "worn" && !entries.includes(kind)) continue;
      const dir = join(root,kind);
      if (!lstatSync(dir).isDirectory()) throw Error("Linked script directory");
      const names = readdirSync(dir).filter(n => /^[a-zA-Z][a-zA-Z0-9-]{0,39}\.js$/.test(n)).sort();
      if (names.length > (kind === "scenes" ? 300 : 40)) throw Error("Too many scripts");
      if (kind === "scenes" && required().some(s => !names.includes(s.name + ".js"))) throw Error("Missing required scenes");
      mkdirSync(join(output,kind));
      for (const name of names) copy(join(kind,name));
    }
    // -X omits extra attributes. Only the newly written directory is in the ZIP.
    return execFileSync("/usr/bin/zip", ["-q","-X","-r","-",folder], {
      cwd:parent,env:{PATH:"/usr/bin:/bin"},maxBuffer:24*1024*1024
    });
  } finally { rmSync(parent,{recursive:true,force:true}); }
}
if (process.argv[1] === fileURLToPath(import.meta.url)) process.stdout.write(shareCharacter(process.argv[2], undefined, process.argv[3] === "--original"));
