// The app's own tests, each started by a command-line flag (see check.sh). They use made-up data, a
// simulated clock and their own temporary settings. Each one ends the process with 0 or 1.
import SwiftUI
import AppKit
import Combine
import WebKit
import EventKit

@MainActor enum SelfTests {
    // Returns only when no test was asked for.
    static func run(_ args: [String]) {
        // Whatever a test starts, it stays away from the microphone and the user's files.
        if args.count > 1, args[1].hasPrefix("--selftest") {
            Model.underTest = true
            // The characters as the helper lists them, before any test asks for one (the app knows none by heart).
            if CharacterPack.listedCharacters().isEmpty { CharacterPack.setScripted(shippedListed()) }
        }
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
        hearing(args)
        whisper(args)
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
