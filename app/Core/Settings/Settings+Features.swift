// The Features category of the Settings tab: what it does day to day.
import SwiftUI

extension SettingsView {
    // What it does day to day.
    @ViewBuilder var features: some View {
        category("Features", "Функції", key: "features") {
            Toggle(Language.pick("Offer help with new screenshots", "Пропонувати допомогу зі знімками екрана"), isOn: $screenshotOffers)
                .help(tip("Nothing is sent unless you accept.", "Без вашої згоди нічого не надсилається."))
            Picker(Language.pick("Model for looks at the screen", "Модель для погляду на екран"), selection: $lookModel) { Text("Sonnet").tag("sonnet"); Text("Opus").tag("opus") }
                .pickerStyle(.segmented)
                .help(tip("When you ask, it looks about for half a second (Esc calls it off), then the picture goes to Claude Code and this model, which answers and marks it up on the screen. A look in a turn of its own asks with a card showing the picture. Opus sees more, takes longer and uses more of your plan.",
                          "Коли ви просите, він півсекунди роздивляється (Esc скасовує), потім знімок іде до Claude Code і цієї моделі, яка відповідає й позначає на екрані. Погляд у його власному ході питає карткою зі знімком. Opus бачить більше, працює довше й витрачає більше з вашого плану."))
            Toggle(Language.pick("Hear what the Mac plays when I ask", "Чути, що грає Mac, коли прошу"), isOn: Binding(get: { hearMac }, set: { hearMac = $0; model.macSound.set(on: $0); model.send(["type": "hears", "on": $0]) }))
                .help(tip("Keeps the last 30 seconds of the Mac's own sound in memory, never on disk: captured while another app plays, kept until it is 30 seconds old. When you ask (\"what did he just say?\"), it listens for half a second (Esc calls it off), then Whisper on this Mac writes the sound down and only the words go to Claude. A listen in a turn of its own asks with a card. Not the microphone; its own voice and the apps never pictured are left out. Songs by their words only. macOS asks once for System Audio Recording; Whisper is needed.",
                          "Тримає в пам'яті останні 30 секунд звуку самого Mac, ніколи на диску: записує, поки грає інша програма, і тримає, доки звуку не виповниться 30 секунд. Коли ви просите («що він щойно сказав?»), він півсекунди слухає (Esc скасовує), потім Whisper на цьому Mac записує звук, і до Claude йдуть лише слова. Слухання в його власному ході питає карткою. Не мікрофон; його власний голос і програми, яких не знімають, не чути. Пісні — лише за словами. macOS один раз попросить дозвіл на запис системного звуку; потрібен Whisper."))
            Group {
                // Apps never pictured: left out of every look, their controls never read.
                DisclosureGroup(Language.pick("Never pictured or heard (\(privateApps.list.count) apps)", "Ніколи не знімати й не слухати (\(privateApps.list.count) програм)")) {
                    ForEach(privateApps.list, id: \.self) { id in
                        LabeledContent { Button(Language.pick("Remove", "Прибрати")) { privateApps.save(privateApps.list.filter { $0 != id }) } } label: { Text(verbatim: PrivateApps.name(id)) }
                    }
                    Menu(Language.pick("Add an open app", "Додати відкриту програму")) {
                        ForEach(PrivateApps.running(except: privateApps.list), id: \.id) { app in
                            Button { privateApps.save(privateApps.list + [app.id]) } label: { Text(verbatim: app.name) }
                        }
                    }
                }
                .help(tip("These apps are excluded from ordinary looks and audio. For supported messaging apps, two clicks let you preview one window and send that picture once. Password managers stay hidden.",
                          "Ці програми приховано під час звичайного перегляду й запису звуку. Для підтримуваних месенджерів можна двома натисканнями переглянути одне вікно й надіслати знімок один раз. Менеджери паролів залишаються прихованими."))
            }
            Group { subhead(Language.pick("Stickers", "Стікери"))
                Toggle(Language.pick("Stickers go to Claude", "Стікери йдуть до Claude"), isOn: Binding(get: { boardReminders != "off" }, set: { boardReminders = $0 ? "on" : "off" }))
                    .help(tip("On: Claude sees your stickers' titles with your requests, in the morning briefing and in what waits to be told, and its looks remind you of them when it judges best. Off: no sticker's title goes to Claude. \"Not now\", \"quiet today\" and \"remind me less\" work in words.",
                              "Увімкнено: Claude бачить назви ваших стікерів у запитах, ранковому огляді й у тому, що чекає, і нагадує про них, коли вважає за краще. Вимкнено: жодна назва стікера не йде до Claude. «Не зараз», «сьогодні тихо» й «нагадуй рідше» працюють словами."))
                Button(Language.pick("Put them on this desktop", "Перенести сюди")) { NotificationCenter.default.post(name: .boardHere, object: nil) }
            }
            // Games: each game's own options, not the character's.
            Group { subhead(Language.pick("Games", "Ігри"))
                Toggle(Language.pick("Hide and seek: also behind lines on the screen", "Хованки: також за лініями на екрані"), isOn: Binding(get: { peekAtScreen }, set: { peekAtScreen = $0; if $0 { ScreenLook.ask() } }))
                    .help(tip("Needs Screen Recording access. Pictures are taken only during a game and never saved or sent.", "Потрібен доступ «Запис екрана». Знімки робляться лише під час гри, не зберігаються й не надсилаються."))
            }
            ForEach(model.watches) { w in
                LabeledContent(w.title) { Button(Language.pick("Stop watching", "Не стежити")) { model.stopWatch(w.id) } }
            }
            Picker(Language.pick("Maps", "Карти"), selection: $maps) {
                Text("Google Maps").tag("google")
                Text("Apple Maps").tag("apple")
            }
            .pickerStyle(.segmented)
            .help(tip("Only Google Maps has Street View. To find a place, its name goes to Wikipedia, then Apple's map search if needed, and to the map you choose.", "Перегляд вулиць є лише в Google Maps. Щоб знайти місце, його назва йде у Вікіпедію, за потреби в пошук карт Apple, і в обрану карту."))
        }
    }
}
