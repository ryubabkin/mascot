// What makes the mascot seem to notice things: the hour, the battery, music, being stroked or
// shaken, and what to wear. Nothing here listens to anything or needs a permission.
import Foundation
import AppKit
import CoreAudio
import IOKit.ps

// Which apps mean a call: "surroundings" in the config (assistant/config/config.json, and the user's own file over it), not
// fixed here. What it makes of the Mac (night, a low battery, music) is its own look's to decide.
enum Surroundings {
    static var noticed: [String: Any] { Setup.all["surroundings"] as? [String: Any] ?? [:] }
    static func apps(_ key: String) -> [String] { ((noticed[key] as? [String]) ?? []).filter { !$0.isEmpty }.prefix(60).map { $0 } }
}

// Which apps are making sound. macOS tells only that, never what is heard.
enum Sound {
    struct App { let bundle: String; let playing: Bool; let recording: Bool }

    // Which are browsers (they play sound through helper programs, whose names start like these), and which apps mean
    // a call: lists in the config ("surroundings"), so a new app is a line there.
    private static var browsers: [String] { Surroundings.apps("browsers") }
    private static var callers: [String] { Surroundings.apps("callers") }

    private static func among(_ list: [String], _ bundle: String) -> Bool { list.contains { bundle.lowercased().hasPrefix($0.lowercased()) } }

    // A calling app (or a browser, as for a web call) is using a microphone.
    static func inCall(_ apps: [App]) -> Bool { apps.contains { $0.recording && (among(callers, $0.bundle) || among(browsers, $0.bundle)) } }

    // An app's name from its bundle id, for the deciders (which app plays, never what).
    // A helper (com.google.Chrome.helper) counts as its app; WebKit's sound process plays for Safari or another app's page.
    @MainActor static func name(of bundle: String) -> String {
        if let known = names[bundle] { return known }
        var parts = bundle.split(separator: ".").map(String.init)
        // Some helper identifiers exist even when Launch Services cannot see the enclosing app.
        if let helper = parts.firstIndex(where: { $0.caseInsensitiveCompare("helper") == .orderedSame }), helper >= 2 {
            parts.removeSubrange(helper...)
        }
        let fallback = parts.last ?? bundle
        var found: String?
        while parts.count >= 2, found == nil {
            if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: parts.joined(separator: ".")) { found = url.deletingPathExtension().lastPathComponent }
            parts.removeLast()
        }
        if found == nil, bundle.lowercased().hasPrefix("com.apple.webkit") { found = "a web page" }
        let name = found ?? fallback
        names[bundle] = name
        return name
    }
    @MainActor private static var names: [String: String] = [:]

    // Asked only when macOS says something changed (SoundWatch), and now and then to be sure.
    static func apps() -> [App] {
        func address(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
            AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        }
        var list = address(kAudioHardwarePropertyProcessObjectList), size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &list, 0, nil, &size) == noErr else { return [] }
        var ids = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &list, 0, nil, &size, &ids) == noErr else { return [] }
        func running(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> Bool {
            var a = address(selector), value: UInt32 = 0, size = UInt32(4)
            return AudioObjectGetPropertyData(id, &a, 0, nil, &size, &value) == noErr && value != 0
        }
        return ids.compactMap { id in
            let playing = running(id, kAudioProcessPropertyIsRunningOutput), recording = running(id, kAudioProcessPropertyIsRunningInput)
            guard playing || recording else { return nil }
            var a = address(kAudioProcessPropertyBundleID), size = UInt32(MemoryLayout<CFString?>.size)
            var name: Unmanaged<CFString>?
            guard AudioObjectGetPropertyData(id, &a, 0, nil, &size, &name) == noErr, let name else { return nil }
            return App(bundle: name.takeRetainedValue() as String, playing: playing, recording: recording)
        }
    }
}

// Back and forth, quickly and several times: stroking when the pointer does it over the mascot,
// shaking when the mascot is dragged that way.
struct Wiggle {
    var travel: Double          // how far each stroke goes at least
    var turns: Int              // how many changes of direction make it count
    var within = 1.6
    private var edge: Double?, direction = 0.0, moved = 0.0, turned: [Double] = []

    init(travel: Double, turns: Int) { self.travel = travel; self.turns = turns }

    mutating func reset() { edge = nil; direction = 0; moved = 0; turned = [] }

    mutating func feed(x: Double, time: Double) -> Bool {
        guard let from = edge else { edge = x; return false }
        let step = x - from
        edge = x
        guard abs(step) > 0.5 else { return false }
        let way: Double = step > 0 ? 1 : -1
        if way == direction { moved += abs(step) }
        else {
            if moved >= travel { turned.append(time) }
            direction = way; moved = abs(step)
        }
        turned.removeAll { time - $0 > within }
        guard turned.count >= turns else { return false }
        reset()
        return true
    }
}

// What it wears: the names of its worn things (worn/ in its folder, assistant/characters/<id>/), as its looks choose them (LOOK.md,
// wear=). Each goes on a spot of the body and is left off in a scene that uses that spot itself (player-run.mjs).
struct Outfit: Equatable {
    var things: [String] = []
}

// The weather where the user is, when it is known: facts for scenes and expressions.
struct Weather: Equatable {
    var temperature: Double, sky: String, daytime: Bool
    var ahead = ""      // the sky's changes in the next hours ("rain from 15:00"), for its looks to judge; "" when none
    static let every = 1800.0

    // From Open-Meteo's weather code (the WMO list): the sky in a word or two.
    static func from(code: Int, temperature: Double, daytime: Bool) -> Weather { Weather(temperature: temperature, sky: sky(code), daytime: daytime) }
    static func sky(_ code: Int) -> String {
        switch code {
        case 0: "clear"
        case 1, 2: "partly cloudy"
        case 3: "overcast"
        case 45, 48: "fog"
        case 51...57: "drizzle"
        case 61...67, 80...82: "rain"
        case 71...77, 85, 86: "snow"
        case 95...99: "thunderstorm"
        default: ""
        }
    }
    var words: String { "outside \(Int(temperature.rounded())) °C" + (sky.isEmpty ? "" : ", \(sky)") + (daytime ? "" : ", dark") + (ahead.isEmpty ? "" : "; in the next hours: \(ahead)") }
    // The next hours' skies as changes from now: each new sky with the hour it begins.
    static func skiesOf(_ ahead: String) -> String { ahead.split(separator: ",").map { $0.components(separatedBy: " from ").first?.trimmingCharacters(in: .whitespaces) ?? "" }.joined(separator: ",") }
    static func ahead(now sky: String, hours: [(time: String, code: Int)]) -> String {
        var last = sky, said: [String] = []
        for h in hours { let s = Self.sky(h.code); if s != last && !s.isEmpty { said.append("\(s) from \(h.time.suffix(5))"); last = s } }
        return said.joined(separator: ", ")
    }
}

// Which apps make or take sound is read only when macOS reports a change: an app starting or ending
// its sound, the output or the microphone starting or stopping, another device chosen. One case isn't
// reported (a second app joining while the device is already in use), so the list is also read again
// every ten seconds.
final class SoundWatch: @unchecked Sendable {
    static let shared = SoundWatch()
    static let atMost = 10.0

    private let lock = NSLock(), queue = DispatchQueue(label: "sound-watch")
    private var dirty = true, started = false, cached: [Sound.App] = [], read = Date.distantPast
    private(set) var reads = 0              // for tests and Health

    private static func address(_ s: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: s, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }

    private func mark() { lock.lock(); dirty = true; lock.unlock() }

    private func listen(_ object: AudioObjectID, _ selector: AudioObjectPropertySelector, _ then: @escaping @Sendable () -> Void = {}) {
        var a = Self.address(selector)
        AudioObjectAddPropertyListenerBlock(object, &a, queue) { [weak self] _, _ in self?.mark(); then() }
    }

    // The device in use now; when another is chosen, that one is listened to as well.
    private func listenToDevice(_ which: AudioObjectPropertySelector) {
        var a = Self.address(which), id = AudioObjectID(0), size = UInt32(MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &a, 0, nil, &size, &id) == noErr, id != 0 else { return }
        listen(id, kAudioDevicePropertyDeviceIsRunningSomewhere)
    }

    private func start() {
        let system = AudioObjectID(kAudioObjectSystemObject)
        listen(system, kAudioHardwarePropertyServiceRestarted) { [weak self] in
            self?.listenToDevice(kAudioHardwarePropertyDefaultInputDevice)
            self?.listenToDevice(kAudioHardwarePropertyDefaultOutputDevice)
        }
        listen(system, kAudioHardwarePropertyProcessObjectList)
        for which in [kAudioHardwarePropertyDefaultOutputDevice, kAudioHardwarePropertyDefaultInputDevice] {
            listenToDevice(which)
            listen(system, which) { [weak self] in self?.listenToDevice(which) }
        }
    }

    // Something changed since the list was last read.
    var changed: Bool { lock.lock(); defer { lock.unlock() }; return started && dirty }

    func apps(now: Date = Date()) -> [Sound.App] {
        lock.lock()
        let first = !started; started = true
        let stale = dirty || abs(now.timeIntervalSince(read)) >= Self.atMost
        if stale { dirty = false; read = now; reads += 1 }
        lock.unlock()
        if first { start() }
        if stale { let fresh = Sound.apps(); lock.lock(); cached = fresh; lock.unlock() }
        lock.lock(); defer { lock.unlock() }
        return cached
    }
}
