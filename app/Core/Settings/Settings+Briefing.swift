// The Briefing tab: the morning briefing's time and topics.
import SwiftUI

extension SettingsView {
    // The morning briefing: when it comes, and its topics in order, each with a switch; the user's own
    // topics are added by asking it, and removed here.
    var briefingTab: some View {
        let topics = { _ = briefingTopicsKept; _ = weatherLooks; return Model.briefingTopics }()
        return SwiftUI.Form {
            Section {
                Toggle(Language.pick("When my day starts", "Коли починається мій день"), isOn: $boardMorning)
                    .help(tip("After your first words to it each day, it gathers the topics below and tells them when ready, one topic at a time; if you are talking with it then, it waits a moment. Calls and focus hold it.", "Після ваших перших слів до нього щодня він збирає теми нижче й розповідає, щойно готово, по одній темі; якщо ви саме з ним розмовляєте, трохи зачекає. Дзвінки й фокус його притримують."))
            } header: { Text(Language.pick("Morning briefing", "Ранковий огляд")).font(.headline) }
            Section {
                ForEach(topics, id: \.id) { topic in
                    HStack {
                        // Dragged onto another topic, it takes that topic's place.
                        Image(systemName: "line.3.horizontal").foregroundStyle(.secondary)
                            .help(tip("Drag to move it earlier or later in the briefing", "Перетягніть, щоб перемістити раніше чи пізніше в огляді"))
                        Toggle(isOn: Binding(get: { topic.on }, set: { on in var t = Model.briefingTopics; if let k = t.firstIndex(where: { $0.id == topic.id }) { t[k].on = on; Model.briefingTopics = t } })) {
                            Text(verbatim: topic.own ? topic.name : Self.topicName(topic.id))
                            Text(verbatim: topic.own ? topic.about : Self.topicNote(topic.id))
                            if topic.id == "weather" {
                                Text(verbatim: weatherLocation.isEmpty
                                    ? Language.pick("Ask Buddy to save a city for weather.", "Попросіть зберегти місто для погоди.")
                                    : Language.pick("Saved city: ", "Збережене місто: ") + weatherLocation)
                            }
                        }
                        Spacer()
                        if topic.own {
                            Button(Language.pick("Remove", "Прибрати")) { Model.briefingTopics = Model.briefingTopics.filter { $0.id != topic.id } }
                        }
                    }
                    .contentShape(Rectangle())
                    .draggable(topic.id)
                    .dropDestination(for: String.self) { ids, _ in
                        guard let id = ids.first, id != topic.id else { return false }
                        Model.briefingTopics = Model.movedTopic(Model.briefingTopics, id: id, to: topic.id); return true
                    }
                }
                status(Language.pick("Ask it to add a topic of your own, like \"add my GitHub pull requests to the briefing\".", "Попросіть його додати свою тему, наприклад «додай мої pull requests з GitHub до огляду»."))
            } header: { Text(Language.pick("Topics, in order", "Теми, по черзі")).font(.headline) }
        }
        .formStyle(.grouped)
        .modifier(Fitted())
    }
    static func topicName(_ id: String) -> String {
        switch id {
        case "today": Language.pick("This day", "Цей день")
        case "stickers": Language.pick("Stickers", "Стікери")
        case "meetings": Language.pick("Meetings", "Зустрічі")
        case "reminders": Language.pick("Reminders", "Нагадування")
        case "birthdays": Language.pick("Birthdays", "Дні народження")
        case "news": Language.pick("Followed news", "Новини підписок")
        case "weather": Language.pick("Weather", "Погода")
        default: id
        }
    }
    static func topicNote(_ id: String) -> String {
        switch id {
        case "today": Language.pick("The date, today's international days and an event from history, from Wikipedia (only the date goes there)", "Дата, сьогоднішні міжнародні дні й подія з історії, з Вікіпедії (туди йде лише дата)")
        case "stickers": Language.pick("Open, overdue and due today", "Відкриті, прострочені й на сьогодні")
        case "meetings": Language.pick("How many are left today, and when the first starts", "Скільки ще сьогодні, і коли перша")
        case "reminders": Language.pick("Due today or overdue (a count)", "На сьогодні чи прострочені (кількість)")
        case "birthdays": Language.pick("From the Birthdays calendar (a count)", "З календаря «Дні народження» (кількість)")
        case "news": Language.pick("Waiting feed, topic and connector updates by source", "Оновлення підписок, тем і сервісів за джерелами")
        case "weather": Language.pick("Shared by briefings and scenes. Uses Apple Maps and Open-Meteo.", "Спільна для оглядів і сценок. Використовує Apple Maps та Open-Meteo.")
        default: ""
        }
    }
}
