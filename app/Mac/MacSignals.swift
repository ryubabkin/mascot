import Foundation

// Deliberately retain no interface names, device IDs or network destinations.
struct MacSignals {
    enum Route: String { case offline, wifi, ethernet, other }
    private var current: Route?
    private var pending: (Route, Date)?
    private var lastChange: (String, Date)?
    private var refresh: Date?

    mutating func invalidate(at now: Date) {
        if refresh == nil { refresh = now.addingTimeInterval(0.35) }
    }
    mutating func route(_ route: Route, at now: Date) {
        guard let current else { current = route; return }
        if current == route { pending = nil }
        else if route != pending?.0 { pending = (route, now) }
    }
    mutating func takeRefresh(at now: Date) -> Bool {
        guard let refresh, now >= refresh else { return false }
        self.refresh = nil
        return true
    }
    mutating func settle(at now: Date) {
        guard let pending, now.timeIntervalSince(pending.1) >= 5 else { return }
        lastChange = ("network path changed from \(current?.rawValue ?? "unknown") to \(pending.0.rawValue)", now)
        current = pending.0
        self.pending = nil
    }
    func evidence(at now: Date) -> String? {
        guard let lastChange, (0..<300).contains(now.timeIntervalSince(lastChange.1)) else { return nil }
        return lastChange.0
    }
}
