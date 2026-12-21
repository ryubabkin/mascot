import Foundation
import PDFKit
extension SelfTests {
    static func slides(_ args: [String]) {
        guard args.count > 1, args[1] == "--selftest-slides" else { return }
        var s = SlideSession(count: 3, remaining: 90)
        let now = Date()
        s.resume(now)
        s.show(1, now: now + 15)
        precondition(s.paused && s.seconds(now+30) == 75)
        s.resume(now+30)
        s.show(0, now: now+35)
        s.resume(now+40)
        precondition(s.covered == [0,1] && s.seconds(now+50) == 60)
        s.show(9, now: now+55)
        precondition(s.paused && s.index == 0)
        #if SELFTEST
        let model = Model()
        let deck = SlideWindow(model: model, document: PDFDocument(), goal: "private goal", minutes: 3)
        model.slides = deck
        model.text = "private answer"
        model.sharedHolds = true
        precondition(!model.showsCloud && !deck.available)
        model.slides = nil
        precondition(model.showsCloud)
        #endif
        print("PASS pause, revisit, missing target and elapsed time")
        exit(0)
    }
}
