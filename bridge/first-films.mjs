// Films for the very first start: the shipped characters' idle and arrival scenes, made at build time and
// put in the app, so the mascot shows at once before the helper has drawn anything. Named as the app's film cache names
// them (FilmCache in app/Character/Film.swift); the helper's own film replaces each the first time it comes.
//   node first-films.mjs <folder>
import { mkdirSync, writeFileSync } from "node:fs";
import { join } from "node:path";
import { createPlayer } from "./player.mjs";

// Whether every one was made: a build with some missing says so.
export async function firstFilms(out, player = createPlayer()) {
  mkdirSync(out, { recursive: true });
  const shipped = player.characters().filter(c => !c.own);
  let made = 0;
  for (const c of shipped) {
    for (const scene of ["idle", "appearing"]) {
      try { writeFileSync(join(out, `${c.id}_${scene}.json`), JSON.stringify(await player.film(c.id, scene, {}, []))); made++; }
      catch (e) { console.error(`${c.id}/${scene}: ${e.message}`); }
    }
  }
  return { made, ok: shipped.length > 0 && made === shipped.length * 2 };
}
if (process.argv[1] && import.meta.url === new URL(`file://${process.argv[1]}`).href) {
  const out = process.argv[2];
  if (!out) { console.error("usage: node first-films.mjs <folder>"); process.exit(2); }
  const { made, ok } = await firstFilms(out);
  console.log(`${made} first films in ${out}`);
  process.exit(ok ? 0 : 1);
}
