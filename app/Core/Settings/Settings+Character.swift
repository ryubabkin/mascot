// The character's category of the Settings tab: name, creature, calling, listening and speaking, behaviour.
import SwiftUI

extension SettingsView {
    // How he is called, how he hears, how he speaks: part of the Buddy category.
    @ViewBuilder private var voiceTab: some View {
        Group { subhead(Language.pick("Calling and listening", "Виклик і слухання"))
            Picker(Language.pick("Call key", "Клавіша виклику"), selection: $callKey) {
                ForEach(CallKey.allCases, id: \.rawValue) { Text($0.name).tag($0.rawValue) }
            }
            .help(tip("Hold the key, speak, let go: it is sent at once. With Space, to type. Other than Fn, with Space the key may also type a space or a special character into the app in front.",
                      "Утримуйте клавішу, говоріть, відпустіть — запит піде одразу. З Пробілом — щоб писати. Окрім Fn, із Пробілом клавіша може також надрукувати пробіл чи спецсимвол у відкритій програмі."))
            Toggle(Language.pick("Always listen for \"Hey \(Persona.name)\"", "Завжди чекати на «\(Persona.nameUk)»"), isOn: Binding(get: { model.wakeEnabled }, set: { model.setWake($0) }))
                .help(tip("Keeps the microphone open: Bluetooth headphones drop to call quality. Double-clicking it always works.", "Тримає мікрофон відкритим: Bluetooth-навушники переходять у режим дзвінка. Подвійне клацання по ньому працює завжди."))
            Picker(Language.pick("Keep listening after a request", "Слухати після запиту"), selection: $followUp) {
                ForEach([10, 30, 60, 120, 300], id: \.self) { Text($0 < 60 ? Language.pick("\($0) seconds", "\($0) с") : Language.pick("\($0 / 60) min", "\($0 / 60) хв")).tag($0) }
            }
            .help(tip("How long it stays in the conversation after a request. With \"Always listen\" on it hears a follow-up without its name meanwhile; off, the microphone opens only when you call it (Fn, a click), so type a follow-up or call again.",
                      "Скільки він лишається в розмові після запиту. З «Завжди чекати» він чує продовження без звертання; вимкнено — мікрофон відкривається, лише коли кличете (Fn, клік), тож напишіть або покличте знову."))
            Toggle(Language.pick("Understand English and Ukrainian (Whisper)", "Розуміти англійську й українську (Whisper)"), isOn: $whisper).disabled(!Whisper.installed)
                .help(Whisper.installed ? tip("Runs on this Mac. Off: only the reply language is heard.", "Працює на цьому Mac. Вимкнено: чує лише мову відповідей.")
                                        : tip("Whisper isn't installed (see docs/install.md): only the reply language is heard.", "Whisper не встановлено (див. docs/install.md): чує лише мову відповідей."))
            Toggle(Language.pick("Start Whisper during pauses (experimental)", "Запускати Whisper під час пауз (експериментально)"), isOn: $earlyWhisper)
                .disabled(!whisper || !Whisper.installed)
                .help(tip("Starts once during a long request. If you continue, Buddy may transcribe twice. Off while holding the call key or saving battery.",
                          "Один ранній запуск під час довгого запиту. Якщо ви продовжите, Buddy може розпізнати запит двічі. Не працює під час утримання клавіші виклику або економії заряду."))
        }
        Group { subhead(Language.pick("Speaking", "Мовлення"))
            Toggle(Language.pick("Speak also when I typed the request", "Говорити й тоді, коли запит написано"), isOn: $speakTyped)
            Picker(Language.pick("Speed", "Швидкість"), selection: Binding(get: { Speaker.speed }, set: { v in Speaker.setSpeed(v, of: CharacterText.chosenId); who.load(keepingDraft: true) })) {
                ForEach([0.9, 1.0, 1.1, 1.2, 1.3, 1.4], id: \.self) { v in Text(v == 1.0 ? Language.pick("Normal", "Звичайна") : String(format: "%.1f×", v)).tag(v) }
            }
            if Language.isUkrainian {
                Picker("Голос", selection: voiceChoice("voiceUk")) {
                    ForEach(Speaker.supertonicVoices, id: \.self) { name in
                        Text("Supertonic \(name)").tag(name == "F2" ? "" : "supertonic:" + name)
                    }
                    if Speaker.holosInstalled {
                        Divider()
                        ForEach(Speaker.holosVoices, id: \.self) { name in
                            Text(Speaker.holosLabel(name)).tag("holos:" + name)
                        }
                    }
                    Divider()
                    Text("Apple Lesya").tag("apple")
                }
                // A change clears the loaded models and previews the selection (voiceChoice). The voice is the character's.
                .help("Голос — свій у кожного персонажа. Обраний одразу каже кілька слів. Він чи вона — за голосом.")
            } else {
                Picker("Voice", selection: voiceChoice("voice")) {
                    ForEach(Speaker.kokoroVoices, id: \.self) { name in
                        Text("Kokoro \(name)").tag(name == "af_heart" ? "" : "kokoro:" + name)
                    }
                    Divider()
                    ForEach(Speaker.voices, id: \.identifier) { v in
                        Text("Apple \(v.name) (\(v.language))" + (v.quality == .default ? "" : v.quality == .premium ? " premium" : " enhanced")).tag(v.identifier)
                    }
                }
                .help("Each character has a voice of its own. A newly chosen one says a few words. He or she follows the voice.")
            }
        }
    }


    // Buddy himself: name, creature, how he is called and speaks, how he behaves. Games have their own options (Features).
    @ViewBuilder var character: some View {
        category(Persona.name, Persona.nameUk, key: "character") {
            // The name in the language chosen above; the other language's name keeps its own setting.
            Group {
                // A field of its own for each character, so nothing typed for one is left in it for another.
                // Saved on Return, and when the field is left (another field, the character picker, closing Settings).
                if Language.isUkrainian { TextField("Ім'я", text: $who.nameUk, onEditingChanged: { if !$0 { saveName() } }).onSubmit { saveName() } }
                else { TextField("Name", text: $who.name, onEditingChanged: { if !$0 { saveName() } }).onSubmit { saveName() } }
            }
            .id(who.id)
            .help(tip("Also how you call it: \"Hey \(Persona.name)\".", "Так його й кличуть: «\(Persona.vocatives(Persona.nameUk).dropFirst().first ?? Persona.nameUk)», «Привіт, \(Persona.vocatives(Persona.nameUk).dropFirst().first ?? Persona.nameUk)»."))
            // Sent when typing is done (Return, or leaving Settings), not on each key: a new name starts a new conversation.
            .onDisappear { saveName() }
            HStack {
                Picker(Language.pick("Character", "Персонаж"), selection: $characterPack) {
                    ForEach(CharacterPack.all) { Text($0.shown).tag($0.id) }
                }
                .id(language)      // its labels in the language chosen
                .onChange(of: characterPack) { saveName(); who.load(); model.characterChanged() }      // its own names and voices come back with it; it says hello in it
                .onAppear { CharacterPack.reload() }      // a character made since shows at once
                .help(tip("Each character does things its own way. New ones are made with the builder.", "Кожен персонаж робить усе по-своєму. Нових створює будівник."))
                TimelineView(.periodic(from: .now, by: 1.0 / 8)) { t in      // a preview of the chosen one, alive
                    // Drawn by the helper from the character's scripts, so it shows once it is the chosen one.
                    FilmView(shapes: CharacterPack.chosen.id == characterPack ? model.filmShapes(for: .idle, at: t.date) : [], spare: 0)
                        .scaleEffect(0.45).frame(width: 80, height: 80)
                }
            }
            Toggle(Language.pick("Eyes follow the pointer", "Очі стежать за вказівником"), isOn: $eyesFollow)
                .help(tip("While it stands by, it looks towards the pointer.", "Коли він нічого не робить, дивиться в бік вказівника."))
            // Who it is, in words: its temper, manner and looks. Its names and voice above are in the same text.
            fold("Who it is", "Хто він", key: "who") {
                VStack(alignment: .leading) {
                    TextEditor(text: Binding(get: { who.text }, set: { who.text = String($0.prefix(CharacterText.longest)) }))
                        .font(.callout).frame(maxWidth: .infinity, minHeight: 120, maxHeight: 220)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(Color.secondary.opacity(0.3)))
                    HStack {
                        Spacer()
                        Button(Language.pick("Back to the original", "Як було спочатку")) { CharacterText.restore(CharacterText.chosenId); who.load(); model.voiceChanged() }
                            .disabled(!who.edited)
                        Button(Language.pick("Save", "Зберегти")) { saveWho { $0.text = who.text }; who.load(); model.sendPersona() }
                            .disabled(who.text == who.saved)
                    }
                }
            }
            .help(tip("Its character in plain words: temper, manner of speaking, what it likes, its looks and when each fits. It is told this at the start of each conversation, and a change at once; {name}, {nameUk}, {creature}, {body} and {gender} are filled in. \"Back to the original\" also undoes its name and voice.",
                      "Його характер простими словами: вдача, манера мови, що він любить, його вбрання і коли яке пасує. Це йому кажуть на початку кожної розмови, а зміну — одразу; {name}, {nameUk}, {creature}, {body} і {gender} підставляються. «Як було спочатку» скасовує й ім'я та голос."))
            // Holiday calendars: the names of today's all-day events in the ticked ones go to its looks.
            fold("Holidays", "Свята", key: "holidays") {
                let calendars = model.macTools.eventCalendars()
                status(calendars.isEmpty ? Language.pick("No calendars to choose from: Calendars access is needed.", "Немає календарів на вибір: потрібен доступ до Календарів.")
                       : Language.pick("Tick only public holiday calendars: the names of a ticked calendar's all-day events today go to Claude at its looks.", "Позначайте лише календарі державних свят: назви подій на весь день із позначеного календаря йдуть до Claude під час його оглядів."))
                ForEach(calendars, id: \.id) { c in
                    Toggle(isOn: Binding(get: { Model.holidayCalendars.contains(c.id) }, set: { on in
                        var ids = Model.holidayCalendars; if on { ids.insert(c.id) } else { ids.remove(c.id) }
                        holidayCalendars = ids.sorted().joined(separator: "\n")
                    })) { Text(verbatim: c.account.isEmpty ? c.title : "\(c.title) (\(c.account))") }
                }
            }
            .help(tip("Tick the calendars of public holidays (such as macOS's Holidays calendar). On a holiday the name of the day goes to Claude at its looks, so it can dress for it; nothing else of these calendars does. Don't tick a calendar of your own.",
                      "Позначте календарі державних свят (як-от календар «Свята» macOS). У свято назва дня йде до Claude під час його оглядів, щоб він міг вбратися; більше нічого з цих календарів. Не позначайте власних календарів."))
            voiceTab
            Group { subhead(Language.pick("Behaviour", "Поведінка"))
                // The one gate for anything unasked (Unasked.swift): calls, focus and a shared screen hold it too.
                LabeledContent(Language.pick("Quiet hours", "Тихі години")) {
                    HStack {
                        Picker("", selection: $quietFrom) { ForEach(0..<24, id: \.self) { Text(String(format: "%02d:00", $0)).tag($0) } }.labelsHidden().frame(width: 80)
                        Text("–")
                        Picker("", selection: $quietTo) { ForEach(0..<24, id: \.self) { Text(String(format: "%02d:00", $0)).tag($0) } }.labelsHidden().frame(width: 80)
                    }
                }
                .onChange(of: quietFrom) { model.sendAllowance() }
                .onChange(of: quietTo) { model.sendAllowance() }
                .help(tip("Nothing unasked in these hours: no reminders of its own, no scenes, no remarks. What it held is mentioned when you next speak to it. The same hours twice: none. Timers and alarms you set still ring.", "У ці години нічого непрошеного: ні власних нагадувань, ні сцен, ні реплік. Притримане він згадає, коли ви наступного разу заговорите. Однакові години: без тихих годин. Ваші таймери й будильники все одно дзвонять."))
                // Its own pace of speaking up when something waits (Queue.swift): shown, never set here; Reset starts it over.
                LabeledContent(Language.pick("Speaks up when something waits", "Говорить, коли є що сказати")) {
                    HStack {
                        Text(Language.pick("about every \(Model.minutesText(pace > 0 ? Model.paceKept(pace) : Model.paceDefault))", "приблизно раз на \(Model.minutesText(pace > 0 ? Model.paceKept(pace) : Model.paceDefault).replacingOccurrences(of: "min", with: "хв"))"))
                            .foregroundStyle(.secondary)
                        Button(Language.pick("Reset", "Скинути")) { pace = 0; model.attention = AttentionHistory(); model.sceneLearning = SceneLearning() }.disabled(pace == 0 && model.attention.isEmpty && model.sceneLearning.isEmpty)
                            .help(Language.pick("Reset the pace and forget this session’s attention signals", "Скинути темп і забути реакції цього сеансу"))
                    }
                }
                .help(tip("Its own choice, from how you take it: more often when you answer or stroke it, less when you shake it or let it be, and more often when much waits. Reset starts again from every 15 minutes.",
                          "Його власний вибір, за тим, як ви його сприймаєте: частіше, коли ви відповідаєте чи гладите, рідше, коли струшуєте чи не зважаєте, і частіше, коли багато чекає. «Скинути» починає знову з 15 хвилин."))
                // The day's allowance for what it does by itself (bridge/allowance.mjs): spread over the hours outside quiet hours.
                Picker(Language.pick("Tokens a day for what it does by itself", "Токенів на день на те, що він робить сам"), selection: $dailyTokens) {
                    ForEach(Model.dailyTokensChoices, id: \.self) { n in Text(Model.groupedTokens(n)).tag(n) }
                }
                .onChange(of: dailyTokens) { model.sendAllowance() }
                .help(tip("Its looks around, the news it looks up for your follows, the checks through your connectors and the scenes it draws by itself. Spread evenly over the hours outside quiet hours, so the morning can't use up the evening. What you ask for is never counted here.",
                          "Його погляди довкола, новини, які він шукає за вашими стеженнями, перевірки через ваші конектори й сцени, які він малює сам. Розподілено рівно на години поза тихими, тож ранок не витратить вечір. Те, що ви просите, сюди не рахується."))
                Toggle(Language.pick("Appear if urgent", "З'являтися, якщо терміново"), isOn: $urgentAppear)
                    .help(tip("In quiet hours, a call or focus, what you asked to be told (a reminder, a meeting, a wake-up, a page it watches) and a warning from macOS it finds urgent still appear: shown under a big \"!\", not spoken. One click closes it. A timer rings as always. Off: wake-ups, pages and its warnings wait until you next speak to it; reminders and meetings come as before.",
                              "У тихі години, під час дзвінка чи фокусу те, про що ви просили сказати (нагадування, зустріч, пробудження, сторінка, яку він стежить), і попередження macOS, яке він вважає терміновим, усе одно з'являються: під великим «!», без голосу. Один клік закриває. Таймер дзвонить як завжди. Вимкнено: пробудження, сторінки та його попередження чекають, доки ви знову звернетеся; нагадування й зустрічі приходять як раніше."))
                Toggle(Language.pick("Hide Buddy while screen sharing", "Ховати Buddy під час показу екрана"), isOn: $model.hideBuddyWhileSharing)
                    .disabled(!ScreenWatch.available)
                Text(Language.pick(
                    !ScreenWatch.available ? "This macOS setup cannot detect screen sharing or recording." :
                        model.hideBuddyWhileSharing ? "Hides Buddy on all displays during detected screen sharing or recording." :
                        "Viewers can see your input, replies, approvals and new drawings. Direct answers can be spoken even in a call. Earlier drawings, stickers and alerts stay hidden.",
                    !ScreenWatch.available ? "Ця система macOS не може виявити показ або запис екрана." :
                        model.hideBuddyWhileSharing ? "Під час виявленого показу або запису екрана Buddy ховається на всіх дисплеях." :
                        "Глядачі бачать ваш текст, відповіді, запити на дозвіл і нові малюнки. Buddy може озвучувати прямі відповіді навіть під час дзвінка. Попередні малюнки, наліпки та сповіщення приховані."
                )).foregroundStyle(.secondary)
            }
        }
    }
}
