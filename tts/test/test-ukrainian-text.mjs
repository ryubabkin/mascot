// node tts/test/test-ukrainian-text.mjs
import { speakable, supertonicQuestions } from "../ukrainian-text.mjs";
import { ukrainianLetters, letters } from "../english-uk.mjs";
const cases = [
  ["1 kg, 3 км, 5 km/h", "один кілограм, три кілометри, п'ять кілометрів на годину"],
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
const closed = "Тобі́ показа́ти малю́нок?";
if (supertonicQuestions(closed, "F1") !== closed + "?…" ||
    supertonicQuestions(closed, "F2") !== closed + "?" ||
    supertonicQuestions("Яки́й малю́нок?", "F1") !== "Яки́й малю́нок?") {
  console.log("FAIL closed questions"); wrong++;
}
const questions = [
  ["Мені́ продо́вжити?", "Мені́ продо́вжити??"], ["Хо́чеш ще?", "Хо́чеш ще??"],
  ["Готово. Показати?", "Готово. Показати??"], ["«Почати?»", "«Почати??»"],
  ["Як справи? А коли́? Що це?", "Як справи? А коли́? Що це?"],
  ["Чи готовий? До ко́го?", "Чи готовий?? До ко́го?"],
  ["Так?! Справді?? Добре.", "Так?! Справді?? Добре."], ["Ready?", "Ready?"]
];
for (const [input, want] of questions) {
  if (supertonicQuestions(input) !== want) { wrong++; console.log("FAIL question", input); }
}
for (const [text, want] of cases) { const got = speakable(text); if (got !== want) { wrong++; console.log("FAIL", text, "\n  got ", got, "\n  want", want); } }
const left = ["5 з 10, 100-річчя, 3.14159, 12345678901, 24/7, 8:30-9:15"].map(speakable)[0];
if (/\d/.test(left)) { wrong++; console.log("FAIL digits left:", left); }
// English words inside Ukrainian speech are spelled in Ukrainian letters by their English sound, said by the Ukrainian
// voice (2026-12-17; before, they went to its English mode and sounded robotic). Numbers and units were spoken first.
const mixed = [
  ["Новини YouTube і ChatGPT?", "Новини юту́б і чат джі пі ті?"],
  ["AI SDLC та API для Android і Linux", "ей ай ес ді ел сі та ей пі ай для андро́їд і лі́нукс"],
  ["О десятій у тебе Daily standup, а потім Design review.", "О десятій у тебе де́йлі сте́ндап, а потім діза́йн рівю́."],
  ["Відкрий GitHub і Slack.", "Відкрий ґіт хаб і слек."],
  ["Компанія Anthropic випустила нову модель Claude Opus.", "Компанія антро́пік випустила нову модель клод о́пус."],
  ["Claude Code", "клод ко́уд"],
  ["Google Chrome", "ґуґл кро́ум"],
  ["Wi-Fi", "вай-фай"],
  ["Без англійських слів.", "Без англійських слів."],
];
for (const [text, want] of mixed) { const got = await ukrainianLetters(text); if (got !== want) { wrong++; console.log("FAIL", text, "\n  got ", got, "\n  want", want); } }
// A unit's Latin letter is spoken as a unit, not spelled as an English word: speakable() runs first in tts/speak.mjs.
{ const got = await ukrainianLetters(speakable("Надворі 25°C.")); if (got !== "Надворі двадцять п'ять градусів.") { wrong++; console.log("FAIL units before letters:", got); } }
// The stress mark goes on the stressed vowel, past an iotated one ("music"), and never on one syllable.
for (const [ipa, want] of [["mjˈuːzɪk", "мю́зік"], ["slˈæk", "слек"], ["bˈeɪɾə", "бе́йта"], ["ɡˈuːɡəl", "ґуґл"]]) {
  const got = letters(ipa); if (got !== want) { wrong++; console.log("FAIL letters", ipa, got, "want", want); }
}
const total = 1 + questions.length + cases.length + 1 + mixed.length + 1 + 4;
console.log(`${total - wrong} of ${total} ok`);
process.exit(wrong ? 1 : 0);
