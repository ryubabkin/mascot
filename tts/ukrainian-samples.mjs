// Ukrainian samples from Supertonic 3, with speed and memory figures.
// Usage: node ukrainian-samples.mjs <out dir> [voices] [steps]. The model is in the data folder's voices/ (models.mjs).
import { models, voicePath } from "./models.mjs";
import { mkdirSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { loadTextToSpeech, loadVoiceStyle, writeWavFile } from "./vendor/supertonic-helper.mjs";

const here = p => fileURLToPath(new URL(p, import.meta.url));
const [out = "ukrainian-samples", list = "F1,F2,F3,F4,F5,M1,M2,M3,M4,M5", steps = "8"] = process.argv.slice(2);
mkdirSync(out, { recursive: true });
const mb = () => Math.round(process.memoryUsage().rss / 1048576);
export const lines = {
  full: "Привіт! Я твій помічник. Сьогодні у тебе три зустрічі, і перша почнеться через десять хвилин. Відкрити календар?",
  short: "Зараз пів на третю.",
};
let t = performance.now();
const quiet = console.log; console.log = () => {};
const tts = await loadTextToSpeech(voicePath("supertonic-3", "onnx"));
console.log = quiet;
console.log(`loaded in ${((performance.now() - t) / 1000).toFixed(1)} s, memory ${mb()} MB, ${steps} steps`);
for (const voice of list.split(",")) {
  const style = loadVoiceStyle([voicePath("supertonic-3", "voice_styles", `${voice}.json`)]);
  const row = [];
  for (const [name, text] of Object.entries(lines)) {
    t = performance.now();
    const { wav, duration } = await tts.call(text, "uk", style, Number(steps), 1.05);
    const took = (performance.now() - t) / 1000, samples = wav.slice(0, Math.floor(tts.sampleRate * duration[0]));
    if (name === "full") writeWavFile(`${out}/supertonic-${voice}.wav`, samples, tts.sampleRate);
    row.push(`${name}: ${duration[0].toFixed(1)} s of speech in ${took.toFixed(2)} s`);
  }
  console.log(`${voice}  ${row.join(" | ")} | memory ${mb()} MB`);
}
console.log("peak memory:", Math.round(process.resourceUsage().maxRSS / 1024), "MB");
