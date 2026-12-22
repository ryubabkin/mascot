// Part of the Notifications page: the morning briefing's time and topics.
import SwiftUI

extension SettingsView {
    // The morning briefing: when it comes, and its topics in order, each with a switch; the user's own
    // topics are added by asking it, and removed here.
    @ViewBuilder var briefingSection: some View {
        let topics = { _ = briefingTopicsKept; _ = weatherLooks; return Model.briefingTopics }()
        Section {
            Toggle(isOn: $boardMorning) { label(Language.pick("Morning briefing", "Ранковий огляд"), Language.pick("After your first words of the day.", "Після ваших перших слів за день.")) }
            // Folded, so that what it follows and what waits stay in sight under it.
            if boardMorning { fold("Topics · \(topics.filter(\.on).count)", "Теми · \(topics.filter(\.on).count)", key: "briefingTopics") {
                ForEach(topics, id: \.id) { topic in
                    HStack {
                        // Dragged onto another topic, it takes that topic's place.
                        Image(systemName: "line.3.horizontal").foregroundStyle(.secondary)
                        Toggle(isOn: Binding(get: { topic.on }, set: { on in var t = Model.briefingTopics; if let k = t.firstIndex(where: { $0.id == topic.id }) { t[k].on = on; Model.briefingTopics = t } })) {
                            Text(verbatim: topic.own ? topic.name : Self.topicName(topic.id))
                            Text(verbatim: topic.own ? topic.about : Self.topicNote(topic.id))
                            if topic.id == "weather" {
                                Text(verbatim: weatherLocation.isEmpty
                                    ? Language.pick("Set your city in Features.", "Вкажіть місто в розділі «Можливості».")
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
                status(Language.pick("Drag topics to reorder. Ask for one of your own: \"add my pull requests to the briefing\".", "Перетягуйте теми, щоб змінити порядок. Свою додайте словами: «додай мої pull requests до огляду»."))
            } }
        }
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
        case "today": Language.pick("The date and a bit of history, from Wikipedia", "Дата й трохи історії, з Вікіпедії")
        case "stickers": Language.pick("Open, overdue and due today", "Відкриті, прострочені й на сьогодні")
        case "meetings": Language.pick("How many are left today, and when the first starts", "Скільки ще сьогодні, і коли перша")
        case "reminders": Language.pick("How many are due or overdue", "Скільки на сьогодні чи прострочено")
        case "birthdays": Language.pick("How many, from the Birthdays calendar", "Скільки, з календаря «Дні народження»")
        case "news": Language.pick("What waits to be told, by source", "Що чекає, за джерелами")
        case "weather": Language.pick("From Open-Meteo. Also for its scenes.", "З Open-Meteo. Також для його сцен.")
        default: ""
        }
    }
}
