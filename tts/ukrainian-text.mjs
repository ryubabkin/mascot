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
  [/(?:kg|кг)(?![A-Za-zА-Яа-я])/, ["кілограм", "кілограми", "кілограмів"], "кілограма"],
  [/°\s?[CС]/, ["градус", "градуси", "градусів"], "градуса"],
  [/%/, ["відсоток", "відсотки", "відсотків"], "відсотка"],
  [/км\/год|km\/h/, ["кілометр на годину", "кілометри на годину", "кілометрів на годину"], "кілометра на годину"],
  [/(?:km|км)(?![A-Za-zА-Яа-я/])/, ["кілометр", "кілометри", "кілометрів"], "кілометра"],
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

// A single '?' often sounds like a period in Supertonic Ukrainian.
// Strengthen the cue only for polar questions, on the synthesis copy.
// Open questions already carry their focus in the question word.
const wh = /^(?:(?:а|і|й|то|ну|та|але|про|на|у|в|з|із|до|для|від|за|о|об|по|через|над|під|перед|між|без)\s+)*(?:що|чого|чому|чим|чім|хто|кого|кому|ким|кім|де|куди|звідки|звідкіля|коли|доки|відколи|як|навіщо|нащо|скільки|скількох|скільком|скількома|наскільки|яка|яке|які|який|яку|яко[їю]|яки[мх]|якими|яко(?:го|му)|котр\p{L}+|чи[йяєї]|чиї\p{L}+|чийого|чиєму)(?!\p{L})/u;
export function supertonicQuestions(text, voice) {
  return text.replace(/([^.!?…\n]+)\?(?![?!.…])/gu, (original, clause) => {
    const words = clause.toLowerCase().replace(/\u0301/g, "").replace(/^[^\p{L}]+/u, "");
    if (!/[а-яґєії]/u.test(words) || wh.test(words)) return original;
    // F1 often drops the rise on a final stop. Leave a short release
    // after that consonant, without changing any displayed punctuation.
    const release = voice === "F1" && /[бпвгґдткхфжзцчшщс]$/u.test(words);
    return original + (release ? "?…" : "?");
  });
}
