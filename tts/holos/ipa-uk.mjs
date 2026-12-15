// Ukrainian phonetic transcription (IPA), a JavaScript port of the ipa-uk package
// (github.com/patriotyk/ipa-uk), itself after Wiktionary's Module:uk-pronunciation.
// Stress is marked in the input with a combining acute (U+0301) after the vowel.
export const ACUTE = "́", GRAVE = "̀";

const vowelNoI = "aɛɪuɔɐoʊe", vowel = vowelNoI + "i", vowelC = `[${vowel}]`;
const consonantNoW = "bdzʒɡɦmnlrpftskxʃj", consonantNoWC = `[${consonantNoW}]`;
const consonant = consonantNoW + "ʋβ̞wʍ", consonantC = `[${consonant}]`;
const palatalizableC = "[tdsznlrbpʋfɡmkɦxʃʒ]";
const voicedObstruent = "[bdzʒɡɦ]";
const voicing = [["p", "b"], ["f", "v"], ["t", "d"], ["tʲ", "dʲ"], ["s", "z"], ["sʲ", "zʲ"], ["ʃ", "ʒ"], ["k", "ɡ"], ["x", "ɦ"],
  ["t͡s", "d͡z"], ["t͡sʲ", "d͡zʲ"], ["t͡ʃ", "d͡ʒ"], ["ʃt͡ʃ", "ʒd͡ʒ"]];
const permOnset = new Set(["spr", "str", "skr", "spl", "skl", "sp", "st", "sk", "sf", "sx", "pr", "br", "tr", "dr", "kr", "gr", "ɦr", "fr", "xr",
  "pl", "bl", "kl", "gl", "ɦl", "fl", "xl"]);
const charMaps = [
  [["дзь", "d͡zʲ"], ["тьс", "t͡sʲː"]],
  [["дж", "d͡ʒ"], ["дз", "d͡z"], ["дс", "d͡zs"], ["дш", "d͡ʒʃ"], ["дч", "d͡ʒt͡ʃ"], ["дц", "d͡zt͡s"], ["тс", "t͡s"], ["тш", "t͡ʃʃ"], ["тч", "t͡ʃː"], ["тц", "t͡sː"]],
  [["а", "a"], ["б", "b"], ["в", "ʋ"], ["г", "ɦ"], ["ґ", "ɡ"], ["д", "d"], ["е", "ɛ"], ["є", "jɛ"], ["ж", "ʒ"], ["з", "z"], ["и", "ɪ"], ["і", "i"],
   ["ї", "ji"], ["й", "j"], ["к", "k"], ["л", "l"], ["м", "m"], ["н", "n"], ["о", "ɔ"], ["п", "p"], ["р", "r"], ["с", "s"], ["т", "t"], ["у", "u"],
   ["ф", "f"], ["х", "x"], ["ц", "t͡s"], ["ч", "t͡ʃ"], ["ш", "ʃ"], ["щ", "ʃt͡ʃ"], ["ь", "ʲ"], ["ю", "ju"], ["я", "ja"], ["’", "j"], [ACUTE, "ˈ"], [GRAVE, "ˌ"]],
];
const orthographic = [
  ["нтськ", "ньськ"], ["стськ", "ськ"], ["нтст", "нст"], ["стч", "шч"], ["стд", "зд"], ["стс", "сː"],
  ["#зш", "#шː"], ["зш", "жш"], ["#зч", "#шч"], ["зч", "жч"],
  ["([бвгґд])\\1", "$1ː"], ["([^д]+)жж", "$1жː"], ["([^д]+)зз", "$1зː"], ["([йклмнпрстфхцчшщ])\\1", "$1ː"], ["дждж", "джː"], ["дздз", "дзː"],
];
const graves = { "ѐ": "е" + GRAVE, "Ѐ": "Е" + GRAVE, "ѝ": "и" + GRAVE, "Ѝ": "И" + GRAVE };
const sub = (s, re, to) => s.replace(new RegExp(re, "gu"), to);

export function ipa(text) {
  text = text.replace(/[ѐЀѝЍ]/gu, m => graves[m]).toLowerCase().replace(/\s+/gu, " ");
  const out = [];
  for (let w of text.split(/[\s-]+/u)) {
    let p = "#" + w + "#";
    for (const [re, to] of orthographic) p = sub(p, re, to);
    p = p.replace(/'/g, "%");
    for (const map of charMaps) for (const [k, v] of map) p = p.split(k).join(v);
    p = sub(p, "([aɛiɪuɔ])([ˈˌ])", "$2$1");
    p = sub(p, `(${palatalizableC})([ː]?)([ˈˌ⁀]?)i`, "$1ʲ$2$3i");
    p = sub(p, `(${palatalizableC})([ː]?)j`, "$1ʲ$2");
    p = sub(p, "ʲːj", "ʲː");
    p = sub(p, "st͡sʲ([ː]?)", "sʲt͡sʲ");
    for (const [voiceless, voiced] of voicing) p = sub(p, voiceless + `(${voicedObstruent}+)`, voiced + "$1");
    p = sub(p, "([tdszn])(.)ʲ", "$1ʲ$2ʲ");
    p = sub(p, "([tdsznl])t͡sʲ", "$1ʲt͡sʲ");
    p = sub(p, "([tdsznl])d͡zʲ", "$1ʲd͡zʲ");
    p = sub(p, "t͡s(.)ʲ", "t͡sʲ$1ʲ");
    p = sub(p, "d͡z(.)ʲ", "d͡zʲ$1ʲ");
    p = sub(p, "d͡zt͡sʲ", "d͡zʲt͡sʲ");
    p = sub(p, "t͡sd͡zʲ", "t͡sʲd͡zʲ");
    p = sub(p, "ʒt͡sʲ", "zʲt͡sʲ");
    p = sub(p, "t͡ʃt͡sʲ", "t͡sʲː");
    p = sub(p, "ʃt͡sʲ", "sʲt͡sʲ");
    p = sub(p, "ʃsʲ", "sʲː");
    p = sub(p, "zʒ", "ʒː");
    p = sub(p, "sʃ", "ʃː");
    p = sub(p, "zt͡ʃ", "ʒt͡ʃ");
    p = sub(p, "zd͡ʒ", "ʒd͡ʒ");
    p = sub(p, "t͡ʒ", "d͡ʒ");
    p = sub(p, "t͡z", "d͡z");
    p = sub(p, "([^aɛiɪuɔ]+)ʲ([^aɛiɪuɔ]+)ʲ([^aɛiɪuɔ]+)ʲ", "$1$2ʲ$3ʲ");
    p = sub(p, "([^ˈˌ⁀])a", "$1ɐ");
    p = sub(p, "([^ˈˌ⁀])u", "$1ʊ");
    p = sub(p, "ɔ([bdzʒɡɦmnlrpftskxʲʃ͡]+)([ˈˌ⁀][uiʊ])", "o$1$2");
    p = sub(p, "([^ˈˌ⁀])[ɛ]", "$1e");
    p = sub(p, "⁀", "");
    p = sub(p, `(${vowelC})ʋ([${consonantNoW}#])`, "$1u̯$2");
    p = sub(p, "ʋ([ˈˌ]?[ɔuoʊbdzʒɡɦmnlr])", "w$1");
    p = sub(p, "ʋ([pftskxʃ])", "ʍ$1");
    p = sub(p, `(${vowelC})j([${consonantNoW}#])`, "$1i̯$2");
    p = sub(p, `#j(${consonantNoWC})`, "#i̯$1");
    p = sub(p, "%", "");
    p = sub(p, `([^#${vowel}]?[ʲː]*)([ˈˌ])`, "$2$1");
    p = sub(p, `([^#${vowel}]͡)([ˈˌ])`, "$2$1");
    p = p.replace(new RegExp(`(.)(ʲ?)(${consonantC})(ʲ?)([ˈˌ])(${consonantC})`, "gu"), (_, a, aj, b, bj, stress, c) =>
      permOnset.has(a + b + c) ? stress + a + aj + b + bj + c
        : permOnset.has(b + c) || c === "j" ? a + aj + stress + b + bj + c
        : a + aj + b + bj + stress + c);
    p = sub(p, `([^#${vowel}]͡)([ˈˌ])(.ʲ?j)`, "$2$1$3");
    p = sub(p, `([^#${vowel}]͡)([ˈˌ])(.ʲ?)`, "$1$3$2");
    p = sub(p, `#([^#${vowel}]+)([ˈˌ])`, "#$2$1");
    p = sub(p, "#([ui]̯)([ˈˌ])", "#$2$1");
    p = sub(p, "ʲ?ːʲ", "ʲː");
    p = sub(p, "l([^ʲ])", "ɫ$1");
    out.push(p);
  }
  return out.join(" ").replace(/#/g, "");
}
