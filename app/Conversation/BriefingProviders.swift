import Foundation

// A pointer to delivered evidence, never a copy of the spoken words.
enum TopicReference: Equatable {
    case board, calendar, reminders, news([Int]), connector(String), topic(String)

    var hint: String {
        switch self {
        case .board: return "Open stickers. For details call board_list and filter to open stickers."
        case .calendar: return "Calendar. Use calendar_events for details."
        case .reminders: return "Due reminders. Use reminders_list for details."
        case .news(let numbers):
            return "Followed updates. Use follows news for details, up to ten IDs per lookup. Covered IDs: " +
                numbers.map(String.init).joined(separator: ",")
        case .connector(let category): return category + " updates. Check the relevant connector for details."
        case .topic(let name): return name
        }
    }

    static func daytime(_ items: [Fact]) -> Self? {
        guard let first = items.first else { return nil }
        if first.stickerId != nil { return .board }
        switch first.category {
        case "feed", "topic": return .news(items.filter { $0.category == "feed" || $0.category == "topic" }.map(\.n))
        case "calendar": return .calendar
        case "task", "mail", "connector": return .connector(first.category)
        default: return .topic(first.category)
        }
    }
}

enum Preparation: String { case preparing, ready, empty, unavailable, timedOut }

struct DeliveredTopic {
    let at: Date
    let reference: TopicReference
    let providerID: String
    let deliveredIDs: [Int]
    var available: @MainActor () -> Bool = { true }
}

struct ConnectorCount {
    let key: String
    let revision: Int
    let value: Int?
    var timedOut = false
}

typealias EarlyBriefing = (day: String, thisDay: (days: [String], events: [String])?, weather: String?,
                           scope: WeatherCapability.Scope?, counted: [String: ConnectorCount])

// Providers contribute evidence. The host owns ordering, visibility and playback.
struct BriefingProvider {
    let id: String
    let name: String
    let collect: @MainActor (Model, BriefingTopic, Date, EarlyBriefing) async -> [MorningPart]

    static let builtIns: [Self] = [
        Self(id:"today", name:"This day") { _, topic, now, early in
            guard let day = early.thisDay else { return [] }
            var parts = [MorningPart(topic: topic.name, text: Model.thisDayWords((day.days, []), now: now))]
            if !day.events.isEmpty {
                parts.append(MorningPart(topic: topic.name, text: "Events: " + day.events.joined(separator: "; ") + "."))
            }
            return parts
        },
        Self(id:"stickers", name:"Stickers") { host, topic, now, _ in
            guard Model.stickersToClaude, host.boardCapability.ready(), !host.boardMemory.quiet(on: now) else { return [] }
            let today = BoardMemory.dayKey(now)
            let cards = host.boardCapability.cards(), open = cards.filter { $0.state != "resolved" }
            guard !open.isEmpty else { return [] }
            let overdue = open.filter { $0.outdated(today: today) }.count, due = open.filter { $0.due == today }.count
            let active = open.filter { $0.state == "active" }.count, resolved = cards.count - open.count
            let counts = Language.pick("Open stickers: \(open.count), including \(active) in progress. Overdue: \(overdue). Due today: \(due). Resolved: \(resolved).",
                                       "Відкритих стікерів: \(open.count), з них у роботі: \(active). Прострочено: \(overdue). На сьогодні: \(due). Завершено: \(resolved).")
            let ids = Set(open.map(\.id))
            let numbers = host.waitingFacts(now: now).filter { $0.stickerId.map(ids.contains) == true }.map(\.n)
            return [MorningPart(topic: topic.name, text: counts, numbers: numbers, reference: .board)]
        },
        Self(id:"meetings", name:"Meetings") { host, topic, now, _ in
            guard let comingUp = host.agenda.comingUp, let day = Calendar.current.dateInterval(of: .day, for: now) else { return [] }
            let meetings = await comingUp(day.start, day.end).meetings.filter { $0.start > now }
            guard let first = meetings.min(by: { $0.start < $1.start }) else { return [] }
            let time = Model.hourMinute.string(from: first.start)
            let text = Language.pick("Meetings today: \(meetings.count), the first at \(time).",
                                     "Зустрічей сьогодні: \(meetings.count), перша о \(time).")
            return [MorningPart(topic: topic.name, text: text, reference: .calendar)]
        },
        Self(id:"reminders", name:"Reminders") { host, topic, now, _ in
            guard let end = Calendar.current.dateInterval(of: .day, for: now)?.end,
                  let n = await host.agenda.remindersDue?(end), n > 0 else { return [] }
            let text = Language.pick("Reminders due today or overdue: \(n).", "Нагадувань на сьогодні або прострочених: \(n).")
            return [MorningPart(topic: topic.name, text: text, reference: .reminders)]
        },
        Self(id:"birthdays", name:"Birthdays") { host, topic, now, _ in
            guard let n = host.agenda.birthdaysToday?(now), n > 0 else { return [] }
            return [MorningPart(topic: topic.name, text: Language.pick("Birthdays today: \(n), in the calendar.", "Днів народження сьогодні в календарі: \(n)."), reference: .calendar)]
        },
        Self(id:"weather", name:"Weather") { host, topic, _, early in
            guard let part = host.weatherCapability.topic(topic.name, text: early.weather, scope: early.scope) else { return [] }
            return [part]
        },
        Self(id:"news", name:"Followed news") { host, topic, now, _ in
            let waiting = host.waitingFacts(now: now)
            let news = waiting.filter { $0.category == "feed" || $0.category == "topic" }
            var parts = news.isEmpty ? [] : [host.newsPart(news, topic: topic.name)]
            for kind in ["task", "mail", "connector"] {
                let group = waiting.filter { $0.category == kind }
                guard !group.isEmpty else { continue }
                parts.append(MorningPart(topic: topic.name, text: "Private count only. Category \(kind), total \(group.count).",
                                         numbers: group.map(\.n), reference: .connector(kind)))
            }
            return parts
        }
    ]

    @MainActor static func custom(_ host: Model, _ topic: BriefingTopic, _ early: EarlyBriefing) -> MorningPart {
        guard let via = topic.connector else {
            return MorningPart(topic: topic.name, text: "On the user's list, to look at with your tools: \(topic.name): \(topic.about).")
        }
        let key = Connectors.usable(via, in: host.connectors)?.key
        let snapshot = early.counted[topic.id]
        let count = snapshot.flatMap { entry in
            entry.key == key && host.connectorRevisions[entry.key, default: 0] == entry.revision ? entry.value : nil
        }
        let text = count.map { "\(topic.name): \($0) (\(topic.about), counted through \(via))." } ?? "\(topic.name): couldn't be counted through \(via) this morning." + (snapshot?.timedOut == true ? " Timed out." : "")
        return MorningPart(topic: topic.name, text: text, reference: .connector(via), available: { [weak host] in
            guard let host else { return false }
            guard let snapshot, count != nil else { return true }
            return host.connectorRevisions[snapshot.key, default: 0] == snapshot.revision &&
                Connectors.usable(via, in: host.connectors)?.key == snapshot.key
        })
    }
}
