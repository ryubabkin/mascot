// The quick lane's lines: what the helper says after a quick action the judge was sure of. The judge itself
// (runQuick, judgeWake) works on the conversation's state and stays in createBridge (bridge.mjs); its questions are in jev.mjs.
import { occasionOf, pickLine } from "./lines.mjs";
import { quickLane } from "./mac-tools.mjs";

// The quick lane's plain lines, until the character has written its own (6.4, lines.mjs).
const quickWords = {
  en: { volume: { up: "Louder.", down: "Quieter.", mute: "Muted.", unmute: "Sound's back." }, playback: { pause: "Paused.", resume: "Playing.", next: "Next one.", previous: "Going back." }, timer_start: v => `Timer set for ${v} minute${v === "1" ? "" : "s"}.` },
  uk: { volume: { up: "Голосніше.", down: "Тихіше.", mute: "Звук вимкнено.", unmute: "Звук повернувся." }, playback: { pause: "Пауза.", resume: "Граю далі.", next: "Наступний.", previous: "Повертаюся." }, timer_start: v => `Таймер на ${v} хв.` },
};
export function quickLine(d, language, stored = null) {
  const own = pickLine(stored, occasionOf(d, quickLane), language, d.value ?? "");
  if (own) return own;
  const words = quickWords[language === "uk" ? "uk" : "en"][d.name];
  return typeof words === "function" ? words(d.value) : words?.[d.value] ?? (language === "uk" ? "Готово." : "Done.");
}
export function timeLine(language, now = new Date(), stored = null) {
  const t = now.toLocaleTimeString(language === "uk" ? "uk-UA" : "en-GB", { hour: "2-digit", minute: "2-digit" });
  return pickLine(stored, "time", language, t) ?? (language === "uk" ? `Зараз ${t}.` : `It's ${t}.`);
}
