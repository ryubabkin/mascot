// The app's version, written into it by build.sh from VERSION and git, and what's new since the
// version that last ran (from the CHANGELOG.md copied into the app).
import Foundation

enum AppVersion {
    static var short: String { Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "dev" }
    static var build: String { Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "0" }
    static var commit: String { Bundle.main.infoDictionary?["CACommit"] as? String ?? "unknown" }
    static var label: String { "\(short) (build \(build), \(commit))" }

    // "0.10.1" after "0.9.3": numbers, not text.
    static func isNewer(_ a: String, than b: String) -> Bool {
        let x = a.split(separator: ".").map { Int($0) ?? 0 }, y = b.split(separator: ".").map { Int($0) ?? 0 }
        for i in 0..<max(x.count, y.count) where (i < x.count ? x[i] : 0) != (i < y.count ? y[i] : 0) {
            return (i < x.count ? x[i] : 0) > (i < y.count ? y[i] : 0)
        }
        return false
    }

    // The changelog's points for every version after "old" up to "new", newest first.
    static func news(_ changelog: String, after old: String, upTo new: String) -> [String] {
        var points: [String] = [], taking = false
        for line in changelog.split(separator: "\n", omittingEmptySubsequences: false).map(String.init) {
            if line.hasPrefix("## ") {
                let v = String(line.dropFirst(3).split(separator: " ").first ?? "")
                taking = v.first?.isNumber == true && isNewer(v, than: old) && !isNewer(v, than: new)
            } else if taking, line.hasPrefix("- ") { points.append(String(line.dropFirst(2))) }
        }
        return points
    }

    static var changelog: String {
        (Bundle.main.url(forResource: "CHANGELOG", withExtension: "md")).flatMap { try? String(contentsOf: $0, encoding: .utf8) } ?? ""
    }
}
