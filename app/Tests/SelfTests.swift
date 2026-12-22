// The app's own tests, each started by a command-line flag (see check.sh). They use made-up data, a
// simulated clock and their own temporary settings. Each one ends the process with 0 or 1.
import SwiftUI
import AppKit
import Combine
import WebKit
import EventKit

@MainActor enum SelfTests {
    // A test bundle ID only isolates UserDefaults. Keep files separate too, including
    // when a developer starts a single self-test outside check.sh.
    static func testFolder(_ supplied: String?, live: URL) -> URL? {
        let folder: URL
        if let supplied, !supplied.isEmpty {
            folder = URL(fileURLWithPath: supplied, isDirectory: true)
        } else {
            folder = FileManager.default.temporaryDirectory.appendingPathComponent("buddy-test-" + UUID().uuidString)
        }
        let path = folder.resolvingSymlinksInPath().standardizedFileURL.path.lowercased()
        let real = live.resolvingSymlinksInPath().standardizedFileURL.path.lowercased()
        return path == real || path.hasPrefix(real + "/") ? nil : folder
    }

    static func isolateProfile() {
        let fm = FileManager.default
        let live = fm.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent(Setup.dataName)
        guard let folder = testFolder(ProcessInfo.processInfo.environment["CA_USER_FOLDER"], live: live),
              setenv("CA_USER_FOLDER", folder.path, 1) == 0, Setup.userFolder.path == folder.path else {
            print("Self-tests require an isolated data folder")
            exit(1)
        }
    }

    // Returns only when no test was asked for.
    static func run(_ args: [String]) {
        if args.count > 1, args[1].hasPrefix("--selftest") {
            Model.underTest = true
            // The characters as the helper lists them, before any test asks for one (the app knows none by heart).
            if CharacterPack.listedCharacters().isEmpty { CharacterPack.setScripted(shippedListed()) }
        }
        storage(args)
        idleCost(args)
        speech(args)
        wake(args)
        playbackPosition(args)
        voice(args)
        conversation(args)
        layout(args)
        tools(args)
        reliability(args)
        view(args)
        quit(args)
        uk(args)
        hide(args)
        boardPicture(args)
        boardMemory(args)
        stickerCarry(args)
        access(args)
        windows(args)
        whiteboard(args)
        find(args)
        notices(args)
        chase(args)
        chaseWindow(args)
        preferences(args)
        sharing(args)
        attention(args)
        reflection(args)
        plan(args)
        diagnostics(args)
        newsQueue(args)
        drawings(args)
        handTools(args)
        rehearsal(args)
        wardrobe(args)
        selection(args)
        pasteboard(args)
        textwork(args)
        quick(args)
        typingWindow(args)
        settingsWindow(args)
        incrementalHearing(args)
        vocabulary(args)
        speechQuality(args)
        audioRecovery(args)
        hearing(args)
        whisper(args)
        signals(args)
        resources(args)
        trends(args)
        timeledger(args)
        proof(args)
        captions(args)
        slides(args)
        archive(args)
        responses(args)
        controls(args)
        character(args)
        nonverbalReply(args)
        performance(args)
        film(args)
        sketchbook(args)
        moods(args)
        boredom(args)
        streamedOpening(args)
        speechDelay(args)
        keys(args)
        cards(args)
        engine(args)
        fixes(args)
        timers(args)
        builder(args)
        parallelBuilder(args)
        features(args)
        usageReport(args)
        lines(args)
        // A test asked for wrongly must not start a second copy of the app.
        if args.count > 1, args[1].hasPrefix("--selftest") {
            print("unknown test, or the wrong arguments:", args.dropFirst().joined(separator: " ")); exit(2)
        }
    }

}

extension UsageLog {
    // The log is written off the main thread: a test reads it once every line is there.
    var settledFile: URL { Self.settled(); return file }
}
