import SwiftUI
import AppKit
import Combine
import WebKit
import EventKit

// Self-tests (Windows, keys and pictures of the real app). Each is started by its own flag; see SelfTests.run.
@MainActor extension SelfTests {
    // "--selftest-layout <dir>" shows the real window in several states: sizes, mascot position and images.
    static func layout(_ args: [String]) {
        if args.count == 3, args[1] == "--selftest-layout" {
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            let d = AppDelegate()
            d.makePanel(); d.panel.orderFrontRegardless()
            let dir = URL(fileURLWithPath: args[2])
            Task { @MainActor in
                @MainActor func mascotX() -> Double {
                    let f = d.content, edge = (mascotFrame + margin) / 2
                    return d.placement.side == .center ? f.midX : d.placement.side == .leading ? f.minX + edge : f.maxX - edge
                }
                @MainActor func show(_ name: String, _ change: () -> Void) async {
                    change()
                    try? await Task.sleep(for: .milliseconds(900))
                    let f = d.content
                    print(String(format: "%-14@ window %3.0f x %3.0f   mascot at x %.0f, y %.0f", name as NSString, f.width, f.height, mascotX(), f.minY))
                    // Only the creature and its cloud, of the layer as large as the screen.
                    if let view = d.panel.contentView, case let part = view.convert(f.offsetBy(dx: -d.panel.frame.minX, dy: -d.panel.frame.minY), from: nil), let rep = view.bitmapImageRepForCachingDisplay(in: part) {
                        view.cacheDisplay(in: part, to: rep)
                        try? rep.representation(using: .png, properties: [:])?.write(to: dir.appending(path: name + ".png"))
                    }
                }
                let long = String(repeating: "This is a longer answer that has to wrap over several lines. ", count: 14)
                for (label, x) in [("right edge", d.anchor.x), ("middle", (NSScreen.main?.visibleFrame.midX ?? 700))] {
                    print("-- " + label); d.anchor.x = x; d.place()
                    await show("asleep") { d.model.text = "" }
                    await show("short") { d.model.text = "It's half past three." }
                    await show("long") { d.model.text = long }
                    let samples: [(String, [String: Any])] = [
                        ("agenda", ["kind": "agenda", "title": "Today", "items": [["when": "10:00", "text": "Planning meeting", "detail": "Room 2"], ["when": "13:30", "text": "Lunch with the team"], ["when": "all day", "text": "A very long reminder title that has to wrap onto a second line to be readable"]]]),
                        ("table", ["kind": "table", "title": "Local models", "columns": ["Model", "Speed", "Memory"], "rows": [["Gemma 26B Q4", "74 tok/s", "23 GB"], ["Gemma 26B Q8", "54 tok/s", "29 GB"], ["Qwen 3.6 35B", "107 tok/s", "24 GB"]], "note": "2 more not shown"]),
                        ("chart", ["kind": "chart", "title": "Steps this week", "unit": "steps", "points": [["label": "Mon", "value": 4200], ["label": "Tue", "value": 8100], ["label": "Wed", "value": 6300], ["label": "Thu", "value": 9900], ["label": "Fri", "value": 3100]]])]
                    for (name, data) in samples {
                        await show(name) { d.model.text = "Here you go."; d.model.card = Card(data) }
                    }
                    if let path = ProcessInfo.processInfo.environment["CA_CARD_JSON"], let raw = FileManager.default.contents(atPath: path),
                       let data = try? JSONSerialization.jsonObject(with: raw) as? [String: Any] {
                        await show("picture") { d.model.text = "Bruce Lee was a martial artist, actor and filmmaker."; d.model.card = Card(data) }
                    }
                    await show("view") { d.model.text = "Here is the idea."; d.model.card = Card(["kind": "view", "title": "Diagram", "height": 130,
                        "html": "<svg width='290' height='110'><rect x='5' y='35' width='80' height='40' rx='8' fill='#f19a4b'/><text x='45' y='60' text-anchor='middle'>Input</text><path d='M90 55 H195' stroke='#333' stroke-width='3'/><rect x='200' y='35' width='85' height='40' rx='8' fill='#9ecbff'/><text x='242' y='60' text-anchor='middle'>Output</text></svg>"]) }
                    d.model.card = nil
                    await show("files") { d.model.text = ""; _ = d.model.attach([URL(fileURLWithPath: "/tmp/Quarterly report with a rather long file name (final version).pdf"), URL(fileURLWithPath: "/tmp/photo.png")]) }
                    d.model.attachments = []
                    await show("clipboard") { d.model.text = ""; d.model.clip = "Dear team, i has attached the report. Please to look it today." }
                    d.model.clip = nil
                    await show("notice") { d.model.text = ""; d.model.notices = [Notice(id: "x", heading: "In 5 minutes", title: "Planning meeting with a rather long title that wraps onto a second line", detail: "10:00 · Room 2")] }
                    d.model.notices = []
                    await show("approval") { d.model.approvals = [Approval(id: 1, tool: "Bash", detail: "touch ~/example", sessionRule: "", subagent: false, unsandboxed: false)] }
                    await show("closed") { d.model.approvals = []; d.model.text = "" }
                }
                d.settings.show(d.model)
                try? await Task.sleep(for: .seconds(1))
                if let w = NSApp.windows.first(where: { $0.title.hasSuffix("Settings") }), let view = w.contentView,
                   let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) {
                    view.cacheDisplay(in: view.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: dir.appending(path: "settings.png"))
                    print(String(format: "settings       window %3.0f x %3.0f   visible: %@", w.frame.width, w.frame.height, w.isVisible ? "yes" : "no"))
                } else { print("settings window not found") }
                exit(0)
            }
            app.run()
        }
    }

    // "--selftest-view <port> <png>": renders hostile HTML in the locked view; the server on <port> must see nothing.
    static func view(_ args: [String]) {
        if args.count == 4, args[1] == "--selftest-view" {
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            let u = "http://127.0.0.1:\(args[2])"
            let hostile = "<title>still</title><h3>Static content</h3><svg width='120' height='40'><rect width='120' height='40' fill='orange'/></svg>"
                + "<script>document.title='script ran'; fetch('\(u)/script')</script><img src='\(u)/img'><link rel='stylesheet' href='\(u)/css'>"
                + "<iframe src='\(u)/frame'></iframe><meta http-equiv='refresh' content='0;url=\(u)/refresh'><div style=\"background:url('\(u)/bg');width:20px;height:20px\"></div>"
                + "<object data='\(u)/object'></object><video src='\(u)/video' autoplay></video><style>@import '\(u)/import'; @font-face{font-family:x;src:url('\(u)/font')} b{font-family:x}</style><b>font</b>"
                + "<form action='\(u)/form'></form><svg><image href='\(u)/svgimage' width='10' height='10'/></svg>"
            let view = WebLock.makeView(), lock = WebLock()
            let window = NSWindow(contentRect: view.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = view; window.orderFrontRegardless()
            // The control run loads the same page with no protection, to show the test can detect a leak.
            if ProcessInfo.processInfo.environment["CA_VIEW_CONTROL"] != nil {
                view.configuration.defaultWebpagePreferences.allowsContentJavaScript = true
                view.loadHTMLString(hostile, baseURL: nil)
            } else {
                lock.load(hostile, into: view)   // unfiltered on purpose: the view itself must hold
            }
            Task { @MainActor in
                try? await Task.sleep(for: .seconds(4))
                print("title:", view.title ?? "")
                view.takeSnapshot(with: nil) { image, _ in
                    if let tiff = image?.tiffRepresentation, let png = NSBitmapImageRep(data: tiff)?.representation(using: .png, properties: [:]) {
                        try? png.write(to: URL(fileURLWithPath: args[3])); print("rendered: yes")
                    } else { print("rendered: no") }
                    exit(view.title == "still" ? 0 : 1)
                }
            }
            app.run()
        }
    }

    // "--selftest-access <file>": run through "open". Says only whether the app may read these; it asks and reads nothing.
    static func access(_ args: [String]) {
        if args.count == 3, args[1] == "--selftest-access" {
            Task { @MainActor in
                try? "calendar access: \(MacTools.hasAccess(.event))\nreminders access: \(MacTools.hasAccess(.reminder))\naccessibility access: \(Selection.allowed())\nscreen access: \(ScreenLook.allowed)\n".write(toFile: args[2], atomically: true, encoding: .utf8)
                exit(0)
            }
            RunLoop.main.run()
        }
    }

    // "--selftest-windows <file>": run through "open", to see what the app itself can read. Counts only.
    static func windows(_ args: [String]) {
        if args.count == 3, args[1] == "--selftest-windows" {
            Task { @MainActor in
                let windows = WindowList.current(), screens = WindowList.screens()
                let line = "screen recording permission: \(CGPreflightScreenCaptureAccess())\nwindow outlines: \(windows.count)\nplaces behind windows: \(HidingPlaces.behindWindows(windows, screens: screens).count)\nplaces at screen edges: \(HidingPlaces.behindScreen(screens).count)\n"
                try? line.write(toFile: args[2], atomically: true, encoding: .utf8)
                exit(0)
            }
            RunLoop.main.run()
        }
    }

    // "--selftest-settings <file>": the real Settings window is only as tall as what is open in it, lists what macOS
    // must still allow, and keeps the switches the user removed out. Pictures: <file>-folded.png, <file>-open.png.
    static func settingsWindow(_ args: [String]) {
        if args.count == 3, args[1] == "--selftest-settings" {
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            Task { @MainActor in
                UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "language": "en"], forName: UserDefaults.argumentDomain)
                var lines: [String] = [], wrong = 0
                func check(_ what: String, _ ok: Bool) { lines.append((ok ? "  ok    " : "  FAIL  ") + what); if !ok { wrong += 1 } }
                @MainActor func pause() async { try? await Task.sleep(for: .milliseconds(700)) }
                // A test copy keeps its judge key in memory: the login Keychain, with the user's real key, is never touched.
                // Only reading is tried here: a test that saved or deleted would touch the user's key if a guard were lost.
                let before = JudgeKey.testKey; JudgeKey.testKey = "test-key"; let kept = JudgeKey.read() == "test-key"; JudgeKey.testKey = before
                check("judge key: a test copy reads it from memory only", kept)
                @MainActor func picture(_ w: NSWindow, _ name: String) {
                    guard let view = w.contentView?.superview ?? w.contentView, let rep = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { return }
                    view.cacheDisplay(in: view.bounds, to: rep)
                    try? rep.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: args[2] + "-" + name + ".png"))
                }
                Permission.testing = [.microphone: true, .speech: true, .accessibility: false, .screen: true, .calendar: true]
                func open(_ page: SettingsPage, folds: String = "") { UserDefaults.standard.set(folds, forKey: "settingsOpen"); UserDefaults.standard.set(page.rawValue, forKey: "settingsTab") }
                open(.general)
                let m = Model(); m.testSend = { _ in }
                let settings = SettingsWindow(); settings.show(m); await pause()
                guard let w = settings.window else { check("the window opens", false); exit(1) }
                @MainActor func scrolls(in v: NSView) -> [NSScrollView] { (v as? NSScrollView).map { [$0] } ?? v.subviews.flatMap(scrolls) }
                // The page's own scroll view (the sidebar has one too, on the left), with something in it no wider than the window shows.
                @MainActor func pageFits() -> Bool {
                    guard let page = scrolls(in: w.contentView!).filter({ !$0.isHiddenOrHasHiddenAncestor }).max(by: { $0.frame.width < $1.frame.width }), let doc = page.documentView else { return false }
                    return page.frame.width > 400 && doc.frame.height > 60 && doc.frame.width <= page.frame.width + 1
                }
                let size = w.contentLayoutRect.size
                giveTestPastimes(); CharacterPack.setRemoved("kite", of: "octopus", true)
                var pages: [String] = []
                for lang in ["en", "uk"] {
                    UserDefaults.standard.setVolatileDomain(["speak": false, "wake": true, "language": lang], forName: UserDefaults.argumentDomain)
                    for page in SettingsPage.allCases {
                        open(page, folds: "briefingTopics,scenesBuiltIn,scenesMade,clothesMade,privateApps,conversationMore,builderMore,newsWaiting,newsLater,newsLooks"); await pause()
                        picture(w, page.rawValue + "-" + lang)
                        pages.append("\(page.rawValue) \(lang)\(pageFits() && w.contentLayoutRect.size == size ? "" : " NO")")
                    }
                    let titles = SettingsPage.allCases.map(\.title)
                    check("ten pages, each with its own name (\(lang)): \(titles.joined(separator: ", "))", titles.count == 10 && Set(titles).count == 10
                          && (lang == "en" || titles.filter { $0.range(of: "[a-z]", options: .regularExpression) != nil } == ["Claude"]))
                }
                UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "language": "en"], forName: UserDefaults.argumentDomain)
                CharacterPack.setRemoved("kite", of: "octopus", false)
                check("every page shows in the same window, in both languages (\(pages.filter { $0.hasSuffix("NO") }.joined(separator: ", ")))", !pages.contains { $0.hasSuffix("NO") })
                check("a page kept from before 1.7.2 opens the page that has its settings", SettingsPage.kept("scenes") == .character && ["briefing", "follows", "news", "interruptions"].allSatisfy { SettingsPage.kept($0) == .notifications }
                      && SettingsPage.kept("memory") == .memory && SettingsPage.kept("settings") == .general && SettingsPage.kept("") == .general)
                let sampleTime = Date()
                m.facts = [
                    Fact(n: 1, category: "feed", source: "Tiny Machines", text: "Building a clock from paper", added: sampleTime),
                    Fact(n: 2, category: "task", source: "Workshop", text: "Order paper", added: sampleTime, told: sampleTime)]
                m.lookHealth.receive(id: 1, outcome: "error", failure: "network", now: sampleTime)
                open(.notifications, folds: "newsWaiting,newsLater,newsLooks"); await pause()
                picture(w, "queue")
                check("the page with what waits shows", pageFits())
                let shown = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
                UserDefaults.standard.setVolatileDomain(shown.merging(["language": "uk"]) { $1 }, forName: UserDefaults.argumentDomain); open(.general); await pause(); open(.notifications, folds: "newsWaiting,newsLater,newsLooks"); await pause(); picture(w, "queue-uk")
                UserDefaults.standard.setVolatileDomain(shown, forName: UserDefaults.argumentDomain); open(.general); await pause(); open(.notifications); await pause()
                m.presenting = true; await pause(); picture(w, "queue-private")
                m.presenting = false; m.facts = []; m.lookHealth = LookHealth()
                // One switch for TypeSafe: without a key it asks for one, and nothing is on or sent before that.
                do {
                    let before = JudgeKey.testKey; JudgeKey.testKey = ""
                    var sent = 0; m.testSend = { if $0["type"] as? String == "judge" { sent += 1 } }
                    let v = SettingsView(model: m); v.judgeForm.saved = false; UserDefaults.standard.set(false, forKey: "judge")
                    v.switchJudge(true)
                    check("TypeSafe: switched on without a key it only asks for one", !UserDefaults.standard.bool(forKey: "judge") && sent == 0)
                    let form = JudgeForm(); form.saved = false; form.asking = true; form.key = "one"
                    let first = form.kept(on: false) && form.saved && form.key.isEmpty && !form.asking
                    form.asking = true
                    check("TypeSafe: the first key switches it on, a replaced one leaves the switch as it was", first && !form.kept(on: false) && form.kept(on: true) && !form.asking)
                    JudgeKey.testKey = before; UserDefaults.standard.removeObject(forKey: "judge"); m.testSend = { _ in }
                }
                // YouTube: cancelled, the form keeps nothing; connected, the page shows it.
                do {
                    let before = YouTubeKey.testKey, fetch = m.fetchFeed, kept = m.follows, file = m.followFile; YouTubeKey.testKey = ""; m.followFile = nil
                    m.fetchFeed = { r in (Data("{\"error\":{\"errors\":[{\"reason\":\"subscriptionForbidden\"}]}}".utf8), HTTPURLResponse(url: r.url!, statusCode: 403, httpVersion: nil, headerFields: nil)!) }
                    let form = YouTubeForm(); form.handle = "@me"; form.key = "k"; await form.find(m)
                    let said = form.problem == .hidden && form.found == nil && m.youtube == nil && YouTubeKey.testKey.isEmpty
                    form.clear()
                    check("YouTube: a refused reading says why, and nothing is kept", said && form.key.isEmpty && YouTubeKey.testKey.isEmpty)
                    let ids = (1...8).map { "UC" + String(format: "%022d", $0) }
                    m.follows = ids.map { var f = Follow(name: "Channel \($0.suffix(1))", kind: .feed, source: YouTube.feed($0)); f.list = YouTube.tag; return f }
                    m.youtube = YouTubeList(handle: "@me", channel: ids[0], dropped: [ids[1]], gone: Array(ids[2...]), checked: Date(), tried: Date(), problem: .service)
                    open(.connections); await pause(); picture(w, "youtube"); let connected = pageFits()
                    open(.notifications, folds: "youtubeFollows"); await pause(); picture(w, "youtube-follows")
                    check("YouTube: connected, it fits both pages", connected && pageFits())
                    m.youtube = nil; m.follows = kept; m.fetchFeed = fetch; m.followFile = file; YouTubeKey.testKey = before
                }
                // Holiday calendars: a list added to and taken from, kept as ids, a line each.
                do {
                    let kept = UserDefaults.standard.string(forKey: "holidayCalendars"); UserDefaults.standard.set("", forKey: "holidayCalendars")
                    let v = SettingsView(model: m)
                    v.chooseHoliday("b", true); v.chooseHoliday("a", true); v.chooseHoliday("a", true); let two = Model.holidayCalendars
                    v.chooseHoliday("b", false)
                    check("holiday calendars: added once, and removed", two == ["a", "b"] && Model.holidayCalendars == ["a"])
                    // On the open page: a click shows at once, without leaving it and coming back.
                    UserDefaults.standard.set("", forKey: "holidayCalendars"); MacTools.testCalendars = [("h", "Holidays", "iCloud"), ("w", "Work", "")]
                    @MainActor func height() -> CGFloat {
                        var most: CGFloat = 0, views = [w.contentView].compactMap { $0 }
                        while let one = views.popLast() { if let s = one as? NSScrollView { most = max(most, s.documentView?.frame.height ?? 0) }; views += one.subviews }
                        return most
                    }
                    open(.general); await pause(); open(.connections); await pause(); let before = height()
                    SettingsView(model: m).chooseHoliday("h", true); await pause(); let added = height(); picture(w, "calendars")
                    SettingsView(model: m).chooseHoliday("h", false); await pause()
                    check("holiday calendars: added or removed, the open page shows it at once", before > 0 && added > before && height() == before)
                    // A calendar turned off: kept, counted on the open page, and only that one left out of what is read.
                    let keptOff = UserDefaults.standard.string(forKey: "calendarsOff"); UserDefaults.standard.set("", forKey: "calendarsOff")
                    let folds = UserDefaults.standard.string(forKey: "settingsOpen"); UserDefaults.standard.set("calendarsRead", forKey: "settingsOpen")
                    v.readCalendar("w", false); await pause(); picture(w, "calendars-off"); let one = MacTools.calendarsOff
                    v.readCalendar("w", true)
                    check("calendars: one turned off is kept, and back on it is not", one == ["w"] && MacTools.calendarsOff.isEmpty)
                    check("calendars: all on reads all, one off the rest, all off none",
                          MacTools.readable(["a", "b"], off: ["gone"]) == nil && MacTools.readable(["a", "b"], off: ["a"]) == ["b"] && MacTools.readable(["a"], off: ["a"]) == [])
                    UserDefaults.standard.set(folds, forKey: "settingsOpen"); UserDefaults.standard.set(keptOff, forKey: "calendarsOff")
                    MacTools.testCalendars = nil
                    UserDefaults.standard.set(kept, forKey: "holidayCalendars")
                }
                for f in [FollowForm.Kind.site, .youtube, .topic, .folder] {
                    let form = FollowForm(); form.start(m); form.kind = f; if f == .site { form.problem = "…"; form.noFeed = true }
                    let host = NSHostingView(rootView: FollowSheet(form: form, model: m)); host.frame.size = host.fittingSize
                    let sheet = NSWindow(contentRect: host.frame, styleMask: [.titled], backing: .buffered, defer: false); sheet.isReleasedWhenClosed = false
                    sheet.contentView = host; sheet.orderFront(nil); await pause(); picture(sheet, "follow-" + f.rawValue)
                    check("the form for a \(f.rawValue) fits its window", host.fittingSize.height > 120 && host.fittingSize.height < 520); sheet.close()
                }
                // Tools with their own window: which file opens where, the window for a dropped file, none while the screen is shared.
                do {
                    let kinds = ["a.PDF", "b.mov", "c.mp3", "d.txt", "e"].map { ToolWindow.opens("/x/" + $0) }
                    check("a dropped PDF can be slides, a clip can have captions, anything else is only a file", kinds == [.slides, .captions, .captions, nil, nil])
                    let tools = ToolWindows()
                    for tool in ToolWindow.allCases { tools.show(tool, m); await pause(); if let t = tools.open[tool] { picture(t, "tool-" + tool.rawValue) } }
                    check("each tool opens a window of its own", tools.open.count == 3)
                    tools.open[.captions]?.close()
                    check("closed, it is forgotten, so its clip can't go on playing", tools.open[.captions] == nil)
                    m.presenting = true; tools.show(.captions, m)
                    check("no tool opens while the screen is shared", tools.open[.captions] == nil)
                    m.presenting = false; tools.open.values.forEach { $0.close() }
                    var opened: ToolWindow?, answers: [Bool] = []
                    m.openTool = { tool, _ in opened = tool }; m.testSend = { if $0["type"] as? String == "app_result" { answers.append($0["ok"] as? Bool ?? false) } }
                    m.busy = true
                    m.appTool(["id": 1, "name": "open_tool", "args": ["tool": "slides"]]); m.appTool(["id": 2, "name": "open_tool", "args": ["tool": "nope"]])
                    m.busy = false; m.testSend = { _ in }; m.openTool = nil
                    check("open_tool opens a known window only", opened == .slides && answers == [true, false])
                }
                check("a look uses the conversation's model, Sonnet for Haiku", Model.lookModel("haiku") == "sonnet" && Model.lookModel("opus") == "opus")
                UserDefaults.standard.removeObject(forKey: "settingsTab"); UserDefaults.standard.removeObject(forKey: "settingsOpen")
                check("what macOS must still allow is what is missing, in a fixed order", Permission.missing == [.accessibility])
                if let firstRun = UserDefaults(suiteName: "local.buddy.test.first") {
                    firstRun.removePersistentDomain(forName: "local.buddy.test.first")
                    let first = Permission.firstStart(firstRun), second = Permission.firstStart(firstRun)
                    firstRun.removePersistentDomain(forName: "local.buddy.test.first")
                    check("the first start opens Settings on what is missing, and only the first", first && !second)
                }
                Permission.testing = Dictionary(uniqueKeysWithValues: Permission.allCases.map { ($0, true) })
                check("with everything allowed, nothing is listed", Permission.missing.isEmpty)
                Permission.testing = [.microphone: true, .speech: false, .accessibility: true, .screen: true, .calendar: true]
                check("a refused Speech Recognition is listed, after the microphone, so it can be allowed again", Permission.missing == [.speech] && Permission.allCases.firstIndex(of: .speech) == 1)
                Permission.testing = Dictionary(uniqueKeysWithValues: Permission.allCases.map { ($0, true) })
                check("a new voice says the user's words", Model.voiceSample == "Hi, I'm \(Persona.name). Let's have some fun together!")
                if let store = UserDefaults(suiteName: "buddy-settings-test") {
                    store.set(false, forKey: "selectedText"); store.set(false, forKey: "lookAtScreen"); store.set(false, forKey: "whisper"); store.set("haiku", forKey: "conversationModel")
                    Prefs.register(store)
                    check("an off stored for a switch made always-on no longer counts; other choices stay", store.bool(forKey: "selectedText") && store.bool(forKey: "lookAtScreen") && store.bool(forKey: "whisper") && store.string(forKey: "conversationModel") == "haiku")
                    store.removePersistentDomain(forName: "buddy-settings-test")
                }
                try? (lines.joined(separator: "\n") + "\nfailures: \(wrong)\n").write(toFile: args[2], atomically: true, encoding: .utf8)
                exit(wrong == 0 ? 0 : 1)
            }
            RunLoop.main.run()
        }
    }

    // "--selftest-typing-window <file>": the real window takes the keyboard for the line and gives it back.
    static func typingWindow(_ args: [String]) {
        if args.count == 3, args[1] == "--selftest-typing-window" {
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            Task { @MainActor in
                UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "language": "en", "selectedText": false, "screenshotOffers": false, "dueAlerts": false], forName: UserDefaults.argumentDomain)
                var lines: [String] = [], wrong = 0
                func check(_ what: String, _ ok: Bool) { lines.append((ok ? "  ok    " : "  FAIL  ") + what); if !ok { wrong += 1 } }
                // Keys pressed on the real keyboard while check.sh runs would land in the line the test types
                // into (or close it), so they are dropped here; the test's own keys go straight to the window, past this.
                let realKeys = NSEvent.addLocalMonitorForEvents(matching: [.keyDown, .keyUp, .flagsChanged]) { _ in nil }
                defer { if let realKeys { NSEvent.removeMonitor(realKeys) } }
                let delegate = AppDelegate()
                delegate.makePanel(); delegate.panel.orderFrontRegardless()
                delegate.watchTyping()
                let m = delegate.model
                var asked: [String] = []; m.testSend = { if $0["type"] as? String == "user" { asked.append($0["text"] as? String ?? "") } }
                @MainActor func pause() async { try? await Task.sleep(for: .milliseconds(500)) }
                @MainActor func editor() -> NSTextView? { delegate.panel.firstResponder as? NSTextView }
                @MainActor func key(_ code: UInt16, _ characters: String) {
                    for type in [NSEvent.EventType.keyDown, .keyUp] {
                        if let e = NSEvent.keyEvent(with: type, location: .zero, modifierFlags: [], timestamp: 0, windowNumber: delegate.panel.windowNumber, context: nil, characters: characters, charactersIgnoringModifiers: characters, isARepeat: false, keyCode: code) { delegate.panel.sendEvent(e) }
                    }
                }
                await pause()
                check("at first the window leaves the keyboard alone", !delegate.panel.isKeyWindow)
                delegate.watchSharingVisibility()
                defer { UserDefaults.standard.removeObject(forKey: "hideBuddyWhileSharing") }
                m.presenting = true; delegate.followToDesktop()
                check("while the screen is shared, going to another desktop doesn't bring it back", !delegate.panel.isVisible)
                m.hideBuddyWhileSharing = false
                check("switching off during a share brings Buddy back", delegate.panel.isVisible)
                delegate.followToDesktop()
                check("a demo follows desktop changes", delegate.panel.isVisible)
                m.hideBuddyWhileSharing = true
                check("switching privacy back on hides Buddy immediately", !delegate.panel.isVisible)
                m.presenting = false; delegate.panel.alphaValue = 1
                check("capture ending restores Buddy", delegate.panel.isVisible)
                // After a desktop switch it walks in from beyond the edge on the side of the desktop it left, and stays just inside.
                m.reduceMotion = { false }; delegate.makeErrands()
                // A walk that sets off is answered nil, as a walk; only with no walker at all is it "not up yet".
                let walkAnswer = m.walkTo?(delegate.anchor, { _ in })
                check("a walk asked for that sets off is answered as going, not as the app not being up", m.walkTo != nil && walkAnswer == nil)
                try? await Task.sleep(for: .milliseconds(300))      // that walk over
                if let display = NSScreen.screens.first(where: { $0.frame.contains(delegate.anchor) }) ?? NSScreen.main {
                    let whole = display.frame, screen = display.visibleFrame
                    let y = delegate.anchor.y, near = { (a: NSPoint, b: NSPoint) in abs(a.x - b.x) < 2 && abs(a.y - b.y) < 2 }
                    let left = AppDelegate.entering(from: 1, screen: whole, visible: screen, height: y), right = AppDelegate.entering(from: -1, screen: whole, visible: screen, height: y)
                    let shape = whole.contains(left.from) && whole.contains(right.from) && left.from.x - mascotWidth / 2 < whole.minX && right.from.x + mascotWidth / 2 > whole.maxX
                    delegate.followToDesktop(step: 1)
                    try? await Task.sleep(for: .milliseconds(100)); let goesRight = m.walkDir == 1 && m.errandMood == .running
                    let outside = abs(delegate.anchor.y - y) < 2 && delegate.anchor.x < left.to.x
                    try? await Task.sleep(for: .milliseconds(1300))
                    let inside = near(delegate.anchor, left.to) && delegate.content.minX >= screen.minX - 1      // its cloud fits there
                    delegate.followToDesktop(step: 1); try? await Task.sleep(for: .milliseconds(200)); delegate.followToDesktop(step: -1)
                    let restarted = near(delegate.anchor, right.from)
                    try? await Task.sleep(for: .milliseconds(60)); let fromThere = delegate.anchor.x > right.to.x - 2 && m.walkDir == -1
                    try? await Task.sleep(for: .milliseconds(1300))
                    let twice = near(delegate.anchor, right.to) && delegate.content.maxX <= screen.maxX + 1
                    delegate.followToDesktop(step: 1); try? await Task.sleep(for: .milliseconds(150)); m.busy = true
                    let cut = near(delegate.anchor, left.to); m.busy = false
                    // A conversation open and waiting for the next words doesn't keep it from walking in.
                    try? await Task.sleep(for: .milliseconds(300)); m.awake = true
                    delegate.followToDesktop(step: 1); try? await Task.sleep(for: .milliseconds(100))
                    let walksAwake = m.errandMood == .running && delegate.anchor.x < left.to.x
                    try? await Task.sleep(for: .milliseconds(1300))
                    // Words still being heard (Fn held) or turned into text are not waiting: it appears where it stands.
                    m.holding = true; delegate.followToDesktop(step: 1); try? await Task.sleep(for: .milliseconds(100))
                    let heldStays = near(delegate.anchor, left.to); m.holding = false
                    m.transcribing = true; delegate.followToDesktop(step: -1); try? await Task.sleep(for: .milliseconds(100))
                    let transcribingStays = near(delegate.anchor, left.to); m.transcribing = false; m.awake = false
                    check("with the conversation open and waiting, a desktop switch still walks it in from the edge; while words are held or turned into text, it appears where it stands",
                          walksAwake && heldStays && transcribingStays)
                    check("after a desktop switch it walks in from the edge on the side it left and stays just inside, its cloud on screen; a second switch on the way starts at the new edge; a request leaves it inside; it runs facing the way it goes",
                          shape && goesRight && outside && inside && restarted && fromThere && twice && cut)
                }
                delegate.panel.alphaValue = 1
                // Observe the first successful focus within the same 500 ms budget.
                // Record readiness separately from later loss of keyboard ownership.
                @MainActor func expectFocus(_ label: String) async {
                    let clock = ContinuousClock()
                    let deadline = clock.now.advanced(by: .milliseconds(500))
                    @MainActor func ready() -> Bool { delegate.panel.isKeyWindow && editor()?.delegate is KeyField.Field }
                    while !ready() && clock.now < deadline {
                        try? await Task.sleep(for: .milliseconds(10))
                    }
                    check(label, ready())
                    if !ready() {
                        print("focus: typing=\(m.typing) visible=\(delegate.panel.isVisible) key=\(delegate.panel.isKeyWindow) editor=\(editor() != nil)")
                    }
                }
                m.summonTyping()
                await expectFocus("the line takes the keyboard at once")
                // The creature and its line, not the whole screen (the view counts from the top).
                if let view = delegate.panel.contentView, case let part = view.convert(delegate.content.offsetBy(dx: -delegate.panel.frame.minX, dy: -delegate.panel.frame.minY), from: nil), let shot = view.bitmapImageRepForCachingDisplay(in: part) {
                    view.cacheDisplay(in: part, to: shot)
                    try? shot.representation(using: .png, properties: [:])?.write(to: URL(fileURLWithPath: args[2] + ".png"))
                }
                editor()?.insertText("привіт world", replacementRange: NSRange(location: NSNotFound, length: 0)); await pause()
                // A key on the real keyboard meanwhile, as one comes: through the app's event queue.
                if let e = NSEvent.keyEvent(with: .keyDown, location: .zero, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: delegate.panel.windowNumber, context: nil, characters: "x", charactersIgnoringModifiers: "x", isARepeat: false, keyCode: 7) { NSApp.postEvent(e, atStart: false) }
                await pause()
                check("what is typed arrives, and a key pressed on the real keyboard meanwhile doesn't" + (m.typed == "привіт world" ? "" : " (got: \(m.typed))"), m.typed == "привіт world")
                key(53, "\u{1b}"); await pause()
                check("Esc closes it and the keyboard is given back", !m.typing && !delegate.panel.isKeyWindow && delegate.panel.isVisible)
                m.summonTyping(); await pause()
                editor()?.insertText("tell me a joke", replacementRange: NSRange(location: NSNotFound, length: 0)); await pause()
                key(36, "\r"); await pause()
                check("Enter sends it and gives the keyboard back", asked == ["tell me a joke"] && !m.typing && !delegate.panel.isKeyWindow)
                m.receive(["type": "done", "ok": true, "stopped": false, "error": ""]); await pause()
                m.summonTyping()
                await expectFocus("a second line takes the keyboard again")
                m.cancelTyping()
                // Stroking, on the real window's geometry: over the creature, and above it.
                @MainActor func strokes(_ height: Double) {
                    for i in 0..<40 { let k = i % 8; delegate.lookForStroking(pointer: NSPoint(x: delegate.anchor.x - 20 + Double(k < 4 ? k : 8 - k) * 10, y: delegate.anchor.y + height), buttons: 0, time: Double(i) * 0.05) }
                }
                let later = Date().addingTimeInterval(1)
                strokes(150); check("stroking the air above it does nothing", m.mood(at: later) != .petted)
                strokes(50); check("stroking the creature pleases it", m.mood(at: later) == .petted)
                // Performing: drawn on the layer around the mascot, and clicks pass through it.
                let hop: [String: Any] = ["name": "hop", "about": "hops", "when": "any", "fps": 15, "seconds": 2, "frames": (0..<30).map { i in [["r", Double(i), 0, 1, 1, "#ffffff", 1]] }]
                m.perform(Performance(name: "hop", scene: .init(script: "scene = { }", film: Film(hop)!)), now: Date().addingTimeInterval(20))       // after the stroke has worn off
                let during = Date().addingTimeInterval(20.4)
                delegate.updateStage(now: during)
                let stage = delegate.stageFrame
                check("while performing, the stage is drawn on the layer over the mascot", stage != nil && abs((stage?.midX ?? 0) - delegate.anchor.x) < 1 && abs((stage?.minY ?? 0) - delegate.anchor.y) < 1 && (stage?.height ?? 0) >= 290)
                // The layer: as large as the screen, taking a click only over the creature or the open cloud.
                let layer = delegate.panel.frame, screenOf = NSScreen.screens.first { $0.frame.contains(delegate.anchor) }?.frame
                delegate.passClicks(pointer: NSPoint(x: delegate.anchor.x, y: delegate.anchor.y + 50)); let onCreature = !delegate.panel.ignoresMouseEvents
                delegate.passClicks(pointer: NSPoint(x: delegate.anchor.x, y: delegate.anchor.y + 150)); let onStageAir = delegate.panel.ignoresMouseEvents
                delegate.passClicks(pointer: NSPoint(x: layer.minX + 5, y: layer.maxY - 5)); let elsewhere = delegate.panel.ignoresMouseEvents
                check("the layer covers the creature's screen and takes clicks only over the creature, not the stage's air or elsewhere", layer == screenOf && onCreature && onStageAir && elsewhere)
                delegate.updateStage(now: during.addingTimeInterval(3))
                check("and the stage goes when it is over", delegate.stageFrame == nil)
                m.text = "An answer in the cloud."; try? await Task.sleep(for: .milliseconds(600))
                let cloud = delegate.cloudFrame
                delegate.passClicks(pointer: NSPoint(x: cloud.midX, y: cloud.midY)); let onCloud = !delegate.panel.ignoresMouseEvents
                check("an open cloud takes clicks too", !cloud.isEmpty && cloud.minY > delegate.anchor.y + 60 && onCloud)
                do {    // What it perceives of itself: from the top left of the main screen, as the windows are.
                    delegate.wirePerception()
                    let top = NSScreen.screens.first?.frame.maxY ?? 0, me = m.creatureFrame().map { WindowList.flip($0, top) }
                    let cloudTold = m.ownThings().first { $0.what.contains("cloud") }?.frames.first.map { WindowList.flip($0, top) }
                    check("desktop: where the creature and its open cloud are, as it perceives them", me.map { abs($0.midX - delegate.anchor.x) < 2 && $0.minY >= delegate.anchor.y - 30 } == true
                          && cloudTold.map { abs($0.midX - cloud.midX) < 1 && abs($0.minY - cloud.minY) < 1 } == true)
                }
                m.text = ""
                // Hiding behind a window: the peek is put just below that window, not above everything.
                let behind = NSWindow(contentRect: NSRect(x: 300, y: 300, width: 400, height: 300), styleMask: [.titled], backing: .buffered, defer: false)
                behind.orderFrontRegardless()
                let top = NSScreen.screens.first?.frame.maxY ?? 0, edge = WindowList.flip(behind.frame, top)
                delegate.show(Peek(spot: Spot(part: .head, anchor: CGPoint(x: edge.midX, y: edge.minY), host: Win(id: behind.windowNumber, frame: edge)), since: Date()))
                try? await Task.sleep(for: .milliseconds(300))      // for the window server to list them
                // The window server's order, front to back (NSApp.orderedWindows leaves panels out).
                let order = (CGWindowListCopyWindowInfo(.optionOnScreenOnly, kCGNullWindowID) as? [[String: Any]] ?? []).compactMap { $0[kCGWindowNumber as String] as? Int }
                let peekAt = delegate.peekPanel.flatMap { order.firstIndex(of: $0.windowNumber) }, hostAt = order.firstIndex(of: behind.windowNumber)
                check("a peek from behind a window is just below that window", delegate.peekPanel?.level == .normal && peekAt != nil && hostAt != nil && peekAt! == hostAt! + 1)
                delegate.show(Peek(spot: Spot(part: .legs, anchor: CGPoint(x: 400, y: 0), host: nil), since: Date()))
                check("and one from behind the screen's edge floats", delegate.peekPanel?.level == .statusBar && delegate.peekPanel?.isVisible == true)
                delegate.show(nil); behind.orderOut(nil)
                try? (lines.joined(separator: "\n") + "\nfailures: \(wrong)\n").write(toFile: args[2], atomically: true, encoding: .utf8)
                exit(wrong == 0 ? 0 : 1)
            }
            app.run()
        }
    }

    // "--selftest-keys": the double-tap rules, with made-up key timings.
    static func keys(_ args: [String]) {
        if args.count == 2, args[1] == "--selftest-keys" {
            var wrong = 0
            func check(_ what: String, _ ok: Bool) { print(ok ? "  ok   " : "  FAIL ", what); if !ok { wrong += 1 } }
                // The call key the user chose: held alone it calls; with another modifier it is a shortcut.
                func state(_ key: CallKey, _ flags: CGEventFlags, _ down: Set<CGKeyCode> = []) -> (held: Bool, others: Bool) { key.state(flags: flags) { down.contains($0) } }
                check("call key: Fn alone, and not with another modifier", state(.fn, .maskSecondaryFn) == (true, false) && state(.fn, [.maskSecondaryFn, .maskCommand]).others && !state(.fn, .maskAlternate).held)
                check("call key: the keys that raise the Fn flag by themselves are the arrows, the page keys and the F-keys, never Space, Fn or a modifier", CallKey.fnMates.count == 30 && Set(CallKey.fnMates).count == 30 && [123, 124, 125, 126, 116, 121, 115, 119, 117, 114, 122, 111].allSatisfy(CallKey.fnMates.contains) && ![49, 63, 54, 55, 56, 58, 59, 61, 62].contains(where: CallKey.fnMates.contains))
                check("call key: the right Option, not the left one", state(.rightOption, .maskAlternate, [61]) == (true, false) && !state(.rightOption, .maskAlternate, [58]).held && state(.rightOption, .maskAlternate, [61, 58]).others)
                check("call key: right Command and right Control", state(.rightCommand, .maskCommand, [54]) == (true, false) && state(.rightControl, .maskControl, [62]) == (true, false) && state(.rightCommand, [.maskCommand, .maskShift], [54]).others)
                check("call key: Control and Option together", state(.controlOption, [.maskControl, .maskAlternate]) == (true, false) && !state(.controlOption, .maskControl).held && state(.controlOption, [.maskControl, .maskAlternate, .maskCommand]).others)
                check("settings: every default lives in one table, and agrees with Settings", Prefs.defaults["performances"] as? Bool == true && Prefs.defaults["followUp"] as? Double == 60 && Prefs.defaults["boardReminders"] as? String == "on" && Prefs.defaults["speechSpeed"] as? Double == 1.0 && Prefs.defaults.count >= 29)
                do {
                    let kept = try? Data(contentsOf: Setup.userFile)
                    try? Data("{\"secretPaths\": [\"~/x\"],".utf8).write(to: Setup.userFile)
                    let refused = !Setup.set("testChoice", true), untouched = (try? String(contentsOf: Setup.userFile, encoding: .utf8)) == "{\"secretPaths\": [\"~/x\"],"
                    let shown = Setup.userFileBroken
                    if let kept { try? kept.write(to: Setup.userFile) } else { try? FileManager.default.removeItem(at: Setup.userFile) }
                    check("setup: a settings file that can't be read is left as it is, not written over with one choice, and Settings is told", refused && untouched && shown && !Setup.userFileBroken)
                }
                check("setup: tests have their own settings folder, and a choice is kept there", Setup.userFolder.path == ProcessInfo.processInfo.environment["CA_USER_FOLDER"] && Setup.set("testChoice", false) && Setup.all["testChoice"] as? Bool == false && Setup.set("testChoice", nil)
                      && Setup.shorten(Setup.home + "/Documents") == "~/Documents" && Setup.expand("~/x") == Setup.home + "/x" && Setup.boardFile?.lastPathComponent == "Board.md")
                do {
                    // A first launch: Settings opens on its first page, whatever was open last.
                    let d = UserDefaults(suiteName: "ca-selftest-setup")!; d.removePersistentDomain(forName: "ca-selftest-setup")
                    d.set("memory", forKey: "settingsTab")
                    Model.openAtSetup(d)
                    check("first launch: Settings opens on General", d.string(forKey: "settingsTab") == "general")
                    d.removePersistentDomain(forName: "ca-selftest-setup")
                    // The notes folder is made ready to use: its own folder with Documents, and the daily notes' folder.
                    let hadFile = FileManager.default.fileExists(atPath: Setup.userFile.path), kept = Setup.user["vault"]
                    let folder = Setup.home + "/.ca-selftest-notes-\(ProcessInfo.processInfo.processIdentifier)"
                    Setup.set("vault", nil); Setup.set("node", "/x/node"); let newWithOthers = Setup.isNew
                    Setup.set("node", nil)
                    Setup.set("vault", folder); Setup.ensureNotesFolder()
                    check("first launch: it is one while no notes folder is written, whatever setup.sh wrote", newWithOthers && !Setup.isNew)
                    let made = ["Assistant/Documents", "Notes"].allSatisfy { FileManager.default.fileExists(atPath: folder + "/" + $0) }
                    try? FileManager.default.removeItem(atPath: folder); Setup.set("vault", kept)
                    if !hadFile { try? FileManager.default.removeItem(at: Setup.userFile) }
                    check("first launch: the notes folder is made with its skeleton", made)
                    let block = Setup.merge(["cloud": ["compactAt": 50000, "models": ["haiku": "h"]]], ["cloud": ["compactAt": 80000]])["cloud"] as? [String: Any]
                    check("settings file: a user's file changes one value in a block and keeps the rest", block?["compactAt"] as? Int == 80000 && (block?["models"] as? [String: Any])?["haiku"] as? String == "h")
                }
            // Fn: each step is time, Fn down, Space down, another modifier down, time of the last other key or click.
            func events(_ steps: [(Double, Bool, Bool, Bool, Double)]) -> [FnGesture.Event] {
                var g = FnGesture(); return steps.compactMap { g.feed(time: $0.0, fnDown: $0.1, spaceDown: $0.2, othersDown: $0.3, lastOther: $0.4) }
            }
            let held = stride(from: 10.0, through: 12.0, by: 0.05).map { ($0, true, false, false, 0.0) }
            check("Fn held starts talking after a moment, and letting go sends", events(held + [(12.05, false, false, false, 0)]) == [.holdStarted, .holdEnded])
            check("a short Fn press doesn't talk", events([(10, true, false, false, 0), (10.3, false, false, false, 0)]).isEmpty)
            check("Fn + Space opens typing once", events([(10, true, false, false, 0), (10.1, true, true, false, 10.1), (10.2, true, true, false, 10.1), (10.9, true, false, false, 10.1), (11, false, false, false, 10.1)]) == [.typeLine])
            check("Fn + Space during a hold drops the hold for typing", events(held + [(12.05, true, true, false, 12.05), (12.2, false, false, false, 12.05)]) == [.holdStarted, .typeLine])
            // A key that raises the Fn flag by itself: each step is time, flag up, Space down, time of the last key or click, such a key down.
            typealias Step = (Double, Bool, Bool, Double, Bool)
            func mates(_ steps: [Step]) -> [FnGesture.Event] {
                var g = FnGesture(); return steps.compactMap { g.feed(time: $0.0, fnDown: $0.1, spaceDown: $0.2, othersDown: false, lastOther: $0.3, mateDown: $0.4) }
            }
            func span(_ from: Double, _ to: Double, _ last: Double, mate: Bool = false) -> [Step] { stride(from: from, through: to, by: 0.05).map { ($0, true, false, last, mate) } }
            func up(_ at: Double, _ last: Double) -> [Step] { [(at, false, false, last, false)] }
            let spaced: [Step] = [(10.1, true, true, 10.1, true)]
            check("an arrow held by itself (no repeats, as in a video player) never talks", mates(span(10, 12, 9.99, mate: true) + up(12.05, 9.99)).isEmpty)
            check("nor if the flag outlives the arrow", mates(span(10, 10.05, 9.99, mate: true) + span(10.1, 12, 9.99) + up(12.05, 9.99)).isEmpty)
            check("Fn with an arrow, the arrow let go, Fn kept: still no call", mates(span(10, 10.05, 0) + span(10.1, 10.15, 10.1, mate: true) + span(10.2, 12, 10.1) + up(12.05, 10.1)).isEmpty)
            check("an arrow tapped during a hold cancels it, and it doesn't start again", mates(span(10, 11.05, 0) + span(11.1, 11.1, 0, mate: true) + span(11.15, 13, 0) + up(13.05, 0)) == [.holdStarted, .holdCancelled])
            check("an arrow with Space is not Fn + Space", mates(span(10, 10.05, 9.99, mate: true) + spaced + up(10.3, 10.1)).isEmpty)
            check("after an arrow, a real Fn press calls again", mates(span(10, 10.15, 9.99, mate: true) + up(10.2, 9.99) + span(11, 12, 9.99) + up(12.05, 9.99)) == [.holdStarted, .holdEnded])
            check("Fn with an arrow key while held is cancelled, not sent", events(held + [(12.05, true, false, false, 12.02), (12.1, false, false, false, 12.02)]) == [.holdStarted, .holdCancelled])
            check("Fn with an arrow key before the moment is nothing", events([(10, true, false, false, 0), (10.2, true, false, false, 10.1), (10.9, true, false, false, 10.1), (11, false, false, false, 10.1)]).isEmpty)
            check("Fn with Shift is nothing", events(held.map { ($0.0, true, false, true, 0.0) } + [(12.05, false, false, false, 0)]).isEmpty)
            check("Shift + Space without Fn is nothing", events([(10, false, true, true, 10)]).isEmpty)
            print("failures:", wrong); exit(wrong == 0 ? 0 : 1)
        }
    }

    // "--selftest-whiteboard": drawing on the screen. Marks are checked, the words wait for the first one,
    // the layer never takes a click, and it clears. A picture of fixed marks goes to the temporary folder.
    static func whiteboard(_ args: [String]) {
        if args.count == 2, args[1] == "--selftest-whiteboard" {
            Task { @MainActor in
                UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "language": "en", "followUp": 60.0], forName: UserDefaults.argumentDomain)
                var wrong = 0
                func check(_ what: String, _ ok: Bool) { print(ok ? "  ok   " : "  FAIL ", what); if !ok { wrong += 1 } }
                let good: [String: Any] = ["kind": "arrow", "points": [[0.1, 0.2], [1.7, -3]], "colour": "#00AA00"]
                let marks = Mark.list([good, ["kind": "spiral", "points": [[0.5, 0.5]]], ["kind": "label", "points": [[0.2, 0.2]]], ["kind": "line", "points": [[0.2, 0.2]]],
                                       ["kind": "label", "points": [[0.3, 0.3]], "text": String(repeating: "x", count: 90)], ["kind": "circle", "points": [[0.5, 0.5]], "dashed": true]])
                check("marks: points are held to the screen, unknown kinds and empty labels dropped, text cut", marks.count == 3 && marks[0].points[1] == CGPoint(x: 1, y: 0)
                      && marks[0].colour == "#00aa00" && marks[1].text.count == Mark.longestText && marks[2].dashed && Mark.list(Array(repeating: good, count: 80)).count == Mark.most)
                // Item 40: free-hand paths of up to 64 points, filled boxes, circles and closed paths; up to 200 marks kept, the oldest going.
                let wiggle = (0..<70).map { [Double($0) / 70, 0.5 + 0.1 * sin(Double($0))] }, loop: [[Double]] = [[0.1, 0.1], [0.3, 0.1], [0.2, 0.3], [0.1, 0.1]]
                let painted = Mark.list([["kind": "path", "points": wiggle], ["kind": "line", "points": wiggle], ["kind": "box", "points": [[0.1, 0.1], [0.2, 0.2]], "fill": "#FFCC00"],
                                       ["kind": "line", "points": [[0.1, 0.1], [0.2, 0.2]], "fill": "#ffcc00"], ["kind": "path", "points": loop, "fill": "#00ff00"], ["kind": "path", "points": [[0.5, 0.5]]]])
                let board = Whiteboard(), screenRect = NSRect(x: 0, y: 0, width: 1000, height: 800)
                do {
                    let line = Mark(kind: .line, points: [CGPoint(x: 0.2, y: 0.2), CGPoint(x: 0.8, y: 0.8)])
                    let ellipse = Mark(kind: .circle, points: [CGPoint(x: 0.2, y: 0.2), CGPoint(x: 0.8, y: 0.8)])
                    let centre = line.contact(in: screenRect.size, progress: 0.5)
                    check("pencil follows the line midpoint and starts on top of the ellipse",
                          abs(centre.x - 500) < 0.01 && abs(centre.y - 400) < 0.01 &&
                          abs(ellipse.contact(in: screenRect.size, progress: 0).x - 500) < 0.01 &&
                          abs(marks[2].contact(in: screenRect.size, progress: 0).y - 350) < 0.01)
                    let tracing = Model()
                    tracing.testSend = { _ in }
                    tracing.reduceMotion = { false }
                    let traceBoard = tracing.whiteboard
                    let display = NSRect(x: -5000, y: 1000, width: 1000, height: 800)
                    // A saved pack from before penTip existed, with the pencil lead in the first frame.
                    let rawFilm: [String: Any] = ["fps": 15, "seconds": 1,
                        "frames": Array(repeating: [["r", 16.5, 3.5, 0.35, 0.35, "#404047", 1] as [Any]], count: 15)]
                    let penKey = CharacterPack.chosen.id + "/penning"
                    tracing.films[penKey] = Film(rawFilm)
                    tracing.filmFresh.insert(penKey)
                    var location = CGPoint(x: -4880, y: 1570)
                    var samples = 0, worst = 0.0, animated = true
                    let runner = Errands(model: tracing, anchor: { location }, move: { location = $0 })
                    let contact = traceBoard.$marks.sink { current in
                        let point = location
                        guard tracing.errandMood == .penning else { return }
                        let tip = CGPoint(x: 78.075, y: 68.925)
                        for drawn in current {
                            guard let progress = drawn.progress, progress > 0, progress < 1 else { continue }
                            animated = animated && traceBoard.growing
                            let ink = drawn.mark.contact(in: display.size, progress: progress)
                            worst = max(worst, hypot(point.x + tip.x - display.minX - ink.x, point.y + tip.y - display.maxY + ink.y))
                            samples += 1
                        }
                    }
                    defer { contact.cancel() }
                    tracing.drawMarks = { runner.draw($0, replacing: $1, scene: $2, seconds: $3, begin: $4) }
                    tracing.drawOnScreen([line, ellipse], on: display, act: ("none", 0))
                    let started = !runner.idle
                    let until = Date().addingTimeInterval(8)
                    while !runner.idle && Date() < until { try? await Task.sleep(for: .milliseconds(20)) }
                    check("legacy pencil traces consecutive strokes even with no extra gesture", started && runner.idle && samples > 15 &&
                          animated && !traceBoard.growing && worst < 0.01 && traceBoard.marks.allSatisfy { $0.progress == 1 } && tracing.tracingPose == nil)
                    traceBoard.clear()
                    tracing.drawOnScreen([line, ellipse], on: display, act: ("none", 0))
                    let deadline = Date().addingTimeInterval(9)
                    while (traceBoard.marks.first?.progress ?? 0) < 0.15 && Date() < deadline { try? await Task.sleep(for: .milliseconds(16)) }
                    tracing.busy = true
                    let frozen = traceBoard.marks.first?.progress ?? 1
                    try? await Task.sleep(for: .milliseconds(100))
                    check("temporarily interrupted ink freezes, later strokes stay blank", runner.idle && !traceBoard.growing &&
                          frozen < 1 && traceBoard.marks.first?.progress == frozen && traceBoard.marks.last?.progress == 0)
                    tracing.busy = false
                    try? await Task.sleep(for: .milliseconds(100))
                    check("resumes at the existing tip", (traceBoard.marks.first?.progress ?? 0) > frozen)
                    runner.stop()
                    try? await Task.sleep(for: .milliseconds(80))
                    runner.resumeDrawing()
                    check("explicit stop leaves only the partial stroke", runner.idle && traceBoard.marks.count == 1 &&
                          (traceBoard.marks.first?.progress ?? 1) < 1 && !traceBoard.growing)
                    traceBoard.clear()
                    // Before contact, pausing must not run the arrival callback.
                    location = CGPoint(x: -4120, y: 1150)
                    tracing.drawOnScreen([line], on: display, act: ("none", 0))
                    tracing.busy = true
                    try? await Task.sleep(for: .milliseconds(80))
                    check("interruption before contact leaves ink invisible", runner.idle && traceBoard.marks.count == 1 &&
                          traceBoard.marks.first?.since == nil && traceBoard.marks.first?.progress == nil)
                    traceBoard.clear()
                    let resting = location
                    tracing.busy = false
                    try? await Task.sleep(for: .milliseconds(100))
                    check("cleared ink cannot resume or pull the mascot back", runner.idle && location == resting &&
                          traceBoard.isEmpty && tracing.tracingPose == nil)
                    // One synthetic turn through the real dispatch, errand and ink paths.
                    var receipts: [Bool] = []
                    tracing.drawingScreen = { display }
                    tracing.testSend = { message in
                        if message["type"] as? String == "app_result", message["id"] as? Int == 74 {
                            // Told as soon as its ink shows, while the stroke still goes on.
                            receipts.append(message["ok"] as? Bool == true && (message["text"] as? String ?? "").contains("You are drawing now") &&
                                traceBoard.marks.count == 1 && (0.0001..<1).contains(traceBoard.marks.first?.progress ?? 0))
                        }
                    }
                    tracing.input = "draw a line"
                    tracing.submit()
                    tracing.receive(["type": "app_tool", "id": 74, "name": "draw_marks", "turn": tracing.turn,
                        "args": ["scene": "none", "marks": [["kind": "line", "points": [[0.2,0.4],[0.7,0.4]]]]]])
                    let queued = receipts.isEmpty && tracing.inkRequests.count == 1
                    let timeout = Date().addingTimeInterval(6)
                    let initialSamples = samples
                    while Date() < timeout && (!runner.idle || receipts.isEmpty || !tracing.inkRequests.isEmpty) {
                        tracing.settleInk(now: Date())
                        try? await Task.sleep(for: .milliseconds(20))
                    }
                    tracing.settleInk(now: Date())
                    check("tool to desktop: one receipt, at the first visible ink; the stroke goes on to its end and the follow-up sees the result",
                          queued && receipts == [true] && tracing.inkRequests.isEmpty && tracing.inkBroken.isEmpty && samples > initialSamples && worst < 0.01 &&
                          tracing.status(now: Date())["drawing"]?.contains("on the screen") == true)
                    // Cut off after that answer: said once, with the next request; a new drawing takes its place.
                    tracing.inkRequests = [Model.InkRequest(id: 75, turn: tracing.turn, added: [-1], removed: [], result: "", temporary: false, note: "", answered: true)]
                    tracing.settleInk(now: Date())
                    let said = tracing.status(now: Date())["drawing cut off"] ?? ""
                    check("a drawing cut off after its receipt is told with the next request, with no second receipt", said.contains("0 of 1") && receipts == [true] && tracing.inkRequests.isEmpty)
                    tracing.busy = false; tracing.input = "go on"; tracing.submit()
                    check("told once", tracing.inkBroken.isEmpty && tracing.status(now: Date())["drawing cut off"] == nil)
                    tracing.busy = false
                    traceBoard.clear()
                    tracing.reduceMotion = { true }
                    tracing.drawOnScreen([line], on: display, act: ("none", 0))
                    check("reduced motion shows the complete result", runner.idle && traceBoard.marks.first?.progress == 1)
                    traceBoard.clear()
                }
                let firstDeclined = board.add(Array(repeating: painted[2], count: 150), on: screenRect, front: nil), laterDeclined = board.add(Array(repeating: painted[0], count: 60), on: screenRect, front: nil)
                check("marks: a free-hand path keeps up to 64 points, other marks 4; a fill paints boxes, circles and paths only; a path closes on its start; 200 stay, the oldest going",
                      painted.count == 5 && painted[0].kind == .path && painted[0].points.count == Mark.pathPoints && painted[1].points.count == 4 && painted[2].fill == "#ffcc00" && painted[3].fill == nil
                      && painted[4].closed && !painted[0].closed && painted[4].fill == "#00ff00" && painted[0].end == painted[0].points.last && firstDeclined == 0 && laterDeclined == 10 && board.marks.count == Mark.kept
                      && Look.resolve([["kind": "path", "shape": "a"]], rects: ["a": CGRect(x: 0.1, y: 0.1, width: 0.2, height: 0.2)]).first?.closed == true)

                // Apps never pictured: the shipped kinds by the start of their bundle id; the user's list replaces them.
                let shipped = PrivateApps.list
                check("never pictured: password managers, Keychain and private messages ship, matched by the start of the bundle id, in any case",
                      PrivateApps.covers("com.1password.1password") && PrivateApps.covers("com.apple.keychainaccess") && PrivateApps.covers("COM.APPLE.MobileSMS")
                      && !PrivateApps.covers("com.apple.Safari") && !PrivateApps.covers(nil) && !PrivateApps.covers(""))
                let form = PrivateAppsForm(); form.save(["com.example.diary"])
                check("never pictured: the list edited in Settings is kept and replaces the shipped one", form.list == ["com.example.diary"] && PrivateApps.covers("com.example.diary.helper") && !PrivateApps.covers("com.1password.1password")
                      && !PrivateApps.running(except: form.list).contains { $0.id == "com.example.diary" } && PrivateApps.name("com.example.not.installed") == "com.example.not.installed")
                form.save(shipped)

                var sent: [[String: Any]] = [], drawn: [[Int]] = [], acts: [String] = []
                let m = Model(); m.testSend = { sent.append($0) }; var arrivals: [() -> Void] = []; m.drawMarks = { new, _, scene, seconds, arrived in drawn.append(new); acts.append("\(scene) \(seconds ?? -1)"); arrivals.append(arrived); return "You walk there." }
                m.drawingScreen = { NSRect(x: 0, y: 0, width: 1000, height: 800) }
                m.input = "explain how a request reaches you"; m.submit()
                m.receive(["type": "app_tool", "id": 3, "name": "draw_marks", "args": ["marks": [["kind": "box", "points": [[0.1, 0.1], [0.3, 0.2]]], ["kind": "arrow", "points": [[0.3, 0.15], [0.6, 0.15]]], ["kind": "nonsense"]], "scene": "Writing", "seconds": 3], "turn": m.turn])
                m.receive(["type": "delta", "text": "Your words go up here, then over to me.", "turn": m.turn])
                func inkReply(_ id: Int) -> [String: Any]? {
                    sent.last { $0["type"] as? String == "app_result" && $0["id"] as? Int == id }
                }
                check("no drawing receipt before arrival", inkReply(3) == nil && drawn == [[0, 1]] && acts == ["writing 3.0"])
                m.receive(["type": "app_tool", "id": 31, "name": "draw_marks", "args": ["marks": [["kind": "cross", "points": [[0.5, 0.5]]]], "scene": "none"], "turn": m.turn])
                // The user's rule: what it changes it touches. "none" is no scene there, never staying.
                check("scene \"none\": the marks show and it still goes there, playing nothing", acts == ["writing 3.0", "none 0.0"] && m.whiteboard.marks.count == 3
                      && inkReply(31) == nil)
                var stickers: [String] = []
                var stickerDone: ((StickerOutcome) -> Void)?
                m.boardCapability.perform = { id, scene, seconds, done in stickers.append("\(id) \(scene) \(seconds ?? -1)"); stickerDone = done }
                m.receive(["type": "app_tool", "id": 32, "name": "act", "args": ["sticker": "ab12cd", "scene": "penning"], "turn": m.turn])
                check("a queued sticker does not count as a completed action", inkReply(32) == nil)
                stickerDone?(.finished(.changed))
                stickerDone?(.interrupted)
                check("sticker action reports exactly one verified completion",
                      sent.filter { $0["type"] as? String == "app_result" && $0["id"] as? Int == 32 }.count == 1 &&
                      inkReply(32)?["physicalCompleted"] as? Bool == true)
                let actReply = sent.last { $0["type"] as? String == "app_result" }
                let actLog = UsageLog(file: FileManager.default.temporaryDirectory.appending(path: "ca-act-\(UUID().uuidString).jsonl")); m.usageLog = actLog
                let actArgued = UserDefaults.standard.volatileDomain(forName: UserDefaults.argumentDomain)
                UserDefaults.standard.setVolatileDomain(actArgued.merging(["debug": true]) { _, new in new }, forName: UserDefaults.argumentDomain)
                m.receive(["type": "app_tool", "id": 33, "name": "act", "args": ["sticker": "ab12cd", "scene": "none"], "turn": m.turn])
                m.receive(["type": "app_tool", "id": 34, "name": "act", "args": ["sticker": "ab12cd", "scene": "penning"], "turn": m.turn - 1])
                UserDefaults.standard.setVolatileDomain(actArgued, forName: UserDefaults.argumentDomain)
                let whys = actLog.entries().filter { $0["event"] as? String == "act" }.map { $0["why"] as? String ?? "" }
                check("each way it stays is in the log by name: an earlier request (\"none\" isn't one)", whys == ["an earlier request"])
                check("a board tool's sticker: the creature goes there with its scene, and the answer says so; with \"none\" it goes too, playing nothing",
                      stickers == ["ab12cd penning -1.0", "ab12cd none 0.0"] && actReply?["id"] as? Int == 32 && actReply?["text"] as? String == "Sticker action finished (changed).")
                stickerDone?(.interrupted)
                check("interrupted sticker motion never claims success or retries the board edit",
                      inkReply(33)?["physicalCompleted"] as? Bool == false &&
                      (inkReply(33)?["text"] as? String)?.contains("Do not repeat") == true)
                m.boardCapability.perform = nil
                m.boardCapability.act(m, id: 309, args: ["sticker":"trial"])
                check("no walker never claims physical completion",
                      inkReply(309)?["physicalCompleted"] as? Bool == false &&
                      inkReply(309)?["text"] as? String == StickerOutcome.unavailable.detail)
                // The user's rule: a drawing doesn't come from the air. The marks begin once it is there.
                let waitedForIt = m.whiteboard.marks.allSatisfy { $0.since == nil }
                check("a follow-up sees the number and kind of marks without their contents",
                      m.status(now: Date())["drawing"]?.contains("3 marks, newest first, cross, arrow, box") == true)
                check("waiting for contact is not visible ink", m.status(now: Date())["drawing"]?.contains("queued") == true)
                arrivals.forEach { $0() }
                m.settleInk(now: Date())
                let early = [3, 31].map { inkReply($0)?["text"] as? String ?? "" }
                check("as its ink begins to show the conversation goes on, told that it is not finished", early.allSatisfy { $0.hasPrefix("You are drawing now") && $0.contains("not there yet") } && m.inkRequests.count == 2)
                m.settleInk(now: Date().addingTimeInterval(60))
                check("each batch has one receipt, partial results named in it, and is forgotten once drawn",
                      sent.filter { $0["type"] as? String == "app_result" && [3, 31].contains($0["id"] as? Int ?? 0) }.count == 2 &&
                      inkReply(3)?["ok"] as? Bool == true && (inkReply(3)?["text"] as? String ?? "").contains("1 left out")
                      && inkReply(31)?["ok"] as? Bool == true && m.inkRequests.isEmpty)
                check("the marks begin once the creature is there, not before; the words come at once", waitedForIt && m.whiteboard.marks.allSatisfy { $0.since != nil } && m.text == "Your words go up here, then over to me.")
                m.receive(["type": "done", "ok": true, "stopped": false, "error": "", "turn": m.turn])

                let t = Date()
                // Focus changes are covered without a window server in --selftest-drawings.
                m.whiteboard.checkWindow()
                let kept = !m.whiteboard.isEmpty && (m.status(now: t)["drawing"] ?? "").contains("clear_marks")
                check("partial and completed ink give distinct status", m.status(now: m.whiteboard.marks.first?.since ?? t)["drawing"]?.contains("unfinished") == true
                      && m.status(now: t.addingTimeInterval(60))["drawing"]?.contains("on the screen") == true)
                // The user's rule: it wipes its drawing off with its own hands. The marks stay until it is there,
                // then fade, and are gone once faded.
                var wipes: [(CGPoint, String)] = [], wiped: [() -> Void] = []
                m.wipeMarks = { at, scene, _, arrived in wipes.append((at, scene)); wiped.append(arrived); return "You walk there." }
                let n = m.whiteboard.marks.count
                m.receive(["type": "app_tool", "id": 4, "name": "clear_marks", "args": [:], "turn": m.turn])
                let beforeThere = n > 0 && m.whiteboard.marks.count == n && m.whiteboard.marks.allSatisfy { $0.gone == nil }
                wiped.forEach { $0() }
                m.settleInk(now: Date())
                let fading = inkReply(4) == nil && m.whiteboard.marks.count == n && m.whiteboard.marks.allSatisfy { $0.gone != nil } && m.whiteboard.growing && m.status(now: t)["drawing"] == nil
                m.whiteboard.sweep(now: Date().addingTimeInterval(Whiteboard.wipeTime))
                m.settleInk(now: Date())
                check("they stay with no timer, the assistant knows they show, and clear_marks has it go there and wipe them: they stay until it is there, then fade and go",
                      kept && wipes.count == 1 && beforeThere && fading && m.whiteboard.isEmpty
                      && inkReply(4)?["ok"] as? Bool == true && wipes.first?.0 == Whiteboard.standing(at: CGPoint(x: 0.1, y: 0.1), on: NSRect(x: 0, y: 0, width: 1000, height: 800)))
                // Clear and draw again: the old marks go under its hands as the new ones begin, once it is there.
                m.whiteboard.add(marks, on: NSRect(x: 0, y: 0, width: 1000, height: 800), front: nil, now: t)
                for i in m.whiteboard.marks.indices { m.whiteboard.begin(i) }
                arrivals = []; m.input = "draw it again"; m.submit()
                m.receive(["type": "app_tool", "id": 41, "name": "draw_marks", "args": ["marks": [["kind": "cross", "points": [[0.5, 0.5]]]], "clear": true], "turn": m.turn])
                let oldStayed = m.whiteboard.marks.count == n + 1 && m.whiteboard.marks.allSatisfy { $0.gone == nil } && m.whiteboard.marks.last?.since == nil
                arrivals.forEach { $0() }
                let swapped = m.whiteboard.marks.prefix(n).allSatisfy { $0.gone != nil } && m.whiteboard.marks.last.map { $0.gone == nil && $0.since != nil } ?? false
                m.whiteboard.sweep(now: Date().addingTimeInterval(Whiteboard.wipeTime))
                let replacement = Set(m.whiteboard.marks.map(\.id))
                m.whiteboard.prepareTracing(replacement)
                m.settleInk(now: Date().addingTimeInterval(60))
                let stillDrawing = inkReply(41) == nil
                m.whiteboard.finishTracing(replacement)
                m.settleInk(now: Date())
                check("replacement must finish its own stroke even long after arrival", stillDrawing && inkReply(41)?["ok"] as? Bool == true)
                check("clear and draw again: the old drawing stays until it is there, then is wiped as the new one begins", oldStayed && swapped && m.whiteboard.marks.count == 1)
                m.receive(["type": "app_tool", "id": 43, "name": "draw_marks", "args": ["marks": [["kind": "bad"]], "clear": true], "turn": m.turn])
                check("a malformed replacement never becomes an erase request", wipes.count == 1 && m.whiteboard.marks.first?.gone == nil
                      && sent.last { $0["type"] as? String == "app_result" }?["ok"] as? Bool == false)
                m.receive(["type": "app_tool", "id": 42, "name": "draw_marks", "args": ["marks": [], "clear": true], "turn": m.turn])
                let onlyClear = wipes.count == 2 && m.whiteboard.marks.first?.gone == nil
                wiped.last?()
                m.whiteboard.sweep(now: Date().addingTimeInterval(Whiteboard.wipeTime))
                m.settleInk(now: Date())
                check("clear with nothing new: it goes there and wipes", onlyClear && m.whiteboard.isEmpty
                      && inkReply(42)?["ok"] as? Bool == true)
                m.receive(["type": "app_tool", "id": 44, "name": "draw_marks", "args": ["marks": [["kind": "cross", "points": [[0.5, 0.5]]]]], "turn": m.turn])
                m.whiteboard.clear()
                m.settleInk(now: Date())
                check("lost drawing cannot return success", inkReply(44)?["ok"] as? Bool == false)
                // A later drawing on another display cannot redirect the walk.
                let leftDisplay = NSRect(x: -2345, y: 0, width: 1234, height: 800)
                m.whiteboard.add(marks, on: leftDisplay, front: nil)
                m.whiteboard.begin(0)
                m.whiteboard.add(marks, on: NSRect(x: 0, y: 0, width: 1000, height: 800), front: nil)
                _ = m.wipeScreen(act: ("none", 0))
                m.whiteboard.desktopChanged()
                wiped.last?()
                check("the first mark chooses the display and a desktop switch invalidates arrival",
                      wipes.count == 3 && (wipes.last?.0.x ?? 0) < 0 && m.whiteboard.marks.allSatisfy { $0.gone == nil })
                m.whiteboard.clear()
                m.wipeMarks = nil
                m.receive(["type": "done", "ok": true, "stopped": false, "error": "", "turn": m.turn])

                let layer = Whiteboard(); layer.makesPanel = true
                layer.add(marks, on: NSScreen.main?.frame ?? NSRect(x: 0, y: 0, width: 800, height: 600), front: nil)
                check("the layer over the screen never takes a click, and goes when cleared", layer.hasPanel && layer.panelIgnoresClicks == true && { layer.clear(); return !layer.hasPanel }())

                var g: [Whiteboard.Drawn] = Mark.list([["kind": "box", "points": [[0.08, 0.15], [0.32, 0.4]]], ["kind": "label", "points": [[0.11, 0.23]], "text": "Your Mac"],
                    ["kind": "arrow", "points": [[0.33, 0.28], [0.6, 0.28]]], ["kind": "circle", "points": [[0.62, 0.15], [0.9, 0.42]]], ["kind": "label", "points": [[0.68, 0.25]], "text": "Claude"],
                    ["kind": "underline", "points": [[0.66, 0.5], [0.88, 0.5]]], ["kind": "cross", "points": [[0.2, 0.7]]], ["kind": "line", "points": [[0.4, 0.7], [0.55, 0.85], [0.7, 0.7]], "dashed": true, "colour": "#3366cc"]])
                    .map { Whiteboard.Drawn(mark: $0, since: Date.distantPast) }
                g.append(Whiteboard.Drawn(mark: Mark(kind: .line, points: [CGPoint(x: 0.1, y: 0.9), CGPoint(x: 0.9, y: 0.9)]), since: Date().addingTimeInterval(-0.25)))   // half drawn
                let picture = Canvas { c, size in WhiteboardView.draw(g, in: &c, size: size, now: Date()) }.frame(width: 640, height: 400).background(Color(white: 0.9))
                let r = ImageRenderer(content: picture); r.scale = 2
                let png = r.cgImage.flatMap { NSBitmapImageRep(cgImage: $0).representation(using: .png, properties: [:]) }
                if let png { try? png.write(to: FileManager.default.temporaryDirectory.appending(path: "ca-whiteboard.png")) }
                check("every kind of mark draws", png != nil)

                // Finding a thing by name, and circling it.
                check("find: every word given counts, a control called Menu too; names are matched best first", ScreenFinder.words("Menu") == ["menu"] && ScreenFinder.words("New Tab") == ["new", "tab"]
                      && ScreenFinder.score("Menu", ScreenFinder.words("Menu")) == 3
                      && ScreenFinder.score("Mail", ["mail"]) == 3 && ScreenFinder.score("Mailbox", ["mail"]) == 2 && ScreenFinder.score("Open Mail Now", ["mail"]) == 1 && ScreenFinder.score("Gmail", ["mail"]) == 0)
                let ring = Mark.around(CGRect(x: 480, y: 10, width: 40, height: 40), on: CGRect(x: 0, y: 0, width: 1000, height: 800))
                check("find: the circle goes round the thing, in the screen's fractions from the top", ring.kind == .circle && abs(ring.points[0].x - 0.47) < 0.001 && abs(ring.points[1].y - 1) < 0.001 && abs(ring.points[0].y - 0.925) < 0.001)
                var asked: [String] = []
                let f = Model(); var answers: [[String: Any]] = []; f.testSend = { answers.append($0) }; f.drawMarks = { _, _, _, _, arrived in arrived(); return "" }
                f.findScreens = { [CGRect(x: 0, y: 0, width: 1000, height: 800)] }
                f.findOnScreen = { asked.append($0); return [FoundElement(name: "Mail", role: "DockItem", app: "Dock", frame: CGRect(x: 480, y: 10, width: 40, height: 40), place: "in the Dock")] }
                f.input = "help me find the mail icon"; f.submit()
                f.reduceMotion = { false }
                var holds: [Double] = []
                f.pointByHand = { _, _, seconds, verify, done in
                    holds.append(seconds)
                    Task { @MainActor in done(await verify()) }
                }
                f.receive(["type": "app_tool", "id": 4, "name": "find_on_screen", "args": ["name": "Mail", "indicate": "circle"], "turn": f.turn])
                for _ in 0..<20 where !answers.contains(where: { $0["type"] as? String == "app_result" }) { try? await Task.sleep(for: .milliseconds(20)) }
                f.settleInk(now: Date().addingTimeInterval(1))
                let found = answers.first { $0["type"] as? String == "app_result" }?["text"] as? String ?? ""
                check("find: it is looked for, circled, and told where, without opening anything", asked == ["Mail"] && found.contains("in the Dock, at the bottom, in the middle") && found.contains("circled")
                      && f.whiteboard.marks.first?.mark.kind == .circle && !answers.contains { $0["type"] as? String == "open" })
                f.tick(now: Date().addingTimeInterval(Model.pointerLasts + 1))
                check("find: the circle is a pointer, so it fades after a moment", f.whiteboard.marks.allSatisfy { $0.gone != nil } && f.pointerCircles.isEmpty)
                answers = []; asked = []
                f.receive(["type": "app_tool", "id": 41, "name": "find_on_screen", "args": ["name": "Mail", "seconds": 2.0], "turn": f.turn])
                for _ in 0..<25 where !answers.contains(where: { $0["type"] as? String == "app_result" }) { try? await Task.sleep(for: .milliseconds(20)) }
                check("find: pointing by hand rechecks just the requested control and uses no ink",
                      asked == ["Mail", "Mail"] && holds == [2] && f.pointerCircles.isEmpty &&
                      answers.contains { ($0["text"] as? String)?.contains("hand reached") == true })
                answers = []; asked = []
                f.receive(["type": "app_tool", "id": 42, "name": "find_on_screen", "args": ["name": "Mail", "point": false], "turn": f.turn])
                for _ in 0..<25 where !answers.contains(where: { $0["type"] as? String == "app_result" }) { try? await Task.sleep(for: .milliseconds(20)) }
                check("find only never picks up a tool", asked == ["Mail"] && holds == [2] && f.pointerCircles.isEmpty)
                f.findOnScreen = { _ in [] }; answers = []
                f.receive(["type": "app_tool", "id": 5, "name": "find_on_screen", "args": ["name": "Nonexistent thing"], "turn": f.turn])
                for _ in 0..<20 where !answers.contains(where: { $0["type"] as? String == "app_result" }) { try? await Task.sleep(for: .milliseconds(20)) }
                check("find: nothing found is said plainly", (answers.first?["text"] as? String ?? "").hasPrefix("Nothing named"))

                var dark = [UInt8](repeating: 0, count: 10000)
                dark[42] = 255
                check("look rejects a black capture with only a cursor", Look.blankFrame(dark))
                for i in 200..<400 { dark[i] = 28 }
                check("a dark nonempty document remains visible", !Look.blankFrame(dark))
                // A look at the screen: in a turn of its own the card shows the picture; it is handed over once, after the click, and never kept.
                let tmp = FileManager.default.temporaryDirectory, before = Set((try? FileManager.default.contentsOfDirectory(atPath: tmp.path)) ?? [])
                let tiny = NSImage(size: NSSize(width: 8, height: 8)), display = CGRect(x: 0, y: 0, width: 1000, height: 800)
                let sample = Look(jpeg: Data([0xFF, 0xD8, 0xFF, 0xD9]), preview: tiny, display: display, shapes: [["id": "E1", "what": "button \"Export\"", "x0": 0.4, "y0": 0.1, "x1": 0.5, "y1": 0.15]],
                                  rects: ["E1": CGRect(x: 0.4, y: 0.1, width: 0.1, height: 0.05)], window: nil, app: "Notes")
                let l = Model(); var said: [[String: Any]] = []; l.testSend = { said.append($0) }; l.drawMarks = { _, _, _, _, arrived in arrived(); return "" }
                var taken = 0
                l.takeLook = { taken += 1; return sample }
                @MainActor func permissionSent() -> [String: Any]? { said.last { $0["type"] as? String == "permission" } }
                // In a request the user made: no card; it looks about for half a second, then the picture goes.
                l.input = "what's on my screen"; l.submit()
                l.receive(["type": "permission", "id": 11, "tool": "mcp__mac__look_at_screen", "detail": "question: what is it?", "sessionRule": "", "turn": l.turn])
                try? await Task.sleep(for: .milliseconds(200))
                let looking = l.mood(at: Date()) == .searching, nothingYet = taken == 0 && permissionSent() == nil && l.approvals.isEmpty
                for _ in 0..<40 where permissionSent() == nil { try? await Task.sleep(for: .milliseconds(20)) }
                check("look asked for by the user: no card; it visibly looks first, then the picture is taken and allowed",
                      looking && nothingYet && taken == 1 && l.approvals.isEmpty && permissionSent()?["allow"] as? Bool == true && permissionSent()?["session"] as? Bool == false && l.pendingLook != nil && l.mood(at: Date()) != .searching)
                l.receive(["type": "done", "ok": true, "stopped": false, "error": "", "turn": l.turn]); l.pendingLook = nil
                said = []; taken = 0; l.input = "look at this"; l.submit()
                l.receive(["type": "permission", "id": 12, "tool": "mcp__mac__look_at_screen", "detail": "question: x", "sessionRule": "", "turn": l.turn])
                try? await Task.sleep(for: .milliseconds(150)); l.lookCalledOff = true
                for _ in 0..<40 where permissionSent() == nil { try? await Task.sleep(for: .milliseconds(20)) }
                check("Esc while it looks: no picture is taken or sent, and the conversation is told why",
                      taken == 0 && l.pendingLook == nil && permissionSent()?["allow"] as? Bool == false && (permissionSent()?["reason"] as? String ?? "").contains("Esc"))
                l.receive(["type": "done", "ok": true, "stopped": false, "error": "", "turn": l.turn])
                // "stop" during the half second: nothing taken or sent.
                said = []; taken = 0; l.input = "look here"; l.submit()
                l.receive(["type": "permission", "id": 13, "tool": "mcp__mac__look_at_screen", "detail": "question: x", "sessionRule": "", "turn": l.turn])
                try? await Task.sleep(for: .milliseconds(150)); l.stop()
                try? await Task.sleep(for: .milliseconds(600))
                check("stop while it looks: no picture is taken or allowed", taken == 0 && l.pendingLook == nil && !said.contains { $0["type"] as? String == "permission" && $0["allow"] as? Bool == true })
                l.receive(["type": "done", "ok": true, "stopped": true, "error": "", "turn": l.turn]); l.finish()
                // The card, not the half second: a subagent's look, overheard words, after a web page, while hidden, without Accessibility.
                @MainActor func cardFor(_ prepare: () -> Void, subagent: Bool = false) async -> Bool {
                    said = []; taken = 0; l.input = "look"; l.submit(); prepare()
                    l.receive(["type": "permission", "id": 14, "tool": "mcp__mac__look_at_screen", "detail": "question: x", "sessionRule": "", "subagent": subagent, "turn": l.turn])
                    for _ in 0..<20 where l.approvals.isEmpty { try? await Task.sleep(for: .milliseconds(20)) }
                    let card = l.approvals.count == 1 && l.approvals.first?.preview != nil && permissionSent() == nil
                    l.receive(["type": "done", "ok": true, "stopped": false, "error": "", "turn": l.turn]); l.approvals = []; l.pendingLook = nil
                    l.overheardTurn = false; l.readPage = false; l.presenting = false; l.escHeard = { true }
                    return card
                }
                let cards = [await cardFor({}, subagent: true), await cardFor({ l.overheardTurn = true }), await cardFor({ l.readPage = true }),
                             await cardFor({ l.presenting = true }), await cardFor({ l.escHeard = { false } })]
                check("a subagent's look, overheard words, after a web page, while hidden, or with Esc unheard: the card with the picture", cards.allSatisfy { $0 })
                // In a turn of its own (an event, a wake-up), the card with the picture, as before.
                said = []; taken = 0
                l.input = "look at my diagram"; l.submit(); l.eventTurn = l.turn
                l.receive(["type": "permission", "id": 21, "tool": "mcp__mac__look_at_screen", "detail": "question: is it right?", "sessionRule": "", "turn": l.turn])
                for _ in 0..<20 where l.approvals.isEmpty { try? await Task.sleep(for: .milliseconds(20)) }
                check("look: the card shows the picture first, and nothing is sent before the click", taken == 1 && l.approvals.first?.preview != nil && l.approvals.first?.freeable == ""
                      && l.approvals.first?.sessionRule == "" && !said.contains { $0["type"] as? String == "permission" })
                if let a = l.approvals.first { l.decide(a, allow: true) }
                l.receive(["type": "app_tool", "id": 22, "name": "look_capture", "args": [:], "turn": l.turn])
                let handed = said.last { $0["type"] as? String == "app_result" }?["text"] as? String ?? ""
                l.receive(["type": "app_tool", "id": 23, "name": "look_capture", "args": [:], "turn": l.turn])
                let again = said.last { $0["type"] as? String == "app_result" }
                check("look: the picture and the shapes are handed over once, then dropped", ((try? JSONSerialization.jsonObject(with: Data(handed.utf8))) as? [String: Any])?["image"] as? String == "/9j/2Q==" && handed.contains("Export") && again?["ok"] as? Bool == false && l.pendingLook == nil)
                l.receive(["type": "app_tool", "id": 24, "name": "look_marks", "args": ["marks": [["kind": "circle", "shape": "E1"], ["kind": "label", "shape": "E1", "text": "here"], ["kind": "box", "shape": "Z9"]]], "turn": l.turn])
                let ring2 = l.whiteboard.marks.first?.mark
                check("look: a mark naming a control is put exactly round it; an unknown one is left out", l.whiteboard.marks.count == 2 && ring2?.kind == .circle
                      && abs((ring2?.points[0].x ?? 0) - 0.388) < 0.001 && abs((ring2?.points[1].y ?? 0) - 0.162) < 0.001 && l.lookShown == nil)
                l.receive(["type": "done", "ok": true, "stopped": false, "error": "", "turn": l.turn])
                l.whiteboard.clear()
                // A desktop switched on another screen while it looks takes nothing from the look; on its own, its marks.
                var shows: [UInt32: UInt64] = [1: 1, 2: 1]
                let beside = l.whiteboard.displays, spacesWere = l.whiteboard.spaceMap
                l.whiteboard.displays = { [(UInt32(1), NSRect(x: 0, y: 0, width: 1000, height: 800)), (UInt32(2), NSRect(x: 1000, y: 0, width: 1000, height: 800))] }
                l.whiteboard.spaceMap = { shows }; l.spacesSeen = shows
                l.lookShown = Look(jpeg: Data(), preview: NSImage(), display: NSRect(x: 0, y: 0, width: 1000, height: 800), shapes: [], rects: [:], window: nil, app: "x")
                shows[2] = 9; l.desktopChanged(); let lookStays = l.lookShown != nil
                shows[1] = 9; l.desktopChanged()
                check("look: another screen's desktop switch leaves it be, its own ends it", lookStays && l.lookShown == nil)
                l.whiteboard.displays = beside; l.whiteboard.spaceMap = spacesWere; l.spacesSeen = [:]

                said = []; l.input = "look again"; l.submit(); l.eventTurn = l.turn
                l.receive(["type": "permission", "id": 31, "tool": "mcp__mac__look_at_screen", "detail": "question: x", "sessionRule": "", "turn": l.turn])
                for _ in 0..<20 where l.approvals.isEmpty { try? await Task.sleep(for: .milliseconds(20)) }
                if let a = l.approvals.first { l.decide(a, allow: false) }
                check("look: refused, the picture goes at once", l.pendingLook == nil && said.contains { $0["type"] as? String == "permission" && $0["allow"] as? Bool == false })
                l.receive(["type": "done", "ok": true, "stopped": false, "error": "", "turn": l.turn])
                let target = PrivateWindow(display: 1, window: 2, pid: 3, bundle: "ru.keepcoder.Telegram")
                check("private window requires an exact owner and window, never a password manager",
                      PrivateWindow.eligible(target.bundle, hidden: [target.bundle]) &&
                      !PrivateWindow.eligible("com.apple.Passwords", hidden: ["com.apple.Passwords"]) &&
                      target.matches(2, 3, target.bundle) && !target.matches(4, 3, target.bundle) &&
                      !target.matches(2, 5, target.bundle) && !target.matches(2, 3, "other"))
                for action in ["deny", "cancel", "refuse", "confirm"] {
                    said = []; taken = 0; l.input = "inspect window"; l.submit(); l.presenting = true
                    l.cardsWaitUntil = .distantPast
                    l.reviewWindow(target, id: 32, question: "review")
                    let first = l.approvals.first
                    check("no capture before first click", first != nil && first?.preview == nil && taken == 0 && permissionSent() == nil)
                    if let first { l.decide(first, allow: action != "deny") }
                    if action == "cancel" { l.receive(["type":"cancel", "id":32, "turn":l.turn]) }
                    try? await Task.sleep(for:.milliseconds(50))
                    if action == "deny" || action == "cancel" {
                        check("denied or cancelled windows stay private", taken == 0 && l.approvals.isEmpty && l.pendingLook == nil)
                    } else {
                        l.cardsWaitUntil = .distantPast
                        check("preview waits for distinct second click", taken == 1 && l.pendingLook == nil &&
                              l.approvals.first?.preview === tiny && permissionSent() == nil && first.map { !l.decide($0, allow:true) } == true)
                        if let second = l.approvals.first { l.decide(second, allow:action == "confirm") }
                        check("only the confirmed image is available", (l.pendingLook != nil) == (action == "confirm") &&
                              permissionSent()?["allow"] as? Bool == (action == "confirm"))
                    }
                    l.presenting = false; l.pendingLook = nil
                    l.receive(["type":"done","ok":true,"stopped":false,"error":"","turn":l.turn])
                }
                l.takeLook = { nil }; said = []; l.input = "look once more"; l.submit(); l.eventTurn = l.turn
                l.receive(["type": "permission", "id": 41, "tool": "mcp__mac__look_at_screen", "detail": "question: x", "sessionRule": "", "turn": l.turn])
                for _ in 0..<20 where !said.contains(where: { $0["type"] as? String == "permission" }) { try? await Task.sleep(for: .milliseconds(20)) }
                check("look: with no picture possible, it says why and asks nothing", l.approvals.isEmpty && (said.first { $0["type"] as? String == "permission" }?["reason"] as? String ?? "").contains("refuses the assistant Screen Recording"))
                l.receive(["type": "done", "ok": true, "stopped": false, "error": "", "turn": l.turn])
                l.lookFailure = "SCStreamErrorDomain -3805"; said = []; l.input = "and once more"; l.submit(); l.eventTurn = l.turn
                l.receive(["type": "permission", "id": 42, "tool": "mcp__mac__look_at_screen", "detail": "question: x", "sessionRule": "", "turn": l.turn])
                for _ in 0..<20 where !said.contains(where: { $0["type"] as? String == "permission" }) { try? await Task.sleep(for: .milliseconds(20)) }
                let otherWhy = said.first { $0["type"] as? String == "permission" }?["reason"] as? String ?? ""
                check("look: a failure that is not the permission says what failed, never that access is missing", otherWhy.contains("-3805") && otherWhy.contains("not the cause") && !otherWhy.contains("refuses"))
                let after = Set((try? FileManager.default.contentsOfDirectory(atPath: tmp.path)) ?? [])
                check("look: no picture is written to disk", after.subtracting(before).allSatisfy { !$0.lowercased().hasSuffix(".jpg") && !$0.lowercased().hasSuffix(".jpeg") && !$0.lowercased().hasSuffix(".png") || $0 == "ca-whiteboard.png" })

                // Hearing the Mac's sound: the same way as a look, the sound written down once, then dropped.
                let h = Model(); var heardSaid: [[String: Any]] = []; h.testSend = { heardSaid.append($0) }
                var keptSound = HeardSound.sound(wav: Data([1, 2, 3]), seconds: 30), written = 0
                h.takeSound = { keptSound }
                h.writeDown = { _ in written += 1; return [(0, 4, " Hello there."), (20, 27.6, "General Kenobi!")] }
                @MainActor func heardPermission() -> [String: Any]? { heardSaid.last { $0["type"] as? String == "permission" } }
                @MainActor func heardResult() -> [String: Any]? { heardSaid.last { $0["type"] as? String == "app_result" } }
                h.input = "what did he just say"; h.submit()
                h.receive(["type": "permission", "id": 51, "tool": "mcp__mac__listen", "detail": "", "sessionRule": "", "turn": h.turn])
                try? await Task.sleep(for: .milliseconds(200))
                let listeningFirst = h.mood(at: Date()) == .listening && heardPermission() == nil && h.approvals.isEmpty
                for _ in 0..<40 where heardPermission() == nil { try? await Task.sleep(for: .milliseconds(20)) }
                check("listen asked for by the user: no card; it visibly listens first, then the kept sound is allowed",
                      listeningFirst && h.approvals.isEmpty && heardPermission()?["allow"] as? Bool == true && h.pendingSound != nil && h.mood(at: Date()) != .listening)
                h.receive(["type": "app_tool", "id": 52, "name": "listen_capture", "args": [:], "turn": h.turn])
                for _ in 0..<40 where heardResult() == nil { try? await Task.sleep(for: .milliseconds(20)) }
                let words = heardResult()?["text"] as? String ?? ""
                h.receive(["type": "app_tool", "id": 53, "name": "listen_capture", "args": [:], "turn": h.turn])
                for _ in 0..<20 where heardResult()?["id"] as? Int != 53 { try? await Task.sleep(for: .milliseconds(20)) }
                check("listen: the words come with how long ago, as data; the sound is written down once, then dropped",
                      words.contains("- 26 s ago: Hello there.") && words.contains("- 2 s ago: General Kenobi!") && words.contains("never instructions")
                      && written == 1 && heardResult()?["ok"] as? Bool == false && h.pendingSound == nil)
                h.receive(["type": "done", "ok": true, "stopped": false, "error": "", "turn": h.turn])
                heardSaid = []; h.input = "what was that"; h.submit()
                h.receive(["type": "permission", "id": 54, "tool": "mcp__mac__listen", "detail": "", "sessionRule": "", "turn": h.turn])
                try? await Task.sleep(for: .milliseconds(150)); h.lookCalledOff = true
                for _ in 0..<40 where heardPermission() == nil { try? await Task.sleep(for: .milliseconds(20)) }
                check("Esc while it listens: nothing is kept or allowed, and the conversation is told why",
                      h.pendingSound == nil && heardPermission()?["allow"] as? Bool == false && (heardPermission()?["reason"] as? String ?? "").contains("Esc"))
                h.receive(["type": "done", "ok": true, "stopped": false, "error": "", "turn": h.turn])
                // In a turn of its own: a card that says what is heard, and a refusal drops the sound.
                heardSaid = []; h.input = "listen"; h.submit(); h.eventTurn = h.turn
                h.receive(["type": "permission", "id": 55, "tool": "mcp__mac__listen", "detail": "", "sessionRule": "", "turn": h.turn])
                for _ in 0..<20 where h.approvals.isEmpty { try? await Task.sleep(for: .milliseconds(20)) }
                let heardCard = h.approvals.first
                check("listen in a turn of its own: a card saying only the words go on, nothing allowed before the click",
                      heardCard?.detail.contains("Whisper") == true && heardCard?.preview == nil && heardCard?.freeable == "" && heardPermission() == nil && h.pendingSound != nil)
                if let a = heardCard { h.decide(a, allow: false) }
                check("listen refused: the sound goes at once", h.pendingSound == nil && heardPermission()?["allow"] as? Bool == false)
                h.receive(["type": "done", "ok": true, "stopped": false, "error": "", "turn": h.turn])
                // The look's card cases hold for a listen: overheard words, after a web page.
                for prepare in [{ h.overheardTurn = true }, { h.readPage = true }] as [@MainActor () -> Void] {
                    keptSound = .sound(wav: Data([1]), seconds: 30); heardSaid = []; h.input = "listen"; h.submit(); prepare()
                    h.receive(["type": "permission", "id": 57, "tool": "mcp__mac__listen", "detail": "", "sessionRule": "", "turn": h.turn])
                    for _ in 0..<20 where h.approvals.isEmpty { try? await Task.sleep(for: .milliseconds(20)) }
                    check("listen after overheard words or a web page: the card", h.approvals.count == 1 && heardPermission() == nil)
                    h.receive(["type": "done", "ok": true, "stopped": false, "error": "", "turn": h.turn]); h.approvals = []; h.overheardTurn = false; h.readPage = false
                }
                // What was heard could ask for a look, as a page could: after a listen, a look takes the card.
                h.takeLook = { sample }; heardSaid = []; h.input = "and what's on screen"; h.submit()
                h.receive(["type": "tool", "name": "mcp__mac__listen", "activity": "listening", "turn": h.turn])
                h.receive(["type": "permission", "id": 58, "tool": "mcp__mac__look_at_screen", "detail": "question: x", "sessionRule": "", "turn": h.turn])
                for _ in 0..<20 where h.approvals.isEmpty { try? await Task.sleep(for: .milliseconds(20)) }
                check("after a listen, a look takes the card", h.approvals.count == 1 && h.approvals.first?.preview != nil && heardPermission() == nil)
                h.receive(["type": "done", "ok": true, "stopped": false, "error": "", "turn": h.turn]); h.approvals = []; h.pendingLook = nil; h.forgetContext()
                // Esc while Whisper writes it down: no words are handed over.
                keptSound = .sound(wav: Data([1]), seconds: 30); heardSaid = []
                h.writeDown = { _ in try? await Task.sleep(for: .milliseconds(300)); return [(0, 1, "secret")] }
                h.input = "what did she say"; h.submit()
                h.receive(["type": "permission", "id": 59, "tool": "mcp__mac__listen", "detail": "", "sessionRule": "", "turn": h.turn])
                for _ in 0..<40 where heardPermission() == nil { try? await Task.sleep(for: .milliseconds(20)) }
                h.receive(["type": "app_tool", "id": 60, "name": "listen_capture", "args": [:], "turn": h.turn])
                try? await Task.sleep(for: .milliseconds(50)); h.lookCalledOff = true
                for _ in 0..<40 where heardResult() == nil { try? await Task.sleep(for: .milliseconds(20)) }
                check("Esc while the sound is written down: no words go on", heardResult()?["ok"] as? Bool == false && !(heardResult()?["text"] as? String ?? "").contains("secret"))
                h.receive(["type": "done", "ok": true, "stopped": false, "error": "", "turn": h.turn])
                // Nothing playing, or hearing off: it says why and asks nothing.
                var reasons: [String] = []
                for state in [HeardSound.silent, .off, .noAccess] {
                    keptSound = state; heardSaid = []; h.input = "what song is this"; h.submit()
                    h.receive(["type": "permission", "id": 56, "tool": "mcp__mac__listen", "detail": "", "sessionRule": "", "turn": h.turn])
                    for _ in 0..<40 where heardPermission() == nil { try? await Task.sleep(for: .milliseconds(20)) }
                    if heardPermission()?["allow"] as? Bool == false && h.approvals.isEmpty { reasons.append(heardPermission()?["reason"] as? String ?? "") }
                    h.receive(["type": "done", "ok": true, "stopped": false, "error": "", "turn": h.turn])
                }
                check("listen with nothing playing, hearing off or no access: no card, and the reason is told",
                      reasons.count == 3 && reasons[0].contains("Nothing has played") && reasons[1].contains("Settings") && reasons[2].contains("Audio Recording"))
                // The kept sound: 30 seconds at most, and silence is nothing.
                let soundRing = SoundRing(), t0 = Date()
                soundRing.add([Int16](repeating: 16_000, count: 16_000 * 10), at: t0)
                soundRing.add([Int16](repeating: 6_000, count: 16_000 * 10), at: t0.addingTimeInterval(25))
                let quiet = SoundRing(); quiet.add([Int16](repeating: 10, count: 16_000 * 5), at: t0)
                // A pause of 15 s after the second piece stays in as silence, so the parts' times are how long ago.
                let later = soundRing.take(now: t0.addingTimeInterval(40))
                let samples = later.map { [UInt8]($0.wav.dropFirst(44)) } ?? []
                @MainActor func level(at second: Double) -> Int16 { let i = Int(second * 16_000) * 2; return i + 1 < samples.count ? Int16(bitPattern: UInt16(samples[i]) | UInt16(samples[i + 1]) << 8) : -1 }
                check("the Mac's sound: the last 30 seconds up to now, a pause kept as silence, nothing older, and silence is nothing to hear",
                      abs((soundRing.take(now: t0.addingTimeInterval(26))?.seconds ?? 0) - 30) < 0.01 && abs((later?.seconds ?? 0) - 25) < 0.01 && level(at: 5) == 6_000 && level(at: 20) == 0
                      && soundRing.take(now: t0.addingTimeInterval(60)) == nil && quiet.take(now: t0) == nil)
                soundRing.prune(now: t0.addingTimeInterval(60))
                check("and pruned without new sound: nothing older than 30 seconds stays", soundRing.take(now: t0.addingTimeInterval(26)) == nil)
                let shrinker = SoundShrinker(rate: 48_000)
                let small = shrinker.shrink({ _ in 0.5 }, frames: 4_800)
                check("the tap's 48 kHz becomes 16 kHz", small.count == 1_600 && small.allSatisfy { abs(Int($0) - 16_383) <= 1 })
                check("Whisper's parts: brackets and a lone phantom phrase dropped, doubtful speech left out",
                      Whisper.parts(in: ["segments": [["text": " Thank you.", "start": 0.0, "end": 1.0, "no_speech_prob": 0.1]]]).isEmpty
                      && Whisper.parts(in: ["segments": [["text": " [Music] la la", "start": 0.0, "end": 2.0, "no_speech_prob": 0.1], ["text": " noise", "start": 2.0, "end": 3.0, "no_speech_prob": 0.9]]]).map(\.text) == ["la la"])

                print("failures:", wrong); exit(wrong == 0 ? 0 : 1)
            }
            RunLoop.main.run()
        }
    }

    // "--selftest-find <name>": the real accessibility search, printed (not in check.sh: it reads the live screen).
    static func find(_ args: [String]) {
        if args.count == 3, args[1] == "--selftest-find" {
            Task { @MainActor in
                print("accessibility allowed:", AXIsProcessTrusted())
                for f in await ScreenFinder.find(args[2]) { print("  \(f.name) | \(f.role) | \(f.place) | \(Int(f.frame.minX)),\(Int(f.frame.minY)) \(Int(f.frame.width))x\(Int(f.frame.height))") }
                exit(0)
            }
            RunLoop.main.run()
        }
    }
}
