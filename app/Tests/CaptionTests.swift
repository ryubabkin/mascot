import Foundation
extension SelfTests {
    static func captions(_ args: [String]) {
        guard args.count > 1, args[1] == "--selftest-captions" else { return }
        let cues = [CaptionCue(start: 0, end: 1, text: "One"), CaptionCue(start: 1, end: 2, text: "Два")]
        precondition(CaptionCue.visible(cues, at: 0.9) == "One")
        precondition(CaptionCue.visible(cues, at: 1) == "Два")
        precondition(CaptionCue.visible(cues, at: 2).isEmpty)
        precondition(CaptionCue.visible([], at: 1).isEmpty)
        print("PASS caption transitions and expiry")
        exit(0)
    }
}
