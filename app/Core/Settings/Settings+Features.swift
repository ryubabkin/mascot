// The Features page: what it can do beyond talking. Every feature is one block of the same form: its name, what it does
// in a line, a switch or a button, its own options, and what it sends out, if anything. A new one adds a block here and
// nothing elsewhere in Settings.
import SwiftUI

extension SettingsView {
    @ViewBuilder var featuresPage: some View {
        Section {
            Toggle(isOn: Binding(get: { boardReminders != "off" }, set: { boardReminders = $0 ? "on" : "off" })) {
                label(Language.pick("Let Claude see sticker titles", "Показувати Claude назви стікерів"), Language.pick("Needed for reminders about them.", "Потрібно, щоб він про них нагадував."))
            }
            LabeledContent(Language.pick("Stickers are on another desktop?", "Стікери на іншому робочому столі?")) {
                Button(Language.pick("Bring them here", "Перенести сюди")) { NotificationCenter.default.post(name: .boardHere, object: nil) }
            }
        } header: { Text(Language.pick("Stickers", "Стікери")) }
        Section {
            Picker(selection: $maps) {
                Text("Google Maps").tag("google")
                Text("Apple Maps").tag("apple")
            } label: {
                label(Language.pick("Show places in", "Показувати місця в"), Language.pick("Only Google Maps has Street View.", "Перегляд вулиць є лише в Google Maps."))
            }
            .pickerStyle(.segmented)
        } header: { Text(Language.pick("Maps", "Карти")) }
        Section {
            LabeledContent {
                HStack {
                    TextField("", text: $city.text, prompt: Text(Language.pick("City", "Місто"))).labelsHidden().textFieldStyle(.roundedBorder).frame(width: 150).onSubmit { saveCity() }
                    Button(Language.pick("Save", "Зберегти")) { saveCity() }.disabled(city.checking || city.typed.isEmpty || city.typed == weatherLocation)
                }
            } label: {
                label(Language.pick("Your city", "Ваше місто"), Language.pick("Sent to Apple Maps and Open-Meteo for the forecast.", "Надсилається до Apple Maps і Open-Meteo, щоб отримати прогноз."))
            }
            .onAppear { city.text = weatherLocation }
            .onChange(of: weatherLocation) { city.text = weatherLocation }
            if city.failed { status(Language.pick("No forecast for that city. Check the name and the connection.", "Немає прогнозу для цього міста. Перевірте назву й з’єднання."), problem: true) }
            Toggle(isOn: Binding(get: { weatherLooks }, set: { WeatherCapability.enabled = $0 })) {
                label(Language.pick("Check it by itself", "Перевіряти самостійно"), Language.pick("For the morning briefing and its scenes.", "Для ранкового огляду і його сцен."))
            }
        } header: { Text(Language.pick("Weather", "Погода")) }
        Section {
            Toggle(isOn: Binding(get: { peekAtScreen }, set: { peekAtScreen = $0; if $0 { ScreenLook.ask() } })) {
                label(Language.pick("Hide behind lines on the screen", "Ховатися за лініями на екрані"),
                      Language.pick("In hide and seek. Takes pictures only during the game. Never saved or sent.", "У хованках. Знімає екран лише під час гри. Нічого не зберігає й не надсилає."))
            }
        } header: { Text(Language.pick("Hide and seek", "Хованки")) }
        Section {
            Toggle(isOn: $screenshotOffers) {
                label(Language.pick("Offer help with new screenshots", "Пропонувати допомогу з новими знімками екрана"), Language.pick("Sent only if you accept.", "Надсилаються лише з вашої згоди."))
            }
        } header: { Text(Language.pick("Screenshots", "Знімки екрана")) }
        Section {
            Toggle(isOn: Binding(get: { hearMac }, set: { hearMac = $0; model.macSound.set(on: $0); model.send(["type": "hears", "on": $0]) })) {
                label(Language.pick("Hear what the Mac plays when I ask", "Слухати звук Mac, коли я прошу"),
                      Language.pick("Keeps the last 30 seconds in memory. Claude gets only the words.", "Останні 30 секунд є лише в оперативній пам’яті. Claude отримує тільки слова."))
            }
        } header: { Text(Language.pick("Sound", "Звук")) }
        // Each opens in a window of its own (ToolWindows.swift); asking for one opens it too.
        Section {
            ForEach(ToolWindow.allCases, id: \.self) { tool in
                LabeledContent {
                    Button(Language.pick("Open", "Відкрити")) { model.openTool?(tool, nil) }.disabled(model.presenting || model.sharedHolds)
                } label: { label(tool.title, tool.about) }
            }
        } header: { Text(Language.pick("Tools", "Інструменти")) }
    }
    func saveCity() {
        let name = city.typed
        guard !name.isEmpty, name != weatherLocation, !city.checking else { return }
        city.checking = true; city.failed = false
        Task { city.failed = !(await model.weatherCapability.choose(name, model)); city.checking = false }
    }
    @MainActor final class CityForm: ObservableObject {
        @Published var text = ""
        @Published var checking = false
        @Published var failed = false
        var typed: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    }
}
