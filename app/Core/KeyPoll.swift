// One timer for everything that has to look at the keys and the pointer a few dozen times a second.
// Only which modifier keys are down is read (and Space, the arrows, the page keys and the F-keys for the call key), never which keys are typed. It rests while the
// display is off, and looks half as often with the battery saver on.
import AppKit

@MainActor final class KeyPoll {
    static let shared = KeyPoll()
    static let every = 0.025

    private var watchers: [UUID: () -> Void] = [:]
    private var timer: Timer?
    var paused = false { didSet { if paused != oldValue { update() } } }
    // The battery saver looks half as often.
    var slow = false { didSet { if slow != oldValue { timer?.invalidate(); timer = nil; update() } } }
    var running: Bool { timer != nil }

    func add(_ look: @escaping () -> Void) -> UUID {
        let id = UUID(); watchers[id] = look; update()
        return id
    }

    func remove(_ id: UUID) { watchers[id] = nil; update() }

    private func update() {
        let wanted = !paused && !watchers.isEmpty
        if wanted && timer == nil {
            let new = Timer(timeInterval: slow ? Self.every * 2 : Self.every, repeats: true) { [weak self] _ in
                MainActor.assumeIsolated { self?.watchers.values.forEach { $0() } }
            }
            new.tolerance = new.timeInterval / 10        // lets macOS wake the processor for it together with others
            RunLoop.main.add(new, forMode: .common)
            timer = new
        } else if !wanted { timer?.invalidate(); timer = nil }
    }
}
