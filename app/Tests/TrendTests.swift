import Foundation
extension SelfTests {
    static func trends(_ args: [String]) {
        guard args.count > 1, args[1] == "--selftest-trends" else { return }
        var state = MacTrends()
        let t = Date()
        state.sample(.init(busy: 95), now: t)
        state.sample(.init(busy: 10, diskFree: 20), now: t+15)
        precondition(state.take() == nil)
        for i in 2...9 { state.sample(.init(thermal: 2, pressure: 2, busy: 96, diskFree: 14), now: t+Double(i*15)) }
        let note = state.take() ?? ""
        precondition(["CPU","space","memory","heat"].allSatisfy(note.contains))
        state.sample(.init(thermal: 2, pressure: 2, busy: 96, diskFree: 14), now: t+150)
        precondition(state.take() == nil)
        state.sample(.init(), now: t+165)
        precondition(state.evidence == nil)
        state.sample(.init(busy: 96), now: t+600)
        precondition(state.take() == nil)
        print("PASS spike, sustained evidence, no repeat, missing data and sleep")
        exit(0)
    }
}
