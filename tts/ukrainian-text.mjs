// Supertonic can't read digits in Ukrainian (it makes up other numbers), so they are written out
// before speaking. Only speech changes; the cloud on screen keeps the digits. Grammar is covered for
// the common cases (times, dates, counted things, degrees, percent), not for every case form.
const ones = ["", "один", "два", "три", "чотири", "п'ять", "шість", "сім", "вісім", "дев'ять", "десять", "одинадцять", "дванадцять",
  "тринадцять", "чотирнадцять", "п'ятнадцять", "шістнадцять", "сімнадцять", "вісімнадцять", "дев'ятнадцять"];
const tens = ["", "", "двадцять", "тридцять", "сорок", "п'ятдесят", "шістдесят", "сімдесят", "вісімдесят", "дев'яносто"];
const hundreds = ["", "сто", "двісті", "триста", "чотириста", "п'ятсот", "шістсот", "сімсот", "вісімсот", "дев'ятсот"];
const feminine = { "один": "одна", "два": "дві" };

// Which of a noun's three counting forms goes with n: 1 градус, 2 градуси, 5 градусів.
export const form = (n, [one, few, many]) => n % 100 >= 11 && n % 100 <= 14 ? many : n % 10 === 1 ? one : n % 10 >= 2 && n % 10 <= 4 ? few : many;

function group(n, female) {
  const words = [hundreds[Math.floor(n / 100)]], rest = n % 100;
  if (rest < 20) words.push(ones[rest]); else words.push(tens[Math.floor(rest / 10)], ones[rest % 10]);
  return words.filter(Boolean).map(w => female ? feminine[w] ?? w : w);
}

export function cardinal(n, female = false) {
  if (n === 0) return "нуль";
  const out = [], millions = Math.floor(n / 1e6), thousands = Math.floor(n / 1e3) % 1000;
  if (millions) out.push(...group(millions, false), form(millions, ["мільйон", "мільйони", "мільйонів"]));
  if (thousands) out.push(...group(thousands, true), form(thousands, ["тисяча", "тисячі", "тисяч"]));
  out.push(...group(n % 1000, female));
  return out.join(" ");
}

const spoken = (digits, female) => digits.length > 9 || /^0\d/.test(digits)
  ? [...digits].map(d => cardinal(Number(d))).join(" ") : cardinal(Number(digits), female);

const dayWords = ["", "перше", "друге", "третє", "четверте", "п'яте", "шосте", "сьоме", "восьме", "дев'яте", "десяте", "одинадцяте", "дванадцяте",
  "тринадцяте", "чотирнадцяте", "п'ятнадцяте", "шістнадцяте", "сімнадцяте", "вісімнадцяте", "дев'ятнадцяте", "двадцяте"];
const day = n => n <= 20 ? dayWords[n] : n === 30 ? "тридцяте" : n < 30 ? `двадцять ${dayWords[n - 20]}` : `тридцять ${dayWords[n - 30]}`;
const months = "січня|лютого|березня|квітня|травня|червня|липня|серпня|вересня|жовтня|листопада|грудня";
// 2026 -> "дві тисячі двадцять шостого": the day's word with the genitive ending.
const year = n => {
  const rest = n % 100;
  if (n < 2001 || n > 2099 || rest === 0) return cardinal(n);
  const last = rest <= 20 || rest % 10 === 0 ? rest : rest % 10;
  const round = { 30: "тридцяте", 40: "сорокове", 50: "п'ятдесяте", 60: "шістдесяте", 70: "сімдесяте", 80: "вісімдесяте", 90: "дев'яносте" };
  const ordinal = (round[last] ?? dayWords[last]).replace(/є$/, "ього").replace(/е$/, "ого");
  return ["дві тисячі", last === rest ? "" : tens[Math.floor(rest / 10)], ordinal].filter(Boolean).join(" ");
};

const units = [
  [/°\s?[CС]/, ["градус", "градуси", "градусів"], "градуса"],
  [/%/, ["відсоток", "відсотки", "відсотків"], "відсотка"],
  [/км\/год/, ["кілометр на годину", "кілометри на годину", "кілометрів на годину"], "кілометра на годину"],
];
const number = String.raw`\d+(?:[.,]\d+)?`;

export function speakable(text) {
  let s = String(text);
  s = s.replace(/(\d)[   ](?=\d{3}(?!\d))/g, "$1");                          // 1 000 000
  s = s.replace(/(^|[\s(])[-−](?=\d)/g, "$1мінус ");
  s = s.replace(/(?<![\d:])([01]?\d|2[0-3]):([0-5]\d)(?::[0-5]\d)?(?![\d:])/g, (_, h, m) =>
    `${cardinal(Number(h))} ${m === "00" ? "нуль нуль" : m[0] === "0" ? `нуль ${cardinal(Number(m))}` : cardinal(Number(m))}`);
  s = s.replace(new RegExp(String.raw`(?<![\d.,])([12]?\d|3[01])(?:-?(?:го|е|є))?\s+(${months})(?:\s+((?:19|20)\d\d)(?!\d)(\s+(?:року|р\.))?)?`, "giu"),
    (all, d, month, y) => Number(d) < 1 ? all : `${day(Number(d))} ${month}${y ? ` ${year(Number(y))} року` : ""}`);
  for (const [sign, forms, fraction] of units) {
    s = s.replace(new RegExp(`(${number})\\s?(?:${sign.source})`, "g"), (_, n) => {
      const [whole, part] = n.split(/[.,]/);
      return part ? `${spoken(whole)} і ${spoken(part)} ${fraction}` : `${spoken(whole)} ${form(Number(whole), forms)}`;
    });
  }
  s = s.replace(/(\d+)[.,](\d+)/g, (_, a, b) => `${spoken(a)} і ${spoken(b)}`);
  // Seconds, minutes and hours are feminine; "за 1 секунду" takes "одну".
  s = s.replace(/(\d+)(?=\s+(?:секунд|хвилин|годин|тисяч)(\p{L}*))/gu, (_, n, ending) => {
    const words = spoken(n, true);
    return ending === "у" ? words.replace(/одна$/, "одну") : words;
  });
  return s.replace(/\d+/g, n => spoken(n));
}

// A Ukrainian sentence with English words in it (a meeting's title, a product's name) cut where the language changes,
// so the Ukrainian voice reads the English words in English rather than by Ukrainian letters.
// A word is English when it has Latin letters and no Cyrillic; numbers and signs go with the words around
// them: with English only between two English words ("iOS 26 beta"), else with the Ukrainian (whose digits are spoken).
// Every part is a separate call to the voice, joined with the silence at its ends trimmed (tts/speak.mjs).
export function languageParts(text) {
  const tokens = String(text).split(/(\s+)/).filter(t => t !== "");
  // A number with a unit ("25°C", "5GB", "°C") is a number: it stays with the words around it, so 25 °C is said whole.
  const kind = t => /^\s+$/.test(t) ? "space" : /\p{Script=Cyrillic}/u.test(t) ? "uk" : /[\d°]/u.test(t) ? "none" : /\p{Script=Latin}/u.test(t) ? "en" : "none";
  const kinds = tokens.map(kind);
  const lettered = (i, step) => { for (let j = i + step; j >= 0 && j < kinds.length; j += step) if (kinds[j] === "uk" || kinds[j] === "en") return kinds[j]; return null; };
  const parts = [];
  tokens.forEach((t, i) => {
    let k = kinds[i];
    if (k === "none") k = lettered(i, -1) === "en" && lettered(i, 1) === "en" ? "en" : "uk";
    if (k === "space") { if (parts.length) parts[parts.length - 1].text += t; return; }
    if (parts.length && parts[parts.length - 1].lang === k) parts[parts.length - 1].text += t;
    else parts.push({ lang: k, text: t });
  });
  return parts.map(p => ({ lang: p.lang, text: p.text.trim() })).filter(p => p.text);
}
