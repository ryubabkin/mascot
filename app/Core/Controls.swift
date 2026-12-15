// Simple controls of the Mac (sound, what's playing, dark mode) and the focus companion.
// The controls are a fixed list that only change how the Mac looks and sounds, so they run
// without a click. Anything else, Shortcuts included, goes through Claude and its approvals.
import AppKit
import ApplicationServices


// MARK: - Controls

enum MacControl: Equatable {
    case volumeUp, volumeDown, volume(Int), mute, unmute
    case play, pause, next, previous
    case dark(Bool?)                    // nil switches to the other one

    // The controls Claude's mac_control tool names (assistant/config/lists.json).
    init?(action: String, value: Int?) {
        switch action {
        case "volume_up": self = .volumeUp
        case "volume_down": self = .volumeDown
        case "volume_set": guard let value, (0...100).contains(value) else { return nil }; self = .volume(value)
        case "mute": self = .mute
        case "unmute": self = .unmute
        case "play": self = .play
        case "pause": self = .pause
        case "next": self = .next
        case "previous": self = .previous
        case "dark_on": self = .dark(true)
        case "dark_off": self = .dark(false)
        case "dark_toggle": self = .dark(nil)
        default: return nil
        }
    }

    static let step = 12

    // Does it, and says in a few words what was done.
    @MainActor func perform() async throws -> String {
        switch self {
        case .volumeUp, .volumeDown, .volume:
            let now = Int(try await Self.script("output volume of (get volume settings)"))
            let wanted: Int
            if case .volume(let n) = self { wanted = n }
            else {
                guard let now else { throw Failure(Language.pick("This sound output sets its volume itself.", "Гучність цього пристрою тут не змінюється.")) }
                wanted = max(0, min(100, now + (self == .volumeUp ? Self.step : -Self.step)))
            }
            _ = try await Self.script("set volume output volume \(wanted)" + (self == .volumeDown ? "" : " without output muted"))
            return Language.pick("Volume \(wanted)%", "Гучність \(wanted)%")
        case .mute: _ = try await Self.script("set volume with output muted"); return Language.pick("Muted", "Звук вимкнено")
        case .unmute: _ = try await Self.script("set volume without output muted"); return Language.pick("Sound on", "Звук увімкнено")
        // macOS has one key for play and pause, and doesn't say which it will be.
        case .play, .pause: try Self.key(16); return Language.pick("Play / pause", "Відтворення / пауза")
        case .next: try Self.key(17); return Language.pick("Next track", "Наступний трек")
        case .previous: try Self.key(18); return Language.pick("Previous track", "Попередній трек")
        case .dark(let on):
            let value = on.map { $0 ? "true" : "false" } ?? "not dark mode"
            let dark = try await Self.script("tell application \"System Events\" to tell appearance preferences\nset dark mode to \(value)\nreturn dark mode\nend tell")
            return dark == "true" ? Language.pick("Dark mode", "Темна тема") : Language.pick("Light mode", "Світла тема")
        }
    }

    // Only the fixed lines above are ever run: nothing said or typed becomes part of a script.
    private static func script(_ source: String) async throws -> String {
        try await withCheckedThrowingContinuation { done in
            let p = Process(), out = Pipe(), err = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", source]
            p.standardOutput = out; p.standardError = err
            p.terminationHandler = { finished in
                let said = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
                if finished.terminationStatus == 0 { done.resume(returning: said); return }
                let problem = String(decoding: err.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                done.resume(throwing: Failure(problem.contains("-1743")
                    ? "macOS didn't allow it. Turn it on in System Settings > Privacy & Security > Automation > Buddy."
                    : "macOS couldn't do that."))
            }
            do { try p.run() } catch { done.resume(throwing: error) }
        }
    }

    // Presses a media key, as the keyboard's own would: whatever is playing answers.
    @MainActor private static func key(_ code: Int) throws {
        guard AXIsProcessTrusted() else {
            throw Failure(Language.pick("To press the media keys I need Accessibility access: System Settings > Privacy & Security > Accessibility.",
                                        "Щоб натискати клавіші відтворення, мені потрібен доступ Accessibility в налаштуваннях приватності."))
        }
        for down in [true, false] {
            NSEvent.otherEvent(with: .systemDefined, location: .zero, modifierFlags: NSEvent.ModifierFlags(rawValue: down ? 0xA00 : 0xB00),
                               timestamp: 0, windowNumber: 0, context: nil, subtype: 8,
                               data1: (code << 16) | ((down ? 0xA : 0xB) << 8), data2: -1)?.cgEvent?.post(tap: .cghidEventTap)
        }
    }
}

// MARK: - Focus

// A stretch of work, then a short break. The assistant works beside the user and keeps reminders
// and other small alerts until the break; meetings and its own approvals still come through.
struct Focus: Equatable {
    static let usual = 25, rest = 5, longest = 180
    static let missed = 600.0        // ended this long ago (the Mac slept): not worth announcing

    var onBreak = false
    var ends: Date
    var minutes: Int

    init(minutes: Int, now: Date) { self.minutes = minutes; ends = now.addingTimeInterval(Double(minutes) * 60) }
    init(onBreak: Bool, ends: Date, minutes: Int) { self.onBreak = onBreak; self.ends = ends; self.minutes = minutes }

    func left(_ now: Date) -> Int { max(1, Int((ends.timeIntervalSince(now) / 60).rounded(.up))) }
}
