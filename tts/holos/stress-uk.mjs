// Ukrainian word stress without PyTorch: the dictionary of ukrainian-word-stress (github.com/patriotyk/
// ukrainian-word-stress, MIT; from ULIF's dictionary), as a sorted text
// file searched on disk, so it costs almost no memory), and its small character model (converted to
// ONNX) for words that aren't in it, or that have two stresses and no mark from the writer.
// A stress already marked in the text (a combining acute, as Claude writes it) is kept.
import { closeSync, openSync, readSync, fstatSync, readFileSync, writeFileSync, renameSync } from "node:fs";

export const ACUTE = "́";
const WORD = /[А-ЯҐЄІЇа-яґєії][А-ЯҐЄІЇа-яґєії́’'ʼ]*/gu;
const VOWELS = /[аеєиіїоуюяАЕЄИІЇОУЮЯ]/gu;

// Stress data lives in tts/models/stress (tools/holos-stress.sh builds it); null if it isn't there.
export async function stressFrom(dir, ort, options) {
  const { existsSync } = await import("node:fs");
  if (!existsSync(`${dir}/stress.tsv`)) return null;
  return createStressifier({ dictPath: `${dir}/stress.tsv`, modelPath: `${dir}/accentor.onnx`, vocabPath: `${dir}/accentor.json`, commonPath: `${dir}/stress-common.json`, ort, ...options });
}

// monosyllables: false leaves one-syllable words unmarked (Supertonic reads better so; HolosTTS wants them).
export async function createStressifier({ dictPath, modelPath, vocabPath, commonPath, ort, block = 64, monosyllables = true }) {
  // For words with two stresses: which one is usual, learned from Ukrainian text with a grammar tagger.
  const usual = commonPath ? JSON.parse(readFileSync(commonPath, "utf8")) : {};
  // The dictionary: "word<TAB>positions" lines, sorted by UTF-8 bytes. Every 64th line's word and offset
  // are kept in memory; a lookup reads one block of about 2 KB. Finding them means reading all 76 MB, so
  // they are saved beside it (stress.idx.json) and read from there while the dictionary is the same.
  const fd = openSync(dictPath, "r"), stat = fstatSync(fd), size = stat.size;
  const idxPath = dictPath.replace(/\.tsv$/, "") + ".idx.json", stamp = { size, changed: stat.mtimeMs, block };
  let index = [], offsets = [];
  try {
    const saved = JSON.parse(readFileSync(idxPath, "utf8"));
    if (saved.size === stamp.size && saved.changed === stamp.changed && saved.block === block && saved.index.length === saved.offsets.length) ({ index, offsets } = saved);
  } catch {}
  if (!index.length) {
    const buf = Buffer.alloc(1 << 20);
    let pos = 0, line = 0, carry = Buffer.alloc(0), lineStart = 0;
    while (pos < size) {
      const n = readSync(fd, buf, 0, buf.length, pos);
      const chunk = Buffer.concat([carry, buf.subarray(0, n)]);
      let start = 0;
      for (let i = 0; i < chunk.length; i++) if (chunk[i] === 10) {
        if (line % block === 0) { index.push(chunk.subarray(start, chunk.indexOf(9, start)).toString("utf8")); offsets.push(lineStart); }
        lineStart += i + 1 - start; start = i + 1; line++;
      }
      carry = Buffer.from(chunk.subarray(start)); pos += n;
    }
    // Written whole or not at all; a folder that can't be written to just means building it next time too.
    try { writeFileSync(idxPath + ".tmp", JSON.stringify({ ...stamp, index, offsets })); renameSync(idxPath + ".tmp", idxPath); } catch {}
  }
  const indexBytes = index.map(w => Buffer.from(w, "utf8"));
  const blockBuf = Buffer.alloc(16384);
  function lookup(word) {
    const key = Buffer.from(word, "utf8");
    let lo = 0, hi = indexBytes.length - 1;
    while (lo < hi) { const mid = (lo + hi + 1) >> 1; if (Buffer.compare(indexBytes[mid], key) <= 0) lo = mid; else hi = mid - 1; }
    const from = offsets[lo], to = lo + 1 < offsets.length ? offsets[lo + 1] : size;
    const n = readSync(fd, blockBuf, 0, Math.min(to - from, blockBuf.length), from);
    for (const line of blockBuf.subarray(0, n).toString("utf8").split("\n")) {
      const tab = line.indexOf("\t");
      if (tab > 0 && line.slice(0, tab) === word) {
        // Its stress options; the same stress under several grammatical forms counts once. A word listed
        // without a stress counts as unknown.
        const seen = new Set();
        return line.slice(tab + 1).split("|").map(o => o.split(":")[0]).filter(o => o && !seen.has(o) && seen.add(o)).map(o => o.split(",").map(Number));
      }
    }
    return null;
  }

  // The character model: one stressed letter per word, for a batch of words at once.
  const vocab = JSON.parse(readFileSync(vocabPath, "utf8")), model = await ort.InferenceSession.create(modelPath);
  async function guess(words) {
    if (!words.length) return [];
    const L = vocab.max_len, ids = new BigInt64Array(words.length * L);
    words.forEach((w, r) => [...w.toLowerCase()].slice(0, L).forEach((c, i) => { ids[r * L + i] = BigInt(vocab.index[c] ?? vocab.oov); }));
    const out = await model.run({ chars: new ort.Tensor("int64", ids, [words.length, L]) });
    const probs = out.probs.data, T = out.probs.dims[1];
    return words.map((_, r) => { let best = 0; for (let i = 1; i < T; i++) if (probs[r * T + i] > probs[r * T + best]) best = i; return best + 1; });
  }

  const mark = (w, positions) => [...positions].sort((a, b) => b - a).reduce((s, p) => s.slice(0, p) + ACUTE + s.slice(p), w);
  return {
    lookup,
    close: () => closeSync(fd),
    async stress(text) {
      const words = [...text.matchAll(WORD)].map(m => ({ at: m.index, text: m[0] }));
      const needGuess = [];
      for (const w of words) {
        if (w.text.includes(ACUTE)) { w.done = w.text; continue; }                 // marked by the writer
        const vowels = w.text.match(VOWELS)?.length ?? 0;
        if (!vowels || (!monosyllables && vowels === 1)) { w.done = w.text; continue; }   // no vowel, no stress (км, м)
        // Sentence capitalization alone is weak evidence of a proper name.
        // For example, the dictionary contains both То́бі and тобі́.
        const lower = w.text.toLowerCase();
        const opening = lower !== w.text && w.text.slice(1) === lower.slice(1)
          && /(?:^|[.!?\n])[\s«“"—–-]*$/u.test(text.slice(0, w.at));
        const key = opening ? lower : w.text;
        const title = lower[0].toUpperCase() + lower.slice(1);
        const options = lookup(key) ?? (key === lower ? lookup(title) : lookup(lower) ?? lookup(title));
        const known = usual[key] ?? usual[lower];
        if (options?.length === 1) w.done = mark(w.text, options[0]);
        else if (options?.length > 1 && known) w.done = mark(w.text, known.split(",").map(Number));
        else { w.options = options?.length ? options : null; needGuess.push(w); }
      }
      const guessed = await guess(needGuess.map(w => w.text));
      needGuess.forEach((w, i) => {
        const p = guessed[i];
        // Two stresses in the dictionary: the model's choice if it is one of them, else the first.
        w.done = mark(w.text, w.options ? (w.options.find(o => o.includes(p)) ?? w.options[0]) : [p]);
      });
      let out = "", last = 0;
      for (const w of words) { out += text.slice(last, w.at) + w.done; last = w.at + w.text.length; }
      return out + text.slice(last);
    },
  };
}
