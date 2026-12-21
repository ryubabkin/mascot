import Foundation
extension SelfTests {
    static func signals(_ args: [String]) {
        guard args.count > 1, args[1] == "--selftest-signals" else { return }
        let now = Date()
        var state = MacSignals()
        state.invalidate(at: now)
        state.invalidate(at: now + 0.3)
        precondition(!state.takeRefresh(at: now))
        precondition(state.takeRefresh(at: now + 0.4))
        precondition(!state.takeRefresh(at: now + 1))
        state.route(.wifi, at: now)
        state.route(.offline, at: now + 1)
        state.route(.wifi, at: now + 2)
        state.settle(at: now + 9)
        precondition(state.evidence(at: now + 9) == nil)
        state.route(.ethernet, at: now + 10)
        state.settle(at: now + 16)
        precondition(state.evidence(at: now + 16)?.contains("ethernet") == true)
        precondition(state.evidence(at: now + 317) == nil)
        print("PASS route stability, expiry and coalescing")
        exit(0)
    }
}
