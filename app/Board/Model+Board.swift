import SwiftUI
import AVFoundation
import Network
import ServiceManagement

// Part of the Model (Model.swift), kept with the rest of its area.
@MainActor extension Model {
    // MARK: The sticky-note board (see BoardMemory.swift). Whether and when to remind of a sticker is its looks' (Queue.swift).
    // "Stickers go to Claude" (Settings; the key keeps its old name, "off" for no): off, no sticker's title goes to a
    // request, the queue or the briefing.
    static var stickersToClaude: Bool { UserDefaults.standard.string(forKey: "boardReminders") != "off" }
    func saveBoardMemory() {
        if let boardMemoryFile { Store.save(boardMemory, to: boardMemoryFile) }
    }
    // Every 20 seconds: what changed on the board; then whether the morning briefing is due (Model+Briefing.swift).
    func watchBoard(now: Date) {
        guard now.timeIntervalSince(boardLooked) >= 20 else { return }
        boardLooked = now
        let before = boardMemory
        // A board not read yet (the vault not there yet at login) is not an empty one: its stickers' memory stays,
        // and the briefing waits for it (unless sticker reminders are off).
        if userPresent() { noteDayStart(now: now) }
        let read = boardCapability.ready()
        if read {
            let cards = boardCapability.cards()
            boardMemory.observe(cards, now: now)
            queueBoard(cards, now: now)
        }
        else { stickerDueUnstarted = [] }      // not known while it can't be read
        if boardMemory != before { saveBoardMemory() }
        watchMorning(now: now, boardReady: read || !Self.stickersToClaude)
    }
    // A note dragged higher or lower on the desktop: the board's file follows (written by the helper).
    func setBoardImportance(_ id: String, _ importance: String) {
        try? connect(); send(["type": "board_set", "id": id, "importance": importance])
    }
    // The assistant's board_reminders tool: put a note off, quiet today, or the user's wish about how often it speaks up.
    func boardRemindersTool(_ args: [String: Any], now: Date = Date()) -> (Bool, String) {
        let action = args["action"] as? String ?? ""
        switch action {
        case "quiet_today": boardMemory.quiet(now: now); saveBoardMemory(); return (true, "No board reminders for the rest of today.")
        case "wish":
            // "Remind me less", "every two hours", "more often today": in the user's sense, for its looks, which set their pace by it.
            // Flat, as a queue's fact is: it can't pose as the look's state.
            let wish = String((args["wish"] as? String ?? "").split(whereSeparator: \.isNewline).joined(separator: " ").replacingOccurrences(of: "|", with: "/").replacingOccurrences(of: ";", with: ",")
                .replacingOccurrences(of: "[", with: "(").replacingOccurrences(of: "]", with: ")").trimmingCharacters(in: .whitespaces).prefix(Self.wishLongest))
            guard !wish.isEmpty else { return (false, "Say the wish in a few words.") }
            paceWish(wish, now: now)
            return (true, "Your looks will be told: \(wish).")
        case "snooze":
            let which = (args["which"] as? String ?? "").lowercased(), cards = boardCapability.cards()
            let found = cards.filter { $0.id == which } + (cards.contains { $0.id == which } ? [] : cards.filter { c in
                let words = which.split { !$0.isLetter && !$0.isNumber }.filter { $0.count >= 2 }
                return !words.isEmpty && words.allSatisfy { c.title.lowercased().contains($0) } })
            guard found.count == 1, let card = found.first else { return (false, found.isEmpty ? "No sticker matches that." : "Several stickers match: say which.") }
            let until = (args["until"] as? String).flatMap(ISO8601DateFormatter.day.date(from:))?.addingTimeInterval(9 * 3600)
                ?? Calendar.current.date(byAdding: .day, value: 1, to: Calendar.current.startOfDay(for: now))!.addingTimeInterval(9 * 3600)
            boardMemory.snooze(card.id, until: until); saveBoardMemory()
            return (true, "\"\(card.title)\" won't be brought up before \(ISO8601DateFormatter.day.string(from: until)).")
        default: return (false, "Unknown action.")
        }
    }
}
