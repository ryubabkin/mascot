// The frames of the README demo, as the app draws them: one PNG per frame of each scene asked, into a folder.
// node tools/demo-frames.mjs <folder> <character> <scene>:<seconds>[:<dir>] ...   (used by tools/demo-gifs.py; dir: which way it runs)
import { mkdirSync, writeFileSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { join } from "node:path";
import { createPlayer } from "../bridge/player.mjs";
import { framePng } from "../bridge/frames.mjs";

const [folder, character, ...scenes] = process.argv.slice(2);
const player = createPlayer({ own: fileURLToPath(new URL("../assistant/scripts/examples/", import.meta.url)) });
mkdirSync(folder, { recursive: true });
for (const [i, item] of scenes.entries()) {
  const [scene, seconds, dir] = item.split(":"), film = await player.film(character, scene, dir ? { dir: Number(dir) } : {});
  if (scene === "penning") {
    const stride = await player.film(character, scene, { stride: 1 });
    for (const [j, frame] of stride.frames.slice(0, 4).entries())
      writeFileSync(join(folder, `step-${j}.png`), framePng(frame, { scale: 6 }));
  }
  const n = Math.round(Number(seconds) * film.fps);
  for (let f = 0; f < n; f++) writeFileSync(join(folder, `${String(i).padStart(2, "0")}-${String(f).padStart(4, "0")}.png`), framePng(film.frames[f % film.frames.length], { scale: 6 }));
}
process.exit(0);
