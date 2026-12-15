import SwiftUI
import AVFoundation
import Network
import ServiceManagement

// Part of the Model (Model.swift), kept with the rest of its area.
@MainActor extension Model {
    func buildStatus(now: Date) -> String {
        guard let build else { return Language.pick("The builder isn't working on anything.", "Будівельник зараз нічого не робить.") }
        let long = Notices.minutes(max(1, build.minutes(now)))
        return Language.pick("The builder has been working in \(build.project) for \(long).", "Будівельник працює в \(build.project) вже \(long).")
            + (build.step.isEmpty ? "" : Language.pick(" Last step: \(build.step).", " Останній крок: \(build.step)."))
    }
    func stopBuild() { if build != nil { send(["type": "build_stop"]) } }
    func closeReport() { reportOpen = false; releaseKeyboard?() }
    // What the helper says about the builder.
    func take(build m: [String: Any], now: Date = Date()) {
        let project = m["project"] as? String ?? ""
        func tell(_ title: String) {
            waitingNotices.removeAll { $0.id.hasPrefix("build|") }
            waitingNotices.append(Notice(id: "build|\(UUID().uuidString)", heading: Language.pick("Builder", "Будівельник"), title: title,
                                         detail: report == nil ? "" : Language.pick("The report opens after Got it.", "Звіт відкриється після «Зрозуміло».")))
        }
        switch m["event"] as? String ?? "" {
        case "started":
            build = Build(project: project, model: m["model"] as? String ?? "", since: now)
            report = nil; reportOpen = false; pastime = nil
        case "step":
            build?.step = String((m["step"] as? String ?? "").prefix(100))
        case "done", "failed":
            guard build != nil else { return }
            record(["event": "builder", "ok": m["event"] as? String == "done", "cost": (m["cost"] as? NSNumber) ?? 0, "turns": (m["turns"] as? NSNumber) ?? 0, "minutes": build?.minutes(now) ?? 0, "model": build?.model ?? ""])
            build = nil; report = BuildReport(m)
            tell(report?.ok == true ? Language.pick("Ready: the work in \(project) is done.", "Готово: роботу в \(project) завершено.")
                                    : Language.pick("I couldn't finish the work in \(project).", "Не вдалося завершити роботу в \(project)."))
        case "stopped", "idle":
            build = nil; waitingNotices.removeAll { $0.id.hasPrefix("build|") }
            approvals.removeAll { $0.builder }; questions.removeAll { $0.builder }
        default: break
        }
        applyWaitingSetup()      // a Setup change waited for the builder
    }
    func askForConnectors() {
        connectorNote = Language.pick("Checking...", "Перевіряю...")
        do { try connect(); send(["type": "connectors", "off": Connectors.off]) } catch { connectorNote = error.localizedDescription }
    }
    // "Always allow": only for a tool the card offered it for.
    func alwaysAllow(_ a: Approval) {
        guard !a.freeable.isEmpty, approvals.contains(where: { $0.id == a.id }) else { return }
        // Freed only once the click is taken: one refused as a stray click frees nothing.
        if decide(a, allow: true) { Connectors.free(a.freeable) }
    }
    func sayCompanion(_ notice: Notice) {
        // One per session and kind: a second one replaces the first.
        if notices.contains(where: { $0.id == notice.id }) { return }
        waitingNotices.removeAll { $0.id == notice.id }; waitingNotices.append(notice)
        record(["event": "local", "kind": "companion"])
    }
    func runCompanion(now: Date) {
        guard now.timeIntervalSince(companionLooked) >= 2 else { return }
        companionLooked = now
        for event in companionEvents() {
            for change in companion.take(event) {
                switch change {
                case .clear(let session):
                    waitingNotices.removeAll { $0.id == "companion|waiting|\(session)" }; notices.removeAll { $0.id == "companion|waiting|\(session)" }
                case .say(let notice): sayCompanion(notice)
                case .finished(let fact, let notice):
                    // A fact for its looks, which choose whether to tell it; with none to be had, said as before.
                    if lookImpossible { if let notice { sayCompanion(notice) } }
                    else {
                        // Told with the time it happened, as a look may come later; its notice is kept for a look the day's allowance can't pay.
                        companionFacts = Array((companionFacts + ["at \(Self.hourMinute.string(from: now)) " + fact]).suffix(5))
                        if let notice { companionHeld = Array((companionHeld + [notice]).suffix(5)) }
                        record(["event": "local", "kind": "companion fact"])
                    }
                }
            }
        }
    }
}
