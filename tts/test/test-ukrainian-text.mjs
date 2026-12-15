// node tts/test/test-ukrainian-text.mjs
import { speakable, languageParts } from "../ukrainian-text.mjs";
const cases = [
  ["Зараз 07:46, вівторок, 1 грудня 2026.", "Зараз сім сорок шість, вівторок, перше грудня дві тисячі двадцять шостого року."],
  ["О 09:00 та о 17:05.", "О дев'ять нуль нуль та о сімнадцять нуль п'ять."],
  ["Сьогодні 23 грудня 2030 року.", "Сьогодні двадцять третє грудня дві тисячі тридцятого року."],
  ["31 березня", "тридцять перше березня"],
  ["Ти мене знайшов за 1 секунду!", "Ти мене знайшов за одну секунду!"],
  ["за 2 секунди", "за дві секунди"], ["за 12 секунд", "за дванадцять секунд"], ["21 хвилина", "двадцять одна хвилина"],
  ["Lviv: 13.2 °C, вітер 5 км/год.", "Lviv: тринадцять і два градуса, вітер п'ять кілометрів на годину."],
  ["-1 °C і 22°C", "мінус один градус і двадцять два градуси"],
  ["Заряд 45%.", "Заряд сорок п'ять відсотків."],
  ["Це 1 000 000 і 2 345.", "Це один мільйон і дві тисячі триста сорок п'ять."],
  ["Код 007.", "Код нуль нуль сім."],
  ["Без чисел.", "Без чисел."],
];
let wrong = 0;
for (const [text, want] of cases) { const got = speakable(text); if (got !== want) { wrong++; console.log("FAIL", text, "\n  got ", got, "\n  want", want); } }
const left = ["5 з 10, 100-річчя, 3.14159, 12345678901, 24/7, 8:30-9:15"].map(speakable)[0];
if (/\d/.test(left)) { wrong++; console.log("FAIL digits left:", left); }
// English words inside Ukrainian go to the English voice; numbers between Ukrainian words stay Ukrainian (2026-12-10).
const parts = t => languageParts(t).map(p => `${p.lang}:${p.text}`).join(" | ");
const mixed = [
  ["О 10:00 у тебе Daily standup, а потім Design review з командою.", "uk:О 10:00 у тебе | en:Daily standup, | uk:а потім | en:Design review | uk:з командою."],
  ["Оновлення iOS 26 beta вже вийшло.", "uk:Оновлення | en:iOS 26 beta | uk:вже вийшло."],
  ["Зустріч Zoom о 15:30.", "uk:Зустріч | en:Zoom | uk:о 15:30."],
  ["Сьогодні Standup 2 рази.", "uk:Сьогодні | en:Standup | uk:2 рази."],
  ["Надворі 25°C, а завтра -3 °C.", "uk:Надворі 25°C, а завтра -3 °C."],
  ["Без англійських слів.", "uk:Без англійських слів."],
];
for (const [text, want] of mixed) { const got = parts(text); if (got !== want) { wrong++; console.log("FAIL", text, "\n  got ", got, "\n  want", want); } }
const total = cases.length + 1 + mixed.length;
console.log(`${total - wrong} of ${total} ok`);
process.exit(wrong ? 1 : 0);
