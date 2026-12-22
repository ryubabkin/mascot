import Foundation
extension SelfTests {
    static func timeledger(_ args: [String]) {
        guard args.count > 1, args[1] == "--selftest-timeledger" else { return }
        let name = UUID().uuidString, t = Calendar.current.startOfDay(for: Date())+3600
        let defaults = UserDefaults(suiteName: name)!
        let book = TimeBook(defaults)
        var reads = 0
        func tick(_ seconds: Double, _ available: Bool = true) {
            book.tick(now: t + seconds, application: { reads += 1; return available ? "test.one" : nil }, focus: true, busy: { t + 200 })
        }
        tick(0); precondition(reads == 0)
        book.enabled = true
        tick(15); tick(30); tick(45, false); tick(60); tick(90)
        precondition(book.ledger.days.first?.active == 45 && book.ledger.days.first?.longest == 30)
        precondition(book.ledger.days.first?.applications?["test.one"] == 45)
        precondition(book.ledger.report(0).allSatisfy { !$0.contains("test.one") })
        book.exclude { $0 == "test.one" }
        precondition(book.ledger.days.first?.applications?.isEmpty == true)
        book.workspace = 1
        book.calendar = true
        tick(105); tick(120); tick(135); tick(800)
        precondition(book.ledger.days.last?.calendar == 30 && book.ledger.days.last?.focused == 0)
        precondition(book.ledger.report(1).count == 1 && book.ledger.report(0).count == 1)
        book.paused = true
        let before = reads
        tick(830); precondition(reads == before)
        book.flush(t + 86400*10)
        precondition(book.ledger.days.isEmpty)
        var switching = TimeLedger()
        for (at, app) in [(0.0, "test.one"), (15, "test.one"), (22, "test.two"), (30, "test.two")] {
            switching.sample(now: t + at, workspace: 0, available: true, focusing: false, meeting: false, bundle: app)
        }
        precondition(switching.days.first?.active == 30 && switching.days.first?.applications == ["test.one": 22, "test.two": 8])
        precondition(switching.days.first?.longest == 15)
        book.clear()
        precondition(defaults.data(forKey: "timeTotals") == nil)
        defaults.removePersistentDomain(forName: name)
        print("PASS opt in, switches, gaps, sleep, calendar overlap, workspace, pause, retention and deletion")
        exit(0)
    }
}
