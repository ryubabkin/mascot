import AppKit
import ScreenCaptureKit

// Local identity only. Never send titles, bundle IDs or window IDs to the agent.
struct PrivateWindow: Equatable {
    let display: CGDirectDisplayID
    let window: CGWindowID
    let pid: pid_t
    let bundle: String

    static func eligible(_ bundle: String, hidden: [String]) -> Bool {
        PrivateApps.covers(bundle, in: hidden) &&
        ["ru.keepcoder.telegram", "com.tdesktop.telegram", "org.telegram.desktop",
         "com.apple.mobilesms", "net.whatsapp.whatsapp", "org.whispersystems.signal-desktop"].contains(bundle.lowercased())
    }

    @MainActor static func front() -> Self? {
        guard !Model.underTest, let app = NSWorkspace.shared.frontmostApplication,
              let bundle = app.bundleIdentifier, eligible(bundle, hidden: PrivateApps.list),
              let screen = NSScreen.screens.first(where: { $0.frame.contains(NSEvent.mouseLocation) }),
              let display = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID,
              let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String:Any]],
              let row = rows.first(where: { ($0[kCGWindowOwnerPID as String] as? pid_t) == app.processIdentifier && ($0[kCGWindowLayer as String] as? Int) == 0 }),
              let id = row[kCGWindowNumber as String] as? CGWindowID,
              let bounds = row[kCGWindowBounds as String] as? NSDictionary,
              let frame = CGRect(dictionaryRepresentation: bounds), frame.intersects(CGDisplayBounds(display)) else { return nil }
        return Self(display: display, window: id, pid: app.processIdentifier, bundle: bundle)
    }

    func matches(_ id: CGWindowID, _ owner: pid_t?, _ identifier: String?) -> Bool {
        window == id && pid == owner && bundle == identifier
    }
}

@MainActor extension Model {
    // The local capture and the external send are distinct clicks. No image
    // enters the bridge's handoff slot until the second decision.
    func reviewWindow(_ target: PrivateWindow, id: Int, question: String) {
        let request = turn, revision = desktopRevision, deadline = ContinuousClock.now + .seconds(90)
        let name = PrivateApps.name(target.bundle)
        windowReview = id
        Task { @MainActor [weak self] in
            try? await Task.sleep(until: deadline, clock: .continuous)
            guard let self, turn == request, windowReview == id else { return }
            approvals.removeAll { $0.id == id }
            windowReview = nil
            if busy { send(["type":"permission", "id":id, "allow":false, "session":false]) }
        }
        typing = false
        dropPerformance()
        let deny: () -> Void = { [weak self] in
            guard let self, busy, turn == request, windowReview == id else { return }
            windowReview = nil
            send(["type":"permission", "id":id, "allow":false, "session":false,
                  "reason":"The private window was not shared. No picture sent. Do not retry without a new request."])
        }
        let current: () -> Bool = { [weak self] in
            guard let self else { return false }
            return busy && windowReview == id && turn == request && !lookCalledOff && desktopRevision == revision &&
                ContinuousClock.now < deadline && slides == nil && pendingLook == nil
        }
        approvals.append(Approval(id:id, tool:Language.pick("Preview the front \(name) window once?", "Переглянути переднє вікно \(name) один раз?"),
            detail:Language.pick("Local picture only. Messages in this window may be visible on your shared screen. Review before sending. Other windows and audio stay excluded.", "Лише локальний знімок. Повідомлення у вікні можуть бачити учасники трансляції. Перед надсиланням перевірте знімок. Інші вікна й звук виключено.") + "\n" + question,
            sessionRule:"", subagent:false, unsandboxed:false, localDecision:{ [weak self] allow in
                guard let self, allow, current() else { deny(); return }
                Task { @MainActor [self] in
                    guard current() else { deny(); return }
                    let picture = await (self.takeLook ?? { await Look.take(only: target) })()
                    guard current(), let picture else { deny(); return }
                    self.cardsWaitUntil = max(self.cardsWaitUntil, Date() + 0.5)
                    self.approvals.append(Approval(id:id, tool:Language.pick("Send this picture once?", "Надіслати цей знімок один раз?"),
                        detail:question, sessionRule:"", subagent:false, unsandboxed:false, preview:picture.preview,
                        localDecision:{ [weak self] confirmed in
                            guard let self, confirmed, current() else { deny(); return }
                            windowReview = nil
                            pendingLook = picture
                            send(["type":"permission", "id":id, "allow":true, "session":false])
                        }))
                }
            }))
    }
}
