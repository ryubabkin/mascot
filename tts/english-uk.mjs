// English words in Ukrainian speech, spelled in Ukrainian letters by how they sound, so the Ukrainian voice says them
// as a Ukrainian would ("Claude Code" → «клод коуд», "GitHub" → «ґіт хаб») instead of switching to an English accent.
// The sounds come from espeak-ng (the phonemizer package, already here for Kokoro); the letters from the table below.
import { phonemize } from "phonemizer";
import { ACUTE } from "./holos/stress-uk.mjs";

const VOWEL = "aeiouæɑɒɔəɛɜɚɝɪʊʌᵻ";
// Longest first. "j" before a vowel and a few word-edge cases are handled in letters().
const sounds = [
  ["aɪ", "ай"], ["eɪ", "ей"], ["ɔɪ", "ой"], ["aʊ", "ау"], ["oʊ", "оу"], ["əʊ", "оу"], ["ɪə", "іе"], ["ɛə", "е"], ["ʊə", "уе"],
  ["tʃ", "ч"], ["dʒ", "дж"], ["ɚ", "ер"], ["ɝ", "ер"], ["ɜ", "е"],
  ["i", "і"], ["ɪ", "і"], ["ᵻ", "і"], ["e", "е"], ["ɛ", "е"], ["æ", "е"], ["ʌ", "а"], ["ɑ", "а"], ["a", "а"], ["ɒ", "о"], ["ɔ", "о"], ["o", "о"],
  ["u", "у"], ["ʊ", "у"], ["ə", "е"],
  ["p", "п"], ["b", "б"], ["t", "т"], ["d", "д"], ["k", "к"], ["ɡ", "ґ"], ["g", "ґ"], ["f", "ф"], ["v", "в"], ["θ", "т"], ["ð", "д"],
  ["s", "с"], ["z", "з"], ["ʃ", "ш"], ["ʒ", "ж"], ["h", "х"], ["x", "х"], ["m", "м"], ["n", "н"], ["ŋ", "нг"], ["l", "л"], ["ɬ", "л"],
  ["ɹ", "р"], ["r", "р"], ["ɾ", "т"], ["w", "в"], ["j", "й"], ["ʔ", ""],
];
const iotated = [["u", "ю"], ["ʊ", "ю"], ["ɛ", "є"], ["e", "є"], ["æ", "я"], ["ɑ", "я"], ["a", "я"], ["ʌ", "я"], ["ɪ", "ї"], ["i", "ї"], ["ɔ", "йо"], ["o", "йо"]];
const UK_VOWEL = /[аеєиіїоуюя]/;

// One word's sounds (IPA from espeak-ng) in Ukrainian letters, with the stress (ˈ) marked on its vowel.
export function letters(ipa) {
  const s = ipa.replace(/[ːˌ̩‿-]/g, "");
  let out = "", stress = false, marked = false;
  for (let i = 0; i < s.length;) {
    const c = s[i];
    if (c === "ˈ") { stress = true; i++; continue; }
    let said = null, used = 1, vowel = VOWEL.includes(c);
    if (c === "j") {                                                                               // "music": мю́зік
      const before = s[i + 1] === "ˈ", at = i + 1 + (before ? 1 : 0);
      const hit = iotated.find(([v]) => s.startsWith(v, at));
      if (hit) { said = hit[1]; used = at - i + hit[0].length; vowel = true; stress ||= before; }
    }
    if (said === null) {
      const rest = s.slice(i);
      if (c === "ŋ" && /^[kɡg]/.test(s[i + 1] ?? "")) said = "н";                                  // "think": нк, not нгк
      else if (c === "ə" && (i === s.length - 1 || i === 0)) said = "а";                         // "beta", "about": бейта, абаут
      else if (c === "ə" && rest === "əl" && i > 0 && !VOWEL.includes(s[i - 1])) said = "";       // "Google", "Apple": ґуґл, епл
      else { const hit = sounds.find(([k]) => rest.startsWith(k)); said = hit ? hit[1] : ""; used = hit ? hit[0].length : 1; }
    }
    if (vowel && stress && !marked && UK_VOWEL.test(said)) {
      const at = said.search(UK_VOWEL) + 1;
      said = said.slice(0, at) + ACUTE + said.slice(at); marked = true; stress = false;
    }
    out += said; i += used;
  }
  // One vowel needs no mark (the stress data leaves single syllables alone too).
  return (out.match(new RegExp(UK_VOWEL, "g"))?.length ?? 0) > 1 ? out : out.replaceAll(ACUTE, "");
}

// Conventional Ukrainian pronunciations that differ from the English phonemizer.
const names = new Map([
  ["anthropic", "антро́пік"], ["opus", "о́пус"], ["youtube", "юту́б"],
  ["android", "андро́їд"], ["linux", "лі́нукс"], ["chatgpt", "чат джі пі ті"],
  ["openai", "о́упен ей ай"], ["javascript", "джа́васкрипт"],
]);
// Preserve boundaries between spoken initials. Ordinary words, including
// abbreviations that are spoken as words, still go to the phonemizer.
const initials = new Map([["API","ей пі ай"], ["AI","ей ай"], ["UI","ю ай"], ["SDLC","ес ді ел сі"]]);

// The text with every word in Latin letters spelled by its English sound; the rest as it was.
export async function ukrainianLetters(text) {
  const words = [...new Set(String(text).match(/\p{Script=Latin}+(?:['’]\p{Script=Latin}+)*/gu) ?? [])];
  if (!words.length) return String(text);
  const spelled = new Map();
  for (const w of words) {
    const name = initials.get(w) ?? names.get(w.toLowerCase());
    if (name) { spelled.set(w, name); continue; }
    const ipa = (await phonemize(w, "en-us")).join(" ").trim();
    const word = ipa.split(/\s+/).map(letters).join(" ").trim();
    if (!word) throw new Error("No pronunciation for Latin text");
    spelled.set(w, word);
  }
  return String(text).replace(/\p{Script=Latin}+(?:['’]\p{Script=Latin}+)*/gu, w => spelled.get(w) ?? w);
}
