// HolosTTS (github.com/patriotyk/HolosTTS, MIT) on onnxruntime-node: the encoder predicts token features
// and durations, the prosody stage frame-level pitch and energy, the decoder the waveform. Input is
// Ukrainian phonemes (ipa-uk.mjs) with stress (stress-uk.mjs). No Python, no PyTorch.
import { readFileSync } from "node:fs";
import { join } from "node:path";
import { inflateRawSync } from "node:zlib";
import * as ort from "onnxruntime-node";
import { stressFrom } from "./stress-uk.mjs";
import { ipa } from "./ipa-uk.mjs";

// The preset voices come as numpy's .npz: a zip of two .npy arrays, the names (fixed-width UTF-32) and
// their 256-number embeddings.
export function readVoices(file) {
  const zip = readFileSync(file), arrays = {};
  const end = zip.lastIndexOf(Buffer.from([0x50, 0x4b, 0x05, 0x06]));
  let at = zip.readUInt32LE(end + 16);
  for (let n = zip.readUInt16LE(end + 10); n > 0; n--) {
    const method = zip.readUInt16LE(at + 10), packed = zip.readUInt32LE(at + 20), nameLen = zip.readUInt16LE(at + 28);
    const extra = zip.readUInt16LE(at + 30), comment = zip.readUInt16LE(at + 32), local = zip.readUInt32LE(at + 42);
    const name = zip.toString("utf8", at + 46, at + 46 + nameLen);
    const start = local + 30 + zip.readUInt16LE(local + 26) + zip.readUInt16LE(local + 28);
    const raw = zip.subarray(start, start + packed), data = method === 8 ? inflateRawSync(raw) : raw;
    const headerLen = data.readUInt16LE(8), header = data.toString("latin1", 10, 10 + headerLen);
    const descr = header.match(/'descr':\s*'([^']+)'/)[1], shape = header.match(/'shape':\s*\(([^)]*)\)/)[1].split(",").filter(s => s.trim()).map(Number);
    arrays[name.replace(/\.npy$/, "")] = { descr, shape, body: data.subarray(10 + headerLen) };
    at += 46 + nameLen + extra + comment;
  }
  const { names, values } = arrays;
  const width = Number(names.descr.match(/U(\d+)/)[1]), voices = {};
  for (let i = 0; i < names.shape[0]; i++) {
    const name = String.fromCodePoint(...new Uint32Array(names.body.buffer.slice(names.body.byteOffset + i * width * 4, names.body.byteOffset + (i + 1) * width * 4))).replace(/\0+$/, "");
    voices[name] = new Float32Array(values.body.buffer.slice(values.body.byteOffset + i * 1024, values.body.byteOffset + (i + 1) * 1024));
  }
  return voices;
}

// Loads the voice and the Ukrainian text front end; returns text -> { samples, rate }.
export async function loadHolos(dir) {
  const m = JSON.parse(readFileSync(join(dir, "holos_onnx.json"), "utf8"));
  const opts = { executionProviders: ["cpu"], graphOptimizationLevel: "all" };   // faster than CoreML here, measured
  const [encoder, prosody, decoder] = await Promise.all(["encoder", "prosody", "decoder"].map(k => ort.InferenceSession.create(join(dir, m[k]), opts)));
  const ids = new Map(m.vocab.map((s, i) => [s, i])), voices = readVoices(join(dir, m.voices));
  const stressifier = await stressFrom(join(dir, "..", "stress"), ort);
  if (!stressifier) throw new Error("HolosTTS needs the stress data: sh setup.sh --holos");
  async function synth(phonemes, voice, speed) {
    const tok = [0, ...[...phonemes].filter(c => ids.has(c)).map(c => ids.get(c)), 0];
    const tokens = new ort.Tensor("int64", BigInt64Array.from(tok.map(BigInt)), [1, tok.length]);
    if (!Object.hasOwn(voices, voice)) throw new Error("Unknown Holos voice");
    const v = new ort.Tensor("float32", voices[voice], [1, 256]);
    const e = await encoder.run({ tokens, voice: v, speed: new ort.Tensor("float32", Float32Array.from([speed]), [1]) });
    const ft = [];
    e.durations.data.forEach((n, i) => { for (let k = 0; k < Number(n); k++) ft.push(BigInt(i)); });
    if (!ft.length || ft.length > m.max_frames) throw new Error(`HolosTTS: ${ft.length} frames`);
    const frame_to_token = new ort.Tensor("int64", BigInt64Array.from(ft), [ft.length]);
    const p = await prosody.run({ prosodic_tokens: e.prosodic_tokens, frame_to_token, voice: v });
    const out = await decoder.run({ acoustic_tokens: e.acoustic_tokens, frame_to_token, f0: p.f0, energy: p.energy, voice: v });
    return { samples: Float32Array.from(out.audio.data.subarray(0, Number(out.audio_lengths.data[0]))), rate: m.sample_rate };
  }
  return {
    voices: Object.keys(voices),
    phonemes: async text => ipa(await stressifier.stress(text)),
    async speak(text, voice, speed = 1.0) { return synth(ipa(await stressifier.stress(text)), voice, speed); },
  };
}
