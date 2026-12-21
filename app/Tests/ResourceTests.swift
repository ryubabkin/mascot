import Foundation
extension SelfTests {
    static func resources(_ args: [String]) {
        guard args.count > 1, args[1] == "--selftest-resources" else { return }
        let now = Date(), high = MacState(pressure: 4)
        var budget = ResourceBudget()
        precondition(!budget.update(high, active: true, now: now))
        precondition(budget.update(high, active: false, now: now + 1))
        precondition(!budget.update(high, active: false, now: now + 10))
        _ = budget.update(MacState(), active: false, now: now + 30)
        precondition(budget.conserving)
        _ = budget.update(MacState(), active: false, now: now + 71)
        precondition(!budget.conserving)
        _ = budget.update(MacState(lowPowerMode: true), active: false, now: now + 72)
        precondition(budget.conserving)
        print("PASS active interaction, pressure cooldown, recovery and low power")
        exit(0)
    }
}
