import SwiftUI
import AVFoundation
import Network
import ServiceManagement

// Part of the Model (Model.swift), kept with the rest of its area.
@MainActor extension Model {
    func buildStatus(now: Date, taskId: String? = nil) -> String {
        let running = builds.filter { taskId == nil || $0.id == taskId }
        let finished = buildReports.filter { !$0.taskId.isEmpty && (taskId == nil || $0.taskId == taskId) }
        var lines = running.map { build in
            let long = Notices.minutes(max(1, build.minutes(now)))
            let label = build.id.isEmpty ? "" : "#\(build.id) "
            let step = build.step.isEmpty ? "" : Language.pick(" Last step: \(build.step).", " Останній крок: \(build.step).")
            return label + Language.pick("The builder has been working in \(build.project) for \(long).", "Будівельник працює в \(build.project) вже \(long).") + step
        }
        if lines.isEmpty { lines.append(Language.pick("The builder isn't working on anything.", "Будівельник зараз нічого не робить.")) }
        if taskId == nil || running.isEmpty {
            for item in finished {
                let state = item.ok ? Language.pick("ready", "готово") : Language.pick("failed", "не вдалося")
                lines.append("#\(item.taskId) \(item.project) · \(state)")
            }
        }
        return lines.joined(separator: "\n")
    }

    @discardableResult func stopBuild(_ taskId: String? = nil) -> Bool {
        guard let target = taskId == nil && builds.count == 1 ? builds.first : builds.first(where: { $0.id == taskId }) else { return false }
        var message: [String: Any] = ["type": "build_stop"]
        if !target.id.isEmpty { message["taskId"] = target.id }
        send(message)
        return true
    }
    func closeReport() { reportOpen = false; releaseKeyboard?() }
    @discardableResult func openBuildReport(_ id: String?) -> Bool {
        guard let selected = buildReports.last(where: { id == nil || $0.taskId == id }) else { return false }
        report = selected; reportOpen = true
        return true
    }
    func expireBuildReports(now: Date) {
        guard let oldest = buildReports.first, now.timeIntervalSince(oldest.completed) >= 3600 else { return }
        buildReports.removeAll { now.timeIntervalSince($0.completed) >= 3600 }
        pruneReportReferences()
    }

    private func pruneReportReferences() {
        if let report, !buildReports.contains(report) { self.report = nil; reportOpen = false }
        waitingNotices.removeAll { note in note.id.hasPrefix("build|") && !buildReports.contains { note.id == "build|" + $0.taskId } }
    }

    func take(build m: [String: Any], now: Date = Date()) {
        let id = m["taskId"] as? String ?? "", event = m["event"] as? String ?? ""
        let project = m["project"] as? String ?? ""
        switch event {
        case "started":
            guard builds.count < 2, !builds.contains(where: { $0.id == id }) else { return }
            builds.append(Build(id: id, project: project, model: m["model"] as? String ?? "", since: now))
            pausePastime(now: Date())
        case "step":
            guard let index = builds.firstIndex(where: { $0.id == id }) else { return }
            builds[index].step = String((m["step"] as? String ?? "").prefix(100))
        case "done", "failed", "stopped", "idle":
            guard let index = builds.firstIndex(where: { $0.id == id }) else { return }
            let finished = builds.remove(at: index)
            approvals.removeAll { $0.builder && $0.taskId == id }
            questions.removeAll { $0.builder && $0.taskId == id }
            heldCards.removeAll { $0["builder"] as? Bool == true && ($0["taskId"] as? String ?? "") == id }
            if event == "done" || event == "failed" {
                var item = BuildReport(m)
                item.project = finished.project; item.completed = now
                record(["event": "builder", "ok": item.ok, "cost": item.cost, "turns": (m["turns"] as? NSNumber) ?? 0, "minutes": finished.minutes(now), "model": finished.model])
                buildReports.removeAll { $0.taskId == id }
                buildReports.append(item)
                if buildReports.count > 8 {
                    buildReports.removeFirst()
                    pruneReportReferences()
                }
                if !reportOpen { report = item }
                let name = item.project
                let title = item.ok ? Language.pick("Ready: the work in \(name) is done.", "Готово: роботу в \(name) завершено.")
                                    : Language.pick("I couldn't finish the work in \(name).", "Не вдалося завершити роботу в \(name).")
                waitingNotices.append(Notice(id: "build|" + id, heading: Language.pick("Builder", "Будівельник"), title: title,
                    detail: Language.pick("The report opens after Got it.", "Звіт відкриється після «Зрозуміло».")))
            }
            applyWaitingSetup()
        default: break
        }
    }
    func askForConnectors() {
        connectorNote = Language.pick("Checking...", "Перевіряю...")
        do { try connect(); send(["type": "connectors", "projects": BuilderFolders.all, "off": Connectors.off]) } catch { connectorNote = error.localizedDescription }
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
