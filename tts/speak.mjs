// Speech helper: Kokoro for English, Supertonic 3 or HolosTTS for Ukrainian. JSON lines on stdin/stdout.
// In:  {"warm":"kokoro"|"supertonic"|"holos"}   {"id":1,"text":"...","engine":"kokoro","voice":"af_heart","speed":1,"first":true}  (first: it breaks the silence)
//      {"cancel":7}  (drop everything up to id 7)
// Out: {"ready":true}   {"id":1,"engine":"kokoro","voice":"af_heart","audio":"<a WAV, base64>"}   {"id":1,"error":"..."}
// The sound is never written to a file: it goes to the app through the pipe.
// A model is loaded only when first needed. The app restarts the helper when the language changes,
// releasing any engines loaded for bilingual speech.
import { models, voicePath } from "./models.mjs";
import { join } from "node:path";
import { createInterface } from "node:readline";
import { fileURLToPath } from "node:url";
import { speakable, supertonicQuestions } from "./ukrainian-text.mjs";
import { ukrainianLetters } from "./english-uk.mjs";
import { env, StyleTextToSpeech2Model, AutoTokenizer } from "@huggingface/transformers";
import { availableParallelism } from "node:os";
import { KokoroTTS } from "kokoro-js";

// Libraries may log to stdout: keep it for the protocol only.
console.log = console.info = console.warn = (...a) => console.error(...a);
// A large WAV may still be in the pipe when the next CPU-bound synthesis
// starts. Yield until the reader can consume this clip, including its newline.
process.stdout.on("error", () => quit());
const send = m => new Promise(resolve => {
  process.stdout.write(JSON.stringify(m) + "\n", resolve);
});

env.cacheDir = models;
env.allowRemoteModels = false;   // the app never downloads: run samples.mjs once to fetch the model

// Kokoro leaves silence at both ends of a clip. Between the pieces of one sentence it is heard as a
// stumble, and at the start it is just more waiting. Keep a little, so words aren't clipped.
export function trimSilence(samples, rate, lead = 0.03, tail = 0.12, level = 0.008) {
  let first = 0, last = samples.length - 1;
  while (first < samples.length && Math.abs(samples[first]) < level) first++;
  while (last > first && Math.abs(samples[last]) < level) last--;
  if (first >= last) return samples;
  return samples.subarray(Math.max(0, first - Math.round(lead * rate)), Math.min(samples.length, last + 1 + Math.round(tail * rate)));
}

// A normal exit crashes inside onnxruntime's teardown, so end the process outright.
const quit = () => process.kill(process.pid, "SIGKILL");

// Each engine turns text into { samples, rate }.
const loaders = {
  async kokoro() {
    const id = "onnx-community/Kokoro-82M-v1.0-ONNX", options = { dtype: "q8", device: "cpu" };
    // kokoro-js 1.2.1 drops ONNX session options in its factory. Use the
    // same model and tokenizer with bounded CPU work on larger machines.
    const tts = availableParallelism() <= 6 ? await KokoroTTS.from_pretrained(id, options)
      : new KokoroTTS(...await Promise.all([
          StyleTextToSpeech2Model.from_pretrained(id, { ...options, session_options: { intraOpNumThreads: 6 } }),
          AutoTokenizer.from_pretrained(id)
        ]));
    return async (text, voice, speed) => {
      const audio = await tts.generate(text, { voice, speed });
      return { samples: audio.audio, rate: audio.sampling_rate };
    };
  },
  async supertonic() {
    const { loadTextToSpeech, loadVoiceStyle } = await import("./vendor/supertonic-helper.mjs");
    const model = voicePath("supertonic-3");
    const tts = await loadTextToSpeech(join(model, "onnx"));
    // A phrase cancelled meanwhile stops at its next quality step, so the new one needn't wait for it.
    const estimate = tts.vectorEstOrt.run.bind(tts.vectorEstOrt);
    tts.vectorEstOrt.run = async (...a) => { await new Promise(setImmediate); if (speaking <= cancelled) throw new Error("cancelled"); return estimate(...a); };
    const styles = new Map();
    // Stress marks on words of two or more syllables make it read Ukrainian better:
    // the same stress data as HolosTTS, when it is there.
    const { stressFrom } = await import("./holos/stress-uk.mjs");
    const ort = await import("onnxruntime-node");
    const stressifier = await stressFrom(voicePath("stress"), ort, { monosyllables: false }).catch(() => null);
    return async (text, voice, speed, first) => {
      if (!/^[FM][1-5]$/.test(voice)) throw new Error("Invalid Supertonic voice");
      const name = voice;
      if (!styles.has(name)) styles.set(name, loadVoiceStyle([join(model, "voice_styles", `${name}.json`)]));
      // English words in a Ukrainian sentence are spelled in Ukrainian letters by their sound (english-uk.mjs) and said in
      // the same Ukrainian voice: no switch to its English accent mid-sentence.
      const words = await ukrainianLetters(speakable(text)), said = stressifier ? await stressifier.stress(words) : words;
      const { wav, duration } = await tts.call(supertonicQuestions(said, voice), "uk", styles.get(name), first ? firstSteps : 8, 1.05 * speed);   // 1.05 is its natural pace
      return { samples: Float32Array.from(wav.slice(0, Math.floor(tts.sampleRate * duration[0]))), rate: tts.sampleRate };
    };
  },
  async holos() {
    const { loadHolos } = await import("./holos/holos.mjs");
    const tts = await loadHolos(voicePath("holos"));
    return async (text, voice, speed) => tts.speak(await ukrainianLetters(speakable(text)), voice, speed);
  },
};
// Quality steps of the piece that breaks the silence: two fewer than the rest, so it sounds about 0.12 s sooner.
const firstSteps = 6;
const engines = new Map();
function engine(name) {
  if (!Object.hasOwn(loaders, name)) return Promise.reject(new Error("Unknown speech engine"));
  const wanted = name;
  if (!engines.has(wanted)) {
    const loading = loaders[wanted]();
    loading.then(() => send({ ready: true })).catch(e => { console.error(e); engines.delete(wanted); });
    engines.set(wanted, loading);
  }
  return engines.get(wanted);
}

// 16-bit mono WAV.
function wav(samples, rate) {
  const out = Buffer.alloc(44 + samples.length * 2);
  out.write("RIFF", 0); out.writeUInt32LE(36 + samples.length * 2, 4); out.write("WAVEfmt ", 8);
  out.writeUInt32LE(16, 16); out.writeUInt16LE(1, 20); out.writeUInt16LE(1, 22); out.writeUInt32LE(rate, 24);
  out.writeUInt32LE(rate * 2, 28); out.writeUInt16LE(2, 32); out.writeUInt16LE(16, 34);
  out.write("data", 36); out.writeUInt32LE(samples.length * 2, 40);
  for (let i = 0; i < samples.length; i++) out.writeInt16LE(Math.round(Math.max(-1, Math.min(1, samples[i])) * 32767), 44 + i * 2);
  return out;
}

let cancelled = 0, speaking = 0, chain = Promise.resolve();
async function speak({ id, text, voice, engine: name, speed, first }) {
  if (id <= cancelled) return;
  speaking = id;
  try {
    if (name === "spell-uk") {
      const prepared = await ukrainianLetters(speakable(text));
      if (id > cancelled) await send({ id, prepared });
      return;
    }
    if (typeof voice !== "string" || !voice) throw new Error("Missing voice");
    const say = await engine(name);
    const { samples, rate } = await say(text, voice, Number.isFinite(speed) ? Math.min(1.6, Math.max(0.7, speed)) : 1, first === true);   // the Settings choice; Supertonic gets 1 and the app plays it faster
    if (id <= cancelled) return;
    const trimmed = trimSilence(samples, rate);
    process.stderr.write(`trimmed ${((samples.length - trimmed.length) / rate).toFixed(2)} s of silence\n`);
    // The sound goes to the app through the pipe and is never a file: what is said stays in memory.
    await send({ id, engine: name, voice, audio: wav(trimmed, rate).toString("base64") });
  } catch (e) { if (id > cancelled) send({ id, error: String(e.message ?? e) }); }
}

const lines = createInterface({ input: process.stdin });
lines.on("line", line => {
  let m; try { m = JSON.parse(line); } catch { return; }
  if (m.cancel) cancelled = Math.max(cancelled, m.cancel);
  else if (m.warm) engine(m.warm).catch(() => {});
  else if (m.id && m.text) chain = chain.then(() => speak(m));
});
lines.on("close", quit);
process.on("SIGTERM", quit);
