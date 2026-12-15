// Kokoro samples with speed and memory figures. Usage: node samples.mjs <out dir> [voice,voice,...]
// The model is cached in the data folder's voices/ (models.mjs); the voices ship with kokoro-js.
import { models, voicePath } from "./models.mjs";
import { mkdirSync } from "node:fs";
import { join } from "node:path";
import { fileURLToPath } from "node:url";
import { env } from "@huggingface/transformers";
import { KokoroTTS } from "kokoro-js";

env.cacheDir = models;
const [out = "kokoro-samples", list = "af_heart,af_bella,af_nicole,bf_emma,am_michael,am_fenrir,am_puck,bm_george"] = process.argv.slice(2);
mkdirSync(out, { recursive: true });
const mb = () => Math.round(process.memoryUsage().rss / 1048576);
const line = "Hi, I'm Buddy. You've got three tasks today, and the first one starts in ten minutes. Want me to pull it up?";
const short = "Sure, one moment.";

console.log("memory before loading:", mb(), "MB");
let t = performance.now();
const tts = await KokoroTTS.from_pretrained("onnx-community/Kokoro-82M-v1.0-ONNX", { dtype: "q8", device: "cpu" });
console.log(`model loaded in ${((performance.now() - t) / 1000).toFixed(1)} s, memory ${mb()} MB`);

const speak = async (text, voice) => {
  t = performance.now();
  const audio = await tts.generate(text, { voice });
  return { audio, took: (performance.now() - t) / 1000, length: audio.audio.length / audio.sampling_rate };
};
for (const voice of list.split(",")) {
  const full = await speak(line, voice), quick = await speak(short, voice);
  await full.audio.save(join(out, `kokoro-${voice}.wav`));
  console.log(`${voice.padEnd(11)} ${full.length.toFixed(1)} s of speech in ${full.took.toFixed(2)} s | short reply ready in ${quick.took.toFixed(2)} s | memory ${mb()} MB`);
}
console.log("peak memory:", Math.round(process.resourceUsage().maxRSS / 1024), "MB");
