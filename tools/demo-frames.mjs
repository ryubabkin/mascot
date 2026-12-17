// The frames of the README demo, as the app draws them: one PNG per frame of each scene asked, into a folder.
// node tools/demo-frames.mjs <folder> <character> <scene>:<seconds>[:<dir>] ...   (used by tools/demo-gifs.py; dir: which way it runs)
import { mkdirSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { createPlayer } from "../bridge/player.mjs";
import { framePng } from "../bridge/frames.mjs";

const [folder, character, ...scenes] = process.argv.slice(2), player = createPlayer();
mkdirSync(folder, { recursive: true });
for (const [i, item] of scenes.entries()) {
  const [scene, seconds, dir] = item.split(":"), film = await player.film(character, scene, dir ? { dir: Number(dir) } : {});
  const n = Math.min(film.frames.length, Math.round(Number(seconds) * film.fps));
  for (let f = 0; f < n; f++) writeFileSync(join(folder, `${String(i).padStart(2, "0")}-${String(f).padStart(4, "0")}.png`), framePng(film.frames[f], { scale: 6 }));
}
process.exit(0);
