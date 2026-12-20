// JSON lines to and from a Node helper: the agent bridge, or the Kokoro speech helper.
import Foundation

@MainActor final class NodeHelper {
    private let script: String, dirKey: String, dirVariable: String, logName: String
    private var process: Process?
    private var stdin: FileHandle?
    // Writing to a helper that is busy and not reading can block once the pipe is full: it happens on a
    // queue of its own, in order, so the mascot never freezes. Closing goes through the same queue.
    private let writer = DispatchQueue(label: "helper-writer")
    private var reader = HelperReader()
    var onMessage: (([String: Any]) -> Void)?
    var onExit: (() -> Void)?

    init(script: String, dirKey: String, dirVariable: String, logName: String) {
        self.script = script; self.dirKey = dirKey; self.dirVariable = dirVariable; self.logName = logName
    }

    var running: Bool { process?.isRunning == true }

    func start() throws {
        guard !running else { return }
        signal(SIGPIPE, SIG_IGN)      // writing to a helper that has just died must not end the app
        let dir = ProcessInfo.processInfo.environment[dirVariable]
            ?? Bundle.main.object(forInfoDictionaryKey: dirKey) as? String
        guard let dir else { throw Failure("I don't know where my helper lives.") }
        guard let node = Setup.program("node", key: "node") else { throw Failure("Node isn't installed (or isn't in a usual place: see Settings → Setup).") }
        let p = Process(), input = Pipe(), output = Pipe()
        p.executableURL = URL(fileURLWithPath: node)
        p.arguments = [dir + "/" + script]
        p.currentDirectoryURL = URL(fileURLWithPath: dir)
        var env = ProcessInfo.processInfo.environment     // the helper uses this app's data folder (CA_USER_FOLDER, bridge/config.mjs)
        if env["CA_USER_FOLDER"] == nil { env["CA_USER_FOLDER"] = Setup.userFolder.path }
        if env["CA_VOICES"] == nil { env["CA_VOICES"] = Speaker.voicesFolder }     // the voice models (tts/models.mjs)
        p.environment = env
        p.standardInput = input
        p.standardOutput = output
        // The log is added to, not replaced: what happened before a restart is what is looked for.
        let log = Setup.log(logName)
        EarsLog.keep(log, under: 2_000_000)
        if !FileManager.default.fileExists(atPath: log.path) { FileManager.default.createFile(atPath: log.path, contents: nil, attributes: [.posixPermissions: 0o600]) }
        if let handle = try? FileHandle(forWritingTo: log) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: Data("\(ISO8601DateFormatter().string(from: Date())) --- \(script) started\n".utf8))
            p.standardError = handle
        }
        let stream = HelperReader()
        reader = stream
        output.fileHandleForReading.readabilityHandler = { [weak self] h in
            let data = h.availableData
            if data.isEmpty { h.readabilityHandler = nil; return }
            stream.consume(data) { [weak self] message in
                guard let self, self.reader === stream else { return }
                self.onMessage?(message)
            }
        }
        p.terminationHandler = { [weak self] ended in
            DispatchQueue.main.async { MainActor.assumeIsolated {
                if self?.process === ended { self?.process = nil; self?.onExit?() }
            } }
        }
        try p.run()
        process = p
        stdin = input.fileHandleForWriting
    }

    func send(_ message: [String: Any]) {
        guard running, let handle = stdin, var data = try? JSONSerialization.data(withJSONObject: message) else { return }
        data.append(10)
        writer.async { try? handle.write(contentsOf: data) }
    }

    // Closing stdin tells the bridge to shut its session down and exit.
    func stop() { if let handle = stdin { writer.async { try? handle.close() } } }

    // Stops the helper and forgets it, so the next start() makes a fresh one at once.
    func discard() { stop(); process = nil; stdin = nil }

}

// Only the serial reader owns the framing buffer. Deliver complete validated
// packets in order, including those immediately following a large film.
private final class HelperReader: @unchecked Sendable {
    private let queue = DispatchQueue(label:"Buddy.helper.reader",qos:.userInitiated)
    private var buffer = Data()
    func consume(_ data: Data, deliver: @escaping @MainActor ([String:Any]) -> Void) {
        queue.async { [self] in
            buffer.append(data)
            while let end = buffer.firstIndex(of: 10) {
                let line = buffer.subdata(in: buffer.startIndex..<end)
                buffer.removeSubrange(buffer.startIndex...end)
                guard var m = try? JSONSerialization.jsonObject(with: line) as? [String: Any] else { continue }
                if m["type"] as? String == "film", let raw = m.removeValue(forKey:"film") {
                    if let film = Film(raw) { m["film"] = film; m["packet"] = line }
                    else { m["ok"] = false }
                }
                let ready = m
                DispatchQueue.main.async { deliver(ready) }
            }
        }
    }
}
