import AppKit

// The board mutation has its own result. Only the window can confirm
// that Buddy reached the sticker and completed the motion.
enum StickerOutcome {
    case finished(StickerCarry.Kind)
    case interrupted, outOfView, unreachable, stayed(String), unavailable

    var completed: Bool { if case .finished = self { return true }; return false }
    var detail: String {
        switch self {
        case .finished(let kind): return "Sticker action finished (\(kind.rawValue))."
        case .interrupted: return "Board updated. The physical action did not finish. Do not repeat the board change."
        case .outOfView: return "Board updated. The sticker is not in view here, so you stayed where you were."
        case .unreachable: return "The board changed, but the sticker is outside the reachable desktop."
        case .stayed(let why): return "Board updated without carrying or writing. " + why
        case .unavailable: return "No physical action was performed."
        }
    }
}

@MainActor final class BoardCapability {
    var cards: () -> [BoardCard] = { [] }
    var ready: () -> Bool = { true }
    var unseen: () -> String? = { nil }     // why the stickers are not on the screen now
    var frame: (String) -> NSRect? = { _ in nil }
    var refresh: (() -> Void)?
    var perform: ((String, String, Double?, @escaping (StickerOutcome) -> Void) -> Void)?

    func act(_ host: Model, id: Int, args: [String:Any]) {
        let turn = host.turn
        var answered = false
        let reply: (StickerOutcome) -> Void = { [weak host] outcome in
            guard !answered, let host, host.turn == turn else { return }
            answered = true
            // "ok" reports the tool response. The bridge forwards the details
            // even if the separate physical action could not finish.
            host.send(["type":"app_result", "id":id, "ok":true,
                       "physicalCompleted":outcome.completed, "text":outcome.detail])
        }
        guard host.busy, let perform else {
            host.record(["event":"act", "kind":"stays", "scene":host.logName(args["scene"] as? String ?? ""),
                         "why":host.busy ? "no walker" : "the request is over"])
            reply(.unavailable)
            return
        }
        let act = host.actOf(args)
        perform(String((args["sticker"] as? String ?? "").prefix(20)), act.scene, act.seconds, reply)
    }
}

@MainActor final class AgendaCapability {
    var comingUp: ((Date, Date) async -> (meetings: [Meeting], reminders: [DueReminder]))?
    var birthdaysToday: ((Date) -> Int?)?
    var remindersDue: ((Date) async -> Int?)?
}
