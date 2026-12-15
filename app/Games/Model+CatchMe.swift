import SwiftUI
import AVFoundation
import Network
import ServiceManagement

// Part of the Model (Model.swift), kept with the rest of its area.
@MainActor extension Model {
    // What it says when caught: every phrase once, in a new order each game, before any repeats.
    // Every fifth catch it boasts about speeding up instead.
    static var caughtLines: [String] {
        Language.isUkrainian
            ? ["Спіймав!", "Молодець!", "Чудово!", "Ой, ти мене спіймав!", "Який ти швидкий!", "Супер!", "Ого, як спритно!",
               "Влучив!", "Оце так!", "Ух ти!", "Ну ти й майстер!", "Лоскотно!", "Ой-ой, попався!", "Не втекти від тебе!"]
            : ["You got me!", "Well done!", "Great!", "Oh, you caught me!", "You're so quick!", "Super!", "Wow, nice move!",
               "Bullseye!", "Amazing!", "Whoa!", "You're a champion!", "That tickles!", "Oh no, I'm caught!", "I can't escape you!"]
    }
    static var fasterLines: [String] {
        Language.isUkrainian ? ["А тепер я побіжу ще швидше!", "Тепер спробуй наздогнати!", "Увага, вмикаю турбо!"]
            : ["Now I'll run even faster!", "Try to catch me now!", "Watch out, turbo on!"]
    }
    func catchLine(_ n: Int) -> String {
        if n % 5 == 0 { return Self.fasterLines[(n / 5 - 1) % Self.fasterLines.count] }
        let lines = Self.caughtLines
        if caughtOrder.count != lines.count { caughtOrder = Array(lines.indices).shuffled() }
        return lines[caughtOrder[(n - 1 - n / 5) % lines.count]]
    }
    func startChase(now: Date = Date()) {
        guard !busy, approvals.isEmpty, questions.isEmpty, leftAt == nil, chase == nil else { return }
        stopHiding(); speaker.stop()
        awake = false; ears.endCapture(); input = ""
        clearAnswer(); unread = false; resultShownUntil = nil; pastime = nil
        clip = nil; screenshot = nil
        chase = Chase(area: chaseArea(), now: now)
        caughtOrder = []
        speaker.say(Language.pick("Catch me!", "Тікаю!"))
        ears.refresh()
    }
    func runChase(now: Date) {
        guard var current = chase else { return }
        if current.isOver(at: now) {
            let n = current.catches
            chaseEndedAt = current.position(at: now); chase = nil
            let line = n == 0 ? Language.pick("That was fun! Let's play again.", "Було весело! Зіграймо ще.")
                : Language.pick("You caught me \(n) \(n == 1 ? "time" : "times")! Well done!", "Молодець! Ти спіймав мене \(Self.ukrainianTimes(n))!")
            finishGame(line, now: now, party: true)
            return
        }
        var random = SystemRandomNumberGenerator()
        current.step(now: now, using: &random)
        if current != chase { chase = current }
    }
    func chasePress(_ point: CGPoint, now: Date = Date()) {
        guard var current = chase else { return }
        let caught = current.click(point, at: now)
        chase = current
        guard caught else { return }
        if testSend == nil && testDeliver == nil { NSSound(named: "Pop")?.play() }
        speaker.stop()
        let line = catchLine(current.catches)
        speaker.say(line); onAlert?(line)
    }
    // The result stays in the cloud for a little while. The microphone is not opened for it.
    func finishGame(_ line: String, now: Date, party: Bool) {
        if party { celebrateUntil = now.addingTimeInterval(Self.celebrationTime) }
        speaker.stop()
        text = line; resultShownUntil = now.addingTimeInterval(8); speaker.say(line)
    }
    func endChase() {
        guard let current = chase else { return }
        chaseEndedAt = current.position(at: Date()); chase = nil; speaker.stop()
    }
    static func ukrainianTimes(_ n: Int) -> String {
        if (11...14).contains(n % 100) { return "\(n) разів" }
        return n % 10 == 1 ? "\(n) раз" : (2...4).contains(n % 10) ? "\(n) рази" : "\(n) разів"
    }
}
