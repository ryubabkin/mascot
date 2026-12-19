import SwiftUI

extension SelfTests {
    static func usageReport(_ args: [String]) {
        guard args.count == 3, args[1] == "--selftest-usage-report" else { return }
        var failed = false
        func check(_ ok: Bool, _ label: String) {
            print(ok ? "PASS" : "FAIL", label)
            if !ok { failed = true }
        }
        let empty = UsageReport([])
        check(empty.cachePercent == nil && empty.first == nil && empty.turns == 0, "missing samples")
        let r = UsageReport([
            ["event":"done", "by":"start", "input":100, "created":40, "cached":900, "output":48, "first_ms":1200, "waited":0],
            ["event":"done", "by":"reuse", "first_ms":1800, "waited":300],
            ["event":"done", "by":"resume"],
            ["event":"done"],
            ["event":"quick"],
            ["event":"context", "total":58000, "mac":11000],
            ["event":"compacted", "compact_ms":12500],
            ["event":"spent", "kind":"look", "tokens":4080],
            ["event":"look", "by":"size", "tokens":4080],
            ["event":"spent", "kind":"other", "tokens":820]
        ])
        check(r.input == 100 && r.reads == 900 && r.cachePercent == 90 && r.output == 48, "cache writes counted once")
        check(r.turns == 4 && r.starts == 1 && r.reused == 1 && r.resumes == 1, "unknown session stays unclassified")
        check(r.first == 1500 && r.judge == 150 && r.quick == 1, "include measured zero and skip missing times")
        check(r.context == 58000 && r.tools == 11000 && r.compactions == 1 && r.compactTime == 12500, "context and summary")
        check(r.lookUnits == 4080 && r.allowance == 4900 && r.lookRollovers == 1, "charge background looks once")
        let old = UsageReport([["event":"look","tokens":123],["event":"done","input":20000],["event":"done","input":19999]])
        check(old.large == 1 && old.lookUnits == 123 && old.allowance == 123, "legacy logs and large turn boundary")
        let renderer = ImageRenderer(content: UsageDetails(report:r).padding(22).frame(width:480)
            .background(Color.white).environment(\.colorScheme, .light))
        if let cg = renderer.cgImage, let png = NSBitmapImageRep(cgImage:cg).representation(using:.png, properties:[:]) {
            do { try png.write(to: URL(fileURLWithPath: args[2])) } catch { check(false,"write screenshot") }
        } else { check(false,"render report") }
        exit(failed ? 1 : 0)
    }
}
