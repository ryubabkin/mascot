// HolosTTS's Ukrainian front end: the ported phonetics against the original package's own output, the stress
// dictionary and model, and the voice itself when it is installed. Usage: node test/test-holos.mjs
import { models, voicePath } from "../models.mjs";
import { existsSync } from "node:fs";
import { fileURLToPath } from "node:url";
import { ipa } from "../holos/ipa-uk.mjs";
let failures = 0;
const check = (name, pass, extra = {}) => { if (!pass) failures++; console.log(JSON.stringify({ test: name, pass: Boolean(pass), ...extra })); };
check("voices: kept outside the project (the data folder's voices/, or CA_VOICES)", !models.startsWith(fileURLToPath(new URL("../..", import.meta.url)))
  && (process.env.CA_VOICES ? models === process.env.CA_VOICES : /\/Library\/Application Support\/Buddy\/(Models\/)?voices$/.test(models)), { models });
// Pairs written by the Python ipa-uk package: the port must give exactly the same.
const cases = [["розрекламо́вувану", "rɔzrekɫɐˈmɔwʊʋɐnʊ"], ["поперекру́чувався", "pɔpereˈkrut͡ʃʊʋɐu̯sʲɐ"], ["малопереко́нливого", "mɐɫɔpereˈkɔnɫɪwɔɦɔ"], ["косторі́зальнім", "kɔstoˈrʲizɐlʲnʲim"], ["завиту́шці", "zɐʋɪˈtusʲt͡sʲi"], ["окро́питесь", "ɔˈkrɔpɪtesʲ"], ["споможи́сь", "spɔmɔˈʒɪsʲ"], ["трансгресува́ло", "trɐnzɦresʊˈʋaɫɔ"], ["сара́тськими", "sɐˈrat͡sʲkɪmɪ"], ["шпигну́ла", "ʃpɪɦˈnuɫɐ"], ["стве́рдлій", "ˈstʋɛrdʲlʲii̯"], ["нечистокро́вних", "net͡ʃɪstɔˈkrɔu̯nɪx"], ["Мазурке́вичеві", "mɐzʊrˈkɛʋɪt͡ʃeʋʲi"], ["меа́ндрової", "meˈandrɔwɔji"], ["обго́леного", "ɔbˈɦɔɫenɔɦɔ"], ["не́бізькою", "ˈnɛbʲizʲkɔjʊ"], ["деря́бою", "deˈrʲabɔjʊ"], ["осцилографува́ння", "ɔst͡sɪɫɔɦrɐfʊˈʋanʲːɐ"], ["Єлиза́рових", "jeɫɪˈzarɔʋɪx"], ["витира́ємось", "ʋɪtɪˈrajemɔsʲ"], ["індексу́йте", "indekˈsui̯te"], ["обго́втався", "ɔbˈɦɔu̯tɐu̯sʲɐ"], ["жо́вен", "ˈʒɔʋen"], ["допильнува́в", "dɔpɪlʲnʊˈʋau̯"], ["ви́ганило", "ˈʋɪɦɐnɪɫɔ"], ["хісну́ємся", "xʲisˈnujemsʲɐ"], ["однофа́зний", "ɔdnɔˈfaznɪi̯"], ["газонебезпе́чна", "ɦɐzɔnebezˈpɛt͡ʃnɐ"], ["поти́катися", "pɔˈtɪkɐtɪsʲɐ"], ["повиштри́кувавши", "pɔʋɪʃˈtrɪkʊʋɐu̯ʃɪ"], ["фальцю́ючи", "fɐlʲˈt͡sʲujʊt͡ʃɪ"], ["семипі́льне", "semɪˈpʲilʲne"], ["зажи́нів", "zɐˈʒɪnʲiu̯"], ["замазу́хами", "zɐmɐˈzuxɐmɪ"], ["буду́ємося", "bʊˈdujemɔsʲɐ"], ["осла́блюватимете", "ɔsˈɫablʲʊʋɐtɪmete"], ["пульпозливно́му", "pʊlʲpɔzɫɪu̯ˈnɔmʊ"], ["оточа́лися", "ɔtɔˈt͡ʃaɫɪsʲɐ"], ["тра́чок", "ˈtrat͡ʃɔk"], ["агіографі́чного", "ɐɦʲiɔɦrɐˈfʲit͡ʃnɔɦɔ"], ["підпру́гою", "pʲidˈpruɦɔjʊ"], ["любкове́цьку", "lʲʊbkɔˈʋɛt͡sʲkʊ"], ["обнесі́мось", "ɔbneˈsʲimɔsʲ"], ["довба́льниках", "dɔu̯ˈbalʲnɪkɐx"], ["госпіталізо́ваними", "ɦɔsʲpʲitɐlʲiˈzɔʋɐnɪmɪ"], ["тра́влення", "ˈtrau̯ɫenʲːɐ"], ["розформу́ю", "rɔzforˈmujʊ"], ["прожа́рюватимеш", "prɔˈʒarʲʊʋɐtɪmeʃ"], ["щурі́ї", "ʃt͡ʃʊˈrʲiji"], ["шинкарю́єте", "ʃɪnkɐˈrʲujete"], ["о́блітку", "ˈɔblʲitkʊ"], ["знева́жуватимеш", "zneˈʋaʒʊʋɐtɪmeʃ"], ["потеслю́єм", "pɔtesʲˈlʲujem"], ["полігісте́рами", "pɔlʲiɦʲiˈstɛrɐmɪ"], ["ме́цо-сопра́новому", "ˈmɛt͡sɔ sɔˈpranɔwɔmʊ"], ["застосо́вному", "zɐstɔˈsɔu̯nɔmʊ"], ["упрозо́рюватиметеся", "ʊprɔˈzɔrʲʊʋɐtɪmetesʲɐ"], ["мікропри́лади", "mʲikrɔˈprɪɫɐdɪ"], ["одшу́кувати", "od͡ʒˈʃukʊʋɐtɪ"], ["сколоті́мо", "skɔɫoˈtʲimɔ"], ["Приві́т! Я́ тві́й помічни́к.", "prɪˈʋʲit! ˈja ˈtʲʋʲii̯ pɔmʲit͡ʃˈnɪk."], ["Сього́дні у́ тебе́ три́ зу́стрічі, і́ пе́рша почне́ться че́рез де́сять хвили́н.", "sʲɔˈɦɔdʲnʲi ˈu teˈbɛ ˈtrɪ ˈzustʲrʲit͡ʃʲi, ˈi ˈpɛrʃɐ pɔt͡ʃˈnɛt͡sʲːɐ ˈt͡ʃɛrez ˈdɛsʲɐtʲ xʋɪˈɫɪn."], ["Відкри́ти календа́р?", "ʋʲidˈkrɪtɪ kɐɫenˈdar?"], ["Ві́тер ду́є з пі́вночі, а́ сне́гу ще́ нема́є.", "ˈʋʲiter ˈduje z ˈpʲiu̯nɔt͡ʃʲi, ˈa ˈsnɛɦʊ ˈʃt͡ʃɛ neˈmaje."], ["Між на́ми дві́ ти́сячі кіло́метрів доро́ги.", "mʲiʒ ˈnamɪ ˈdʲʋʲi ˈtɪsʲɐt͡ʃʲi kʲiˈɫɔmetʲrʲiu̯ dɔˈrɔɦɪ."], ["Він зві́льнився з ро́боти й пої́хав у Льві́в.", "ʋʲin ˈzʲʋʲilʲnɪu̯sʲɐ z ˈrɔbɔtɪ j pɔˈjixɐu̯ ʊ ˈlʲʋʲiʋ."], ["Я́ ж каза́в: не́ ї́ж ці́ я́блука!", "ˈja ʒ kɐˈzaʋ: ˈnɛ ˈjiʒ ˈt͡sʲi ˈjabɫʊkɐ!"], ["Щасти́! Зу́стрінемось за́втра о дру́гій.", "ʃt͡ʃɐˈstɪ! ˈzustʲrʲinemɔsʲ ˈzau̯trɐ ɔ ˈdruɦʲij."]];
const wrong = cases.filter(([w, want]) => ipa(w) !== want);
check("phonetics: the same as the original on " + cases.length + " words and sentences", wrong.length === 0, { wrong: wrong.slice(0, 3) });
const dir = voicePath("holos") + "/", sd = voicePath("stress") + "/";
if (existsSync(sd + "stress.tsv") && existsSync(dir + "decoder.onnx")) {
  const ort = await import("onnxruntime-node");
  const { createStressifier } = await import("../holos/stress-uk.mjs");
  const st = await createStressifier({ dictPath: sd + "stress.tsv", modelPath: sd + "accentor.onnx", vocabPath: sd + "accentor.json", commonPath: sd + "stress-common.json", ort });
  const st1 = await createStressifier({ dictPath: sd + "stress.tsv", modelPath: sd + "accentor.onnx", vocabPath: sd + "accentor.json", commonPath: sd + "stress-common.json", ort, monosyllables: false });
  const A = "́";
  check("sentence capitalization does not turn question words and pronouns into names",
    await st1.stress("Мені? Тобі? Чому? «Коли?»") === "Мені́? Тобі́? Чому́? «Коли́?»"
    && await st1.stress("Ме́ні?") === "Ме́ні?" && await st1.stress("це Тобі") === "це То́бі");
  check("stress: dictionary words", await st.stress("Сьогодні три зустрічі") === "Сього" + A + "дні три" + A + " зу" + A + "стрічі");
  check("stress: a word not in the dictionary still gets one", (await st.stress("Буддібот")).includes(A));
  check("stress: a word with two stresses gets its usual one, and a stress the writer marked is kept", await st.stress("вона") === "вона" + A && await st.stress("за" + A + "мок") === "за" + A + "мок");
  check("stress: no vowel, no stress", await st.stress("км") === "км");
  check("stress for Supertonic: one-syllable words are left unmarked", await st1.stress("Я за обід") === "Я за обі" + A + "д");
  const { loadHolos } = await import("../holos/holos.mjs");
  const h = await loadHolos(dir);
  const rejected = await h.speak("Привіт!", "Speaker_99999").then(() => false, e => e.message === "Unknown Holos voice");
  check("a missing Holos speaker cannot use another preset", rejected);
  const t = performance.now(), { samples, rate } = await h.speak("Привіт! Таймер на десять хвилин.", "Speaker_43");
  const seconds = (performance.now() - t) / 1000;
  check("voice: the chosen preset voices are there, and it speaks faster than real time", ["Speaker_1", "Speaker_43", "Speaker_84"].every(v => h.voices.includes(v)) && samples.length / rate > 1 && seconds < samples.length / rate, { seconds });
} else console.log(JSON.stringify({ test: "HolosTTS not installed (sh setup.sh --holos): only the phonetics were checked", pass: true }));
console.log(JSON.stringify({ failures }));
process.kill(process.pid, "SIGKILL");   // onnxruntime's teardown crashes a normal exit; check.sh reads the "failures" line
