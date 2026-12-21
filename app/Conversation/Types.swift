// Small value types of the conversation: an hour of the forecast, a failure, an approval card and questions.
import SwiftUI

struct Hour: Identifiable { let id: Int; let label: String; let temp: Double }

struct Failure: LocalizedError { let errorDescription: String?; init(_ m: String) { errorDescription = m } }

struct Approval: Identifiable {
    let id: Int
    let tool: String, detail: String, sessionRule: String
    let subagent: Bool, unsandboxed: Bool
    var builder = false        // asked by the builder, not by the conversation
    var taskId = "", project = ""
    var freeable = ""          // a connector tool that only reads: it may be allowed from now on
    var preview: NSImage? = nil // a look at the screen: the very picture that would be sent
    var localDecision: ((Bool) -> Void)? = nil
    var choices: [String] = []  // the hand-over: where it opens, each place a button that allows
}

struct Question: Identifiable {
    var id: String { text }
    let text: String
    let options: [String]
    let multi: Bool
}

struct Questions: Identifiable { let id: Int; let items: [Question]; var builder = false; var taskId = "", project = "" }

// Offered when cloud Claude can't be reached. `retry` is the request to send again, if that is safe.
