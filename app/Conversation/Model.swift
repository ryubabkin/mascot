// The conversation's state machine: all of Model's stored properties, init, the helper's start and the app's start.
// Each area adds its part as `extension Model` in Model+<Area>.swift; the request flow is Model+Requests.swift.
import SwiftUI
import AVFoundation
import Network
import ServiceManagement

// MARK: - Model

@MainActor final class Model: ObservableObject, EarsOwner {
    @Published var text = ""              // the answer shown in the cloud; empty means no cloud
    @Published var activity = ""
    @Published var hours: [Hour] = []
    @Published var card: Card?
    @Published var slides: SlideWindow?
    @Published var researchLanes: [Int] = []
    var researchID = 0
    @Published var busy = false { didSet { if !busy { researchLanes = [] }; if busy != oldValue { ears.refresh(); if !busy && holding { Task { @MainActor in if !self.busy && self.holding { self.summon(); self.awakeUntil = .distantFuture } } } } } }
    @Published var failed = false
    // Values that only decide the mascot's mood are not published: the frame clock asks for the mood
    // 40 times a second anyway, and publishing them redrew every window on each change.
    var input = ""
    @Published var clip: String?                // copied text shown with buttons, before anything is sent
    @Published var characterOffer: CharacterOffer?  // a character folder dropped on it, before the user adds it (Model+CharacterOffer)
    @Published var screenshot: String?          // a new screenshot being offered
    @Published var clipSelected = false         // the text shown is what's selected, not what was copied
    @Published var usedSource: String?    // what "this" turned out to be, named above the answer
    var selectionAllowed: () -> Bool = { Selection.allowed() }
    var reportedSelection: () -> String? = { Selection.reported() }
    var selectionBlocked: () -> String? = { Selection.blocked() }
    var selectionTarget: () -> Selection.Target? = { Selection.target }      // where the last reading came from
    var replaceInApp: (Selection.Target, String) -> Selection.Refusal? = { Selection.replace($0, with: $1) }
    var replaceTarget: Selection.Target?        // the selection of this call, which a result may replace (TOOL-141)
    @Published var offeredReplacement: String?  // a result offered with a Replace button
    @Published var replaceNote: String?         // what came of a replace, under the answer (the answer itself stays)
    var wakeSelection: () -> Bool = { Selection.wakeFront() }      // Electron apps: their accessibility, once asked
    var selectionCall = 0                       // each call's own reading: a late one never lands on a later call
    var selectionUnread: String?                // why this call's selection couldn't be used, told with its request
    // The front app's name, or none for an app never pictured: its name goes to no one either.
    var frontApp: () -> String = {
        let app = NSWorkspace.shared.frontmostApplication
        return PrivateApps.covers(app?.bundleIdentifier) ? "" : app?.localizedName ?? ""
    }
    @Published var copied = false               // a rewritten text has been put on the clipboard
    var readClipboard: () -> Clip = { Clip.read() }
    var clipboardCount: () -> Int = { NSPasteboard.general.changeCount }
    var writeClipboard: (String) -> Void = { NSPasteboard.general.clearContents(); NSPasteboard.general.setString($0, forType: .string) }
    var pictureFolder = Setup.profile.file("clipboard")
    var screenshotFolder = ScreenshotWatch.systemFolder
    var copyBack: Int?                  // put the answer on the clipboard, if it still has this change count
    var silentTurn = false              // long wording isn't read aloud
    var translating = false             // a short translation is read aloud once it is complete
    var recentShot: String?, recentShotUntil = Date.distantPast    // so "what's this?" can mean it
    var shotSeen = Date.distantPast, answeredAt = Date.distantPast
    var pendingGame: String?            // catch me, asked for by Claude: it starts when the reply ends
    static let spokenTranslation = 300
    var screenshots: ScreenshotWatch?, screenshotUntil = Date.distantPast, lastLook = Date.distantPast
    @Published var chase: Chase? { didSet { if chase == nil { releaseHeldCards() } } }     // a game of catch me under way
    var chaseEndedAt: CGPoint?          // where it was when the chase ended, from the top left of its screen
    var chaseArea: () -> CGSize = { NSScreen.main?.frame.size ?? CGSize(width: 1440, height: 900) }
    @Published var notices: [Notice] = []       // announced meetings and reminders, until acknowledged
    @Published var unread = false {             // a slow answer stays until it has been seen
        didSet {
            seenSince = nil
            if oldValue && !unread, let at = keptAt { keptSeen = Array((keptSeen + [max(0, Int(Date().timeIntervalSince(at)))]).suffix(5)); keptAt = nil }
        }
    }
    var seenSince: Date?                       // since when the user has been at the Mac with it on screen
    // Whether the reply's stage line asked to keep it until seen (nil: it didn't say); when the last kept one was kept,
    // and how many seconds the last few took to be seen: told with each request, for its judgement.
    var keepMarked: Bool?, keptAt: Date?, keptSeen: [Int] = []
    @Published var pendingNews: NewsDelivery?
    var activeMeetingEnd: ((Date) -> Date?)?
    var shakeUntil = Date.distantPast
    var daytime: [DaytimeTopic] = []
    var daytimeReady: Date?
    var interruptedTopic: (at: Date, ids: [Int])?
    var inboxPausedUntil = Date.distantPast
    var queueDeliveredAt: Date?, queueReviewAt: Date?
    var newsLead: (look:Int, number:Int)?
    var newsLastPreview: [Int: Int] = [:]
    var newsLots: [Int: [Int]] = [:]      // the calendar changes a shown number stood for (Queue.swift, showed)
    var newsPreviews: [Int: Set<Int>] = [:]
    var plan = PlanMonitor()
    var waitingNotices: [Notice] = []
    // Meetings and reminders already announced, with when: kept on disk so a relaunch doesn't announce
    // them again, and forgotten after two days.
    var seenNotices: [String: Date] = [:]
    var seenFile: URL? { didSet { loadSeen() } }
    var calendarAhead: ((Date, Date) async -> [Meeting]?)?      // what is new in the calendar, for its looks (Queue.swift)
    var calendarChoice = 0      // counts the user's changes of which calendars are read: a read begun before one is dropped
    var lastAgendaCheck = Date.distantPast, checkingAgenda = false, lastCalendarCheck = Date.distantPast, checkingCalendar = false
    // The meetings of the next hour, from the last agenda check; when to say each is its look's choice (meeting=, by its
    // notice id, in seconds before its start); those told to a look as the next one, and the one the last look was asked about.
    // Calendar titles stay on this Mac. The queue and the cloud see only the time of a change.
    var calendarNames: [String: String] = [:]
    // The events the last read had, by id, with when each was last changed (no titles): kept across restarts.
    var calendarKnown: [String: Double]? = Model.underTest ? nil : UserDefaults.standard.dictionary(forKey: "calendarKnown") as? [String: Double] {
        didSet { if !Self.underTest { UserDefaults.standard.set(calendarKnown, forKey: "calendarKnown") } }
    }
    var meetingsAhead: [Meeting] = []
    var meetingLeads: [String: Double] = [:]
    var meetingsTold: Set<String> = [], meetingAsked = ""
    var meetingsUnsaid: Set<String> = []      // those its looks chose not to say (meeting="no"), by notice id
    // How the last few meeting announcements were taken (numbers only), kept on disk for the looks.
    var meetingActs: [MeetingAct] = []
    var meetingActsFile: URL? { didSet { if let meetingActsFile { meetingActs = Store.load([MeetingAct].self, from: meetingActsFile) ?? [] } } }
    var waitingSince: Date?, nudges = 0, wasAway = false, settleAt: Date?   // a card waiting: reminded once, then settled
    // A waiting card, for the looks (whether and when to remind is its judgement): told
    // as a change when it begins and when the user comes back to it; how the last few were answered, in plain facts.
    // cardJudged: a look answered while it waited (else, as when no look can be had, the app reminds by itself);
    // cardHeld: why the reminder its look chose was held, told to the next look.
    var cardTold = false, cardBackTold = false, cardJudged = false, cardHeld = "", cardWaits: [String] = []
    var onAlert: ((String) -> Void)?            // for tests
    @Published var hiding: Hiding? { didSet { if hiding == nil { releaseHeldCards() } } }      // it hides (Model+HideSeek.swift)
    @Published var hidingSoon = false        // it walks to a hiding place: cards keep waiting, Esc stops it
    var hideWalk = 0                         // which walk to a hiding place is the latest
    var hidingNews: [String] = []            // what happened while it hid, not yet told
    // The window's legs (Errands.swift), in AppKit's points: go there and play a scene (nil while the app isn't up);
    // walk there, then "arrived" (false: stopped on the way), or why it stays; a sticker's frame on screen.
    var goTo: ((NSPoint, String, Double?, @escaping (Bool, String) -> Void) -> Void)?
    weak var archiveWalker: Errands?
    static var archiveCard = -1_000_000      // the numbers of its approval cards, apart from the helper's
    var walkTo: ((NSPoint, @escaping (Bool) -> Void) -> String?)?
    var stopWalking: () -> Void = {}
    // Cards that came during a game (or while it hides) wait for it to end, so a child's next click can't land on Allow;
    // then Allow stays off for a moment.
    var heldCards: [[String: Any]] = []
    @Published var lastProblem = ""          // shown under Status in Settings
    // For Settings: how the parts are doing right now.
    var health: [(String, String)] {
        let mic = AVCaptureDevice.default(for: .audio)?.localizedName ?? Language.pick("none", "немає")
        let ear = micTrouble != nil ? Language.pick("trouble, trying again", "проблема, пробую знову") : ears.isOpen ? Language.pick("open", "відкритий") : Language.pick("closed", "закритий")
        return [(Language.pick("Microphone", "Мікрофон"), "\(mic), \(ear)"),
                (Language.pick("Helper", "Помічник"), bridge.running ? Language.pick("running", "працює") : Language.pick("starts with the next request", "запуститься з наступним запитом")),
                ("Whisper", !Whisper.installed ? Language.pick("not installed", "не встановлено") : ears.whisperLoaded ? Language.pick("loaded", "завантажено") : Language.pick("loads when you call", "завантажиться, коли покличете")),
                (Language.pick("Battery saver", "Економія батареї"), saving ? Language.pick("on", "увімкнена") : Language.pick("off (on below \(Power.below)% on battery)", "вимкнена (вмикається від батареї нижче \(Power.below)%)")),
                (Language.pick("Version", "Версія"), AppVersion.label),
                (Language.pick("Programs", "Програми"), (["node": "Node", "claude": "Claude Code"].sorted { $0.key > $1.key }.map { "\($0.value): \(Setup.program($0.key, key: $0.key) != nil ? Language.pick("found", "є") : Language.pick("missing", "немає"))" } + ["Jev: " + judgeHealth]).joined(separator: ", ")),
                (Language.pick("Last problem", "Остання проблема"), lastProblem.isEmpty ? Language.pick("none", "немає") : lastProblem)]
    }
    // The judge: off, on without a key, or on with how its last call went.
    var judgeHealth: String {
        guard UserDefaults.standard.bool(forKey: "judge") else { return Language.pick("off", "вимкнено") }
        guard !judgeKey().isEmpty else { return Language.pick("on, but no key", "увімкнено, але без ключа") }
        guard let last = judgeLast else { return Language.pick("on, not asked yet", "увімкнено, ще не питали") }
        let time = last.at.formatted(date: .omitted, time: .shortened)
        return last.answered ? Language.pick("answering (last at \(time))", "відповідає (востаннє о \(time))")
                             : Language.pick("not answering: its last call failed or was late (\(time))", "не відповідає: останній виклик не вдався або запізнився (\(time))")
    }
    // MARK: The board (see BoardMemory.swift)
    let boardCapability = BoardCapability()
    let agenda = AgendaCapability()
    var boardMemory = BoardMemory()
    var boardMemoryFile: URL? { didSet { if let f = boardMemoryFile, let c = Store.load(BoardMemory.self, from: f, template: BoardMemory()) { boardMemory = c } } }
    var userPresent: () -> Bool = { true }        // someone used the keyboard or pointer in the last two minutes
    var openingTopicCount: Int?
    var morningHeld: (day: String, text: String)?   // the morning briefing, gathered, waiting for a free moment to be told
    var morningQueue = [MorningPart]()
    enum MorningOffer { case waiting, asked, accepted }
    var morningOffer: (day: String, state: MorningOffer)?
    var morningRunDay: String?
    var morningPaused = false
    var morningActive: (turn: Int, part: MorningPart, audio: AudioProgress)?
    var briefingProviders = Dictionary(uniqueKeysWithValues: BriefingProvider.builtIns.map { ($0.id, $0) })
    var recentTopic: DeliveredTopic?
    var preparation = [String: Preparation]()
    var agendaAccess: (TopicReference) -> Bool = { _ in true }
    var briefingTurn: Int?                         // the request that carries the morning briefing, until it is answered
    var sinceInput: () -> TimeInterval = { 0 }     // seconds since the keyboard or pointer was last used (a number only)
    var inCall: () -> Bool = { false }
    var boardLooked = Date.distantPast


    var freshPending = false            // a new conversation began while it waited: say so with the next request
    // Said once when the conversation couldn't be taken up again: it lives on otherwise.
    static var freshLine: String { Language.pick("I lost the thread of our conversation, so this is a new one...", "Я загубив нитку нашої розмови, тож починаємо нову...") }
    @Published var cardsWaitUntil = Date.distantPast
    static let cardPause = 1.5
    // What a tool read makes the conversation private: no notes from it, nothing acted out unasked, the free tools ask.
    // The note came before anything was read, so this reply's movement stands; later ones are off.
    // A listen is the same: what was heard is private for notes, as what was seen.
    // Focus is a timer: "focus" quiets alerts while it runs, then a
    // "break" timer follows. Every timer command works on them; they are kept across restarts too.
    var focus: Focus? {
        guard let c = countdowns.first(where: { $0.kind == "focus" || $0.kind == "break" }) else { return nil }
        return Focus(onBreak: c.kind == "break", ends: c.ends, minutes: c.seconds / 60)
    }
    @Published var countdowns: [Countdown] = []   // running timers, the soonest first
    @Published var builds: [Build] = []
    var build: Build? { builds.first }     // shared mood and setup gate
    var buildReports: [BuildReport] = []
    var builderConstrained: Bool { macState.thermal >= 2 || (macState.pressure ?? 1) >= 2 || macState.lowPowerMode }
    var usageLog: UsageLog?                       // once the app is up; written only in debug mode
    var companionEvents: () -> [CompanionEvent] = { [] }     // from the hooks, once the app is up
    @Published var watches: [Watch] = []
    var watchFile: URL?
    var pageBaselineChanged: Set<UUID> = []       // followed pages whose words are to be written (Model+Follows)
    var listFolder: (String) -> [Watch.Found]? = { Watch.list($0) }
    var downloadsFolder = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask)[0].path(percentEncoded: false)
    var filesLooked = Date.distantPast, arriving: [UUID: [String: Int]] = [:]
    var pagesLooking: Set<UUID> = []
    @Published var follows: [Follow] = []         // what the user follows (Follows.swift)
    // What waits to be told (Queue.swift): the facts, their file, the last number given, and the categories of those
    // come in since the last look (a change its looks are told of).
    @Published var facts: [Fact] = []
    @Published var expiredNews: [ExpiredNews] = []
    @Published var lookHealth = LookHealth()
    @Published var inboxStorageFailed = false
    var historyCheck = Date.distantPast
    var factFile: URL?, factNumber = 0, factsNew: [String] = []
    var listedNews: (turn: Int, waiting: Set<Int>, audio: AudioProgress)?
    // Looks whose state showed others' words (what waits to be told), and whether what its looks did since the last
    // request may carry them: then the free tools ask with that request, as after a page (kept apart from readPage,
    // which a compaction clears before the request goes).
    var strangerLooks: [Int] = [], lookStranger = false
    // Its pace of speaking up (Queue.swift): when its words last reached the user, when the pace last woke a look,
    // and its last few remarks with what the user did after each (stroked, shook, spoke), for its looks.
    var lastRemark: Date?, paceWokeAt: Date?
    var remarks: [Remark] = []
    @Published var attention = AttentionHistory()
    var tellsRefused = 0        // looks in a row whose news couldn't be said (reviewQueue)
    var followFile: URL?
    var followsLooking: Set<UUID> = []
    @Published var youtube: YouTubeList?                          // the subscriptions kept in step (YouTubeList.swift)
    @Published var youtubeBusy = false
    var youtubeKey: () -> String = { Model.underTest ? "" : YouTubeKey.read() }      // the self-tests never read the real one
    var feedValidators: [UUID: FeedValidator] = [:]
    var fetchFeed: (URLRequest) async throws -> (Data, URLResponse) = { try await Model.publicSession.data(for: $0) }
    var followLookup: (id: Int, follows: [UUID], at: Date)?      // the topics being looked up now (bridge/follow.mjs)
    var counting: [Int: CheckedContinuation<(Int?, Bool), Never>] = [:], countId = 0     // numbers counted through a connector (Model+Briefing)
    var followLookupId = 0
    var placesFound: [String: (lat: Double, lon: Double, name: String?)] = [:]     // a city's place, found once a run
    // A followed feed as it is: no cookies, nothing kept, a short wait (tests give their own).
    var fetchRaw: (URL) async throws -> String = { url in String(decoding: try await Model.fetchPublic(url, most: 3_000_000), as: UTF8.self) }
    // A watched page's words: no cookies, nothing kept, a short wait (tests give their own).
    var applePlaceOverride: ((String) async -> (lat: Double, lon: Double, name: String?)?)?     // tests: no map search
    var fetchPage: (URL) async throws -> String = { url in Watch.pageText(String(decoding: try await Model.fetchPublic(url, most: Watch.longestPage * 2), as: UTF8.self)) }
    @Published var connectors: [Connector] = []              // as the helper last reported them
    @Published var connectorNote = ""
    var companion = Companion(), companionLooked = Date.distantPast
    var firstWords: Date?, performAsked: Date?
    @Published var report: BuildReport?           // what it said when it finished
    @Published var reportOpen = false
    var countdownFile: URL?                       // where they are kept, once the app is up
    @Published var place: Place?                  // a place the last answer was about, which can go on a map
    @Published var link: URL?                     // a page the last answer was about (show_link), opened by its button
    var mapAsked = false                  // Claude asked to open the map itself: no second offer
    var placeAskedUntil = Date.distantPast
    var lastPlace: Place? { didSet { lastPlaceAt = Date() } }
    var lastPlaceAt = Date.distantPast
    // The gate for anything unasked (Unasked.swift): what it held, told with the next request.
    @Published var memoryDeleteFailed = false
    @Published var memoryTidy: MemoryTidy = .idle        // "Tidy now" in Settings → Memory
    var heldUnasked: [String] = []
    var partCues: [Int: [(offset: Int, action: () -> Void)]] = [:]
    var partsWaiting: [String] = [] { didSet { if partsWaiting.isEmpty { partCues.removeAll() } } }     // the reply's later parts, not yet shown or said
    // Demo mode permits direct interaction. Capture still protects the board and holds alerts.
    @Published var hideBuddyWhileSharing = UserDefaults.standard.object(forKey: "hideBuddyWhileSharing") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(hideBuddyWhileSharing, forKey: "hideBuddyWhileSharing")
            if presenting { updateSharing() }
        }
    }
    var buddyHidden: Bool { presenting && hideBuddyWhileSharing }
    @Published var presenting = false { didSet { BoardWall.presenting = presenting; updateSharing(); traceAvailability() } }
    func updateSharing() {
        if slides != nil && presenting {
            slides?.pause(clear: true)
            if busy && (!approvals.isEmpty || !questions.isEmpty || requestPrivate) { stop(now: true) }
        }
        whiteboard.sharing(presenting, hidden: buddyHidden)
        if buddyHidden {
            speaker.muted = true
            speaker.stop()
        } else if !presenting && !busy && !speaking {
            speaker.muted = inCallNow || (quiet && !UserDefaults.standard.bool(forKey: "speakTyped"))
        }
    }
    var sharedHolds = false { didSet { traceAvailability() } }             // capture is active or has only just stopped
    @Published var urgent = false       // what is shown is urgent: under a "!", kept until a click
    var urgentEvent: Int?               // an event turn to be shown under the "!", not spoken (Unasked.swift)
    var judgeKey: () -> String = { Model.underTest ? "" : JudgeKey.read() }      // the self-tests never read the real one
    var judgeLast: (answered: Bool, at: Date)?                                  // whether Jev answered when it was last asked (Settings)
    var screenShared: () -> Bool = { !Model.underTest && ScreenWatch.watched() }      // the self-tests never read the real one
    var sharingClearSince: Date?
    // Circles round a thing found on the screen (find_on_screen): a pointer, gone after a moment, not a drawing that stays.
    var pointerCircles: [(ids: Set<Int>, until: Date)] = []
    static let pointerLasts = 10.0
    var wakeUps: [WakeUp] = []          // the conversation's own wake-ups (WakeUps.swift)
    var wakeUpFile: URL?
    var rhythm = Rhythm()               // how this user usually works (Rhythm.swift): counts only
    var rhythmFile: URL? { didSet { if let f = rhythmFile, let r = Store.load(Rhythm.self, from: f, template: Rhythm()), r.fits { rhythm = r } } }
    func rhythmChanged() { if let rhythmFile { Store.save(rhythm, to: rhythmFile) } }
    var openMap: (URL) -> Bool = { MapBrowser.open($0) }
    var openLink: (URL) -> Void = { NSWorkspace.shared.open($0) }      // replaced in tests
    var locatePlace: (String) async -> (latitude: Double, longitude: Double)? = { await Place.locate($0) }
    var openStreet: (Place, @escaping () -> Bool) async -> StreetResult = { await MapBrowser.street($0, still: $1) }
    var spotsLeft: [Place] = []                     // random spots not yet visited
    // Performances: what is being acted out, and what decides whether to.
    @Published var performance: Performance?
    var nonverbal: (began: Date, faceUntil: Date?)?
    var cuedGesture: Date?  // Start of the gesture that explicitly requested a face.
    var expression: (face: Expression, until: Date)?           // a reply's or a line's quick expression, and when it goes
    var earlyFace: Expression?                                  // the judge's first guess shown, until the reply's own
    var performedSince = Date.distantPast
    var filmCache = FilmCache(folder: nil)                  // films from the last run; the real folder once the app is up
    var lastBodyWrite: Data?
    var filmCosts: [String:Int] = [:], filmStamps: [String:String] = [:]
    var filmFresh: Set<String> = [], filmLooked: Set<String> = []     // drawn afresh in this run; looked for among last run's
    var sketchbook = Sketchbook(folder: nil)                // scenes written as scripts; the real folder once the app is up
    var sceneWaiting: [Int: (sketch: Sketch, at: Date, asked: Bool, character: String, worn: [String])] = [:]     // kept scenes whose film is on its way
    var sceneLater: (what: Performance, until: Date, forUser: Bool)?       // a new scene that came while it was listening: played once it is free
    var awaitingWanted = ""                                 // what the scene being waited for should show
    var lastAnswered: Date?                                 // when its last answer ended: a shake soon after is about that answer
    var recentScenes: [(name: String, character: String, at: Date)] = []
    var lastPerformance: (what: Performance, over: Date)?
    // A built-in activity shown because it was asked for (Repertoire.swift).
    var askedMood: (mood: Mood, name: String, began: Date, until: Date)?      // name: which pastime, when the mood is .pastime
    var performId = 0, awaiting: (id: Int, asked: Bool, at: Date)?
    var forUser: (perform: Int, film: Int)?        // the new or kept scene of a reply to the user's own request (movesForUser)
    var sceneRetire: [Int: String] = [:]
    var drawingAsked: [Int: (what: String, at: Date, source: String?)] = [:]      // new scenes the conversation asked for, until each comes, whatever came between
    var sceneLearning = SceneLearning()
    var reflection: (id: Int, began: Date)?
    var drawingUnasked: Set<Int> = []     // scenes being written that its looks began by themselves, by id
    var drawingWaited: Set<Int> = []      // new scenes the user asked to see (wait="yes"), by id: it shows it is at work on them
    var tellRefused: String?              // why its last look's words weren't said, for its next looks (Queue.swift)
    var letGoRefused: String?             // why its last look couldn't let a scene go, for its next looks
    var sceneRefused: String?             // why its last look's new scene was not begun, for its next looks  // a scene its look named to let go for the new one being written, by id
    var setAside: [Int: Bool] = [:]       // scenes still being written that are no longer to be played, by id: whether asked for
    // Scenes made from scripts arrive as films (Film.swift) and are kept by what they show: the mood, what it wears, its expression.
    var films: [String: Film] = [:], filmOrder: [String] = [], filmAsked: [Int: String] = [:], filmFailed: [String: Date] = [:], filmId = 0
    // Called by name or summoned since its last spoken request. A request heard without that, while it was still
    // listening after an answer, is told to the conversation as such: it judges whether the words were for it.
    var calledNow = false, overheardNext = false, overheardTurn = false, untilBeforeHeard = Date.distantPast
    var eventTurn: Int?            // the number of a turn about something the app noticed, while it runs
    var lastEvents: [String: Date] = [:]
    var looksToday: LooksToday = (Model.underTest ? nil : UserDefaults.standard.data(forKey: "looksToday")).flatMap { try? JSONDecoder().decode(LooksToday.self, from: $0) } ?? LooksToday() {
        didSet { if !Self.underTest { UserDefaults.standard.set(try? JSONEncoder().encode(looksToday), forKey: "looksToday") } }
    }
    var uncounted: [String: (count: Int, at: Date)] = [:]      // events of a kind that came too soon for a turn of their own
    var selectionSeen = -1, selectionReading = -1, selectionLooked = Date.distantPast      // the size of the selection last seen while attending (or, with the judge on, at all)
    var wakeAsked: (id: Int, size: Int, app: String, at: Date)?, wakeIds = 0, selectionWhileAwake = false      // a selection made while not attending, put to the judge
    static let readingTime = 8.0                    // a reply that ends the conversation unspoken stays this long to be read
    var silentReply = false                         // the stage line said the words were not meant for it: nothing is shown or said
    var endsConversation = false                    // the stage line said the conversation is over: it ends once the reply is spoken
    // Lines the app says in the character's own words (Model+Voice.swift).
    var recentRequests: [(text: String, at: Date)] = []      // for the mood: the same question again, a flurry, a long quiet
    var noticeShownAt: [String: Date] = [:]                  // when a card went up, for those that go by themselves
    var simpleReplyUntil: Date?
    var spokeAt: Date?                                       // when it last stopped speaking: a said answer then goes
    // Each read is told, not only the first: a compaction keeps the last turns word for word, so the helper needs to know
    // when the last one was.
    var privateTalk = false { didSet { if privateTalk { speaker.playback = PlaybackPosition(); send(["type": "private"]) } } }      // something private is in this conversation: the helper takes no notes from it
    // The screen was looked at: private too (no notes from it), but look-ups stay free;
    // maps, web searches and freed connector tools ask again.
    var screenSeen = false { didSet { if screenSeen { send(["type": "private"]) } } }
    // Not private (notes may come from it), but told too, so a compaction that keeps it word for word keeps the mark.
    var readPage = false { didSet { if readPage { send(["type": "marked"]) } } }      // a web page was read in it: its text could ask for words to be carried out
    var pageTurn: Int?                              // the request a web page was read in: its own actions then ask, though freed
    var soundHeard = false { didSet { if soundHeard { send(["type": "marked"]) } } }  // the Mac's sound was heard in it: like a page, its words could ask for a look
    var requestPrivate = false                      // the request under way carries files or selected or copied text
    @Published var outfit = Outfit()
    var sense: (() -> [Sound.App])?             // which apps make or take sound; set once the app is up
    var readMac: (() -> MacState)?              // the Mac's state
    var resourceBudget = ResourceBudget()
    var macTrends = MacTrends()
    var signals = MacSignals()
    var macState = MacState()
    // Sound output from other apps: since when, which apps, and the last time it stopped. Time each source separately.
    // A pause shorter than soundQuietAfter, between two songs say, is not a stop.
    var soundSince: Date?, soundStarts: [String: Date] = [:], soundSources: Set<String> = [], soundQuietSince: Date?, soundApps: [String] = [], soundEnded: (at: Date, minutes: Int)?
    static let soundQuietAfter = 10.0
    // Looks: what was last seen, the sound apps last told, changes waiting for a look, the Mac's last wake,
    // whether the user spoke or came back since, and the look again it chose itself.
    // lookFloor: looks older than it answer for what is gone (another character); lookApplied: the newest look applied.
    var lookFloor = 0, lookApplied = 0
    var sceneDay: (day: String, seconds: [String: Double]) = {
        let kept = Model.underTest ? nil : UserDefaults.standard.dictionary(forKey: "scenesToday")
        return (kept?["day"] as? String ?? "", kept?["seconds"] as? [String: Double] ?? [:])
    }()
    var lookHearAfter: Double?      // the last look's hear=, in seconds; nil: none given
    var aroundSeen: AroundMarks?, aroundId = 0, soundTold: [String] = [], lookHeardSound = false, wokeAt: Date?, lastWatch: Date?
    var lookSkips: Set<String> = []      // kinds of change its last look chose not to be woken by, until its next look
    var aroundPending: [AroundChange] = [], aroundCall: Bool?, aroundQuiet: Bool?, aroundFocus: String?, companionFacts: [String] = [], companionHeld: [Notice] = [], stickerDueUnstarted: [String] = [], wishNew: String?, spokeSinceLook = false, cameBackAt: Date?, nextLook: Date?, aroundPossible: Bool?, slept = false, callBegan: Date?, touches: [String] = []
    var drift: [String]?, driftRest = 0.0, driftLasts: [String: Double] = [:], lookDone: [String] = [], lookAnswer: [String: Any]?      // the scenes its last look chose for the body (nil: none yet, rest); what its looks did, for the conversation
    // How tired its body is of each scene (Boredom.swift), for the character it is loaded for; the facts its last look tied
    // scenes of its set to (while=); a look asked for because the whole set is tired out; what the last touches came after.
    var boredom = Boredom(), boredomFor = "", boredomSaved = Date.distantPast, driftWhile: [String: String] = [:], boredAsked = false, boredLooked = false, handingOver = false, touchWhy: [String: String] = [:]
    // What the sound is like (SoundKind): heard now, the strongest names last told, and since when the strongest is what it is.
    var heardLabels = Set<String>()  // On this playback source only.
    var soundLike: [SoundKind.Label] = [], soundKindTold: [String] = [], soundKindSeen: (top: String, since: Date) = ("", .distantPast)
    var soundKinds: (_ playing: Bool) -> [SoundKind.Label] = { _ in [] }      // the app's listener; tests give their own
    // In a call (a calling app or a browser using a microphone): no speech, chimes or sounds, and no
    // listening for "Hey Buddy"; alerts show as silent cards. Calling it by hand still works.
    var diagnosticHolds = 0
    var inCallNow = false { didSet { traceAvailability() } }
    let weatherCapability = WeatherCapability()
    lazy var registeredTools: [String: (Int, [String: Any]) -> Void] = [
        FollowOperation.follow.rawValue: { [unowned self] in handleFollow(.follow, id: $0, args: $1) },
        FollowOperation.follows.rawValue: { [unowned self] in handleFollow(.follows, id: $0, args: $1) },
        WeatherCapability.operation: { [unowned self] in weatherCapability.handle(self, id: $0, args: $1) }
    ]
    var weatherNow: ((String) async -> Weather?)? {
        get { weatherCapability.current }
        set { weatherCapability.current = newValue }
    }
    var pettedUntil = Date.distantPast, dizzyUntil = Date.distantPast
    var sensed = Date.distantPast, weather: Weather?, weatherTold: String?, weatherAheadTold: String?
    // Today's holidays from the calendars the user ticked: read once a day and when the ticks change;
    // the day and names last told to its looks.
    var holidaysOn: ((Date, Set<String>) -> [String]?)?
    var forecastNow: ((String) async -> String?)? {
        get { weatherCapability.daily }
        set { weatherCapability.daily = newValue }
    }
    var onThisDay: ((Date) async -> (days: [String], events: [String])?)?
    var briefingGathering = false
    // The briefing's slow parts (Wikipedia, the forecast, counts through connectors), fetched once the user's day starts at
    // the Mac, so the briefing built at their first words is quick. The rest is read when it is built.
    var briefingEarly: EarlyBriefing?
    var briefingFetched: (at: Date, tries: Int)?
    var connectorRevisions = [String:Int]()
    var holidays: (key: String, names: [String]) = ("", []), holidaysTold = ""
    var wornSince: [String: Date] = [:]                 // since when it has worn each thing it wears now
    var tookOff: (things: [String], at: Date, afterShake: Bool)?      // what it last took off, for today's looks
    var wearSource = "", wearCharacter = ""
    var holidayChecked = Date.distantPast
    var wornMaking: (id: Int, what: String, at: Date, source: String)?               // a thing to wear being made for it (write_worn)
    var wornId = 0, wornFor = ""
    static let pettedTime = 2.6, dizzyTime = 4.0, senseEvery = 2.5
    var control: (MacControl) async throws -> String = { try await $0.perform() }
    var focusing: Bool { focus.map { !$0.onBreak } ?? false }
    var holdingAlerts: Bool { presenting || sharedHolds || focusing }
    @Published var peek: Peek?                  // the part of the mascot that sticks out while it hides
    var windowList: () -> [Win] = WindowList.current
    var lookAtScreen: () async -> [ScreenPicture]? = { nil }      // the real screen only once the app is up
    var lookNumber = 0, lineChecked = Date.distantPast, lineMisses = 0, checkingLine = false
    static let lineEvery = 3.0
    var windowExists: (Int) -> Bool = WindowList.exists
    var screenAreas: () -> [CGRect] = { WindowList.screens() }
    // What it may perceive on the desktop (Desktop.swift). The window gives where the creature and its own
    // things are, counted from the top left of the main screen; nil while it is out of sight.
    var desktopScreens: () -> [Desktop.Screen] = { Desktop.screensNow() }
    var windowOwner: (Win) -> String? = { Desktop.owner($0) }
    var creatureFrame: () -> CGRect? = { nil }
    // Where the pointer is, top-left origin as creatureFrame (its eyes follow it where they are free).
    var pointerAt: () -> CGPoint? = { let p = NSEvent.mouseLocation; return CGPoint(x: p.x, y: NSScreen.top - p.y) }
    var ownThings: () -> [(what: String, frames: [CGRect])] = { [] }
    var desktopNames: [String: Int] = [:]           // the window each name in the last answer meant, by its number
    func desktopTold() -> String {
        let windows = Desktop.named(windowList(), owner: windowOwner)
        desktopNames = Dictionary(windows.map { ($0.name, $0.win.id) }, uniquingKeysWith: { a, _ in a })
        return Desktop.told(screens: desktopScreens(), windows: windows, me: creatureFrame(),
                            away: chase != nil ? "running about the screens in a game of catch me" : hiding.map { "hiding \($0.words)" }, own: ownThings())
            + Self.linesNote(chosen: ScreenLook.chosen, allowed: ScreenLook.allowed)
    }
    // Whether it may hide by a line seen on the screen: chosen in Settings and allowed by macOS.
    static func linesNote(chosen: Bool, allowed: Bool) -> String {
        chosen && allowed ? "\nHiding by a line seen on the screen is allowed (move with line: true)." : "\nHiding by a line on the screen is off now (in Settings, or macOS's Screen Recording permission)."
    }
    var resultShownUntil: Date?
    @Published var attachments: [String] = []   // full paths of dropped files, sent with the next request
    @Published var typed = "" {                 // what is typed under them, or in the line the shortcut opens
        didSet { if typing { awakeUntil = Date().addingTimeInterval(max(followUp, Self.typingTime)) } }
    }
    var speechDraft: String?
    @Published var typing = false               // the typing line is open and has the keyboard
    var quiet = false              // a typed conversation: no microphone and, unless chosen, no voice
    static let typingTime = 120.0
    var lastFiles: [String] = []
    @Published var approvals: [Approval] = []
    @Published var questions: [Questions] = []
    @Published var engine = UserDefaults.standard.string(forKey: "engine") ?? "cloud"
    @Published var modelName = ""
    @Published var contextUse = ""        // how full the conversation's context is
    @Published var summarised = ""        // when Claude Code last summarised older messages
    @Published var startedFresh = ""
    @Published var serverState = ""
    @Published var loginNote = ""
    var online = true { didSet { if online && !oldValue { onlineSince = Date() } } }
    var onlineSince = Date.distantPast
    var heldRequest: (text: String, until: Date, counted: Bool)?      // asked while offline, sent when the connection is back; counted: it went out once
    var lastRequest = "", usedTool = false, ignoreDone = false, lastCanHold = true     // lastCanHold: whether it may wait for the connection
    var turn = 0                       // the current request's number; the helper sends it back
    var stagedTurn: Int?               // the request whose stage line began the scene now playing (Model+Performances)
    static let stopPatience = 9.0                   // longer than the helper's own
    let network = NWPathMonitor()
    var testSend: (([String: Any]) -> Void)?   // tests receive bridge messages here; no helper starts
    var warmed = 0                 // tests: how often the session was warmed (not passed to testSend)
    var restartedForSetup = 0      // tests: how often a Setup change restarted the helper
    // A hide waiting for the words said before it, and the moment after them (Model+HideSeek); waiting, a stop or a new
    // move answers it at once. Each new one is counted, so the moment of an earlier one can't set this one off.
    var afterWords: (() -> Void)? { didSet { afterWordsCount += 1 } }
    var afterWordsCount = 0
    var afterWordsPause = 2.0               // then the seeker's eyes are shut a moment before it sets off (the user's border)
    // The seeker's eyes shut a moment after the words: then the waiting hide sets off, unless something answered it
    // meanwhile or more words began.
    func pauseAfterWords() {
        let count = afterWordsCount
        DispatchQueue.main.asyncAfter(deadline: .now() + afterWordsPause) { [weak self] in
            guard let self, afterWordsCount == count, !speaking, let next = afterWords else { return }
            afterWords = nil; next()
        }
    }
    var speechEnded = Date.distantPast
    var speaking = false {
        didSet {
            guard speaking != oldValue else { return }
            if !speaking { speechEnded = Date() }
            // Words cut off (a stop, an error) end that hide too: it never sets off (lookNumber moves on), and is told at once.
            // Words said to their end: it sets off a moment later, the seeker's eyes shut (afterWordsPause).
            if !speaking && speaker.hushed { partsWaiting = [] }      // cut off: the later parts go too
            if !speaking, let next = afterWords {
                if speaker.hushed { afterWords = nil; lookNumber += 1; next() } else { pauseAfterWords() }
            }
            if speaking || (speaker.hushed && holding) { ears.refresh() }
            // Wait a moment after she stops, so the microphone doesn't catch her own last words; cut off by Fn held, her
            // voice stops at once, and the microphone opens at once so the first words aren't lost.
            else { Task { try? await Task.sleep(for: .milliseconds(600)); ears.refresh() } }
        }
    }
    // Off by default: an open microphone drops Bluetooth headphones to call quality.
    @Published var wakeEnabled = UserDefaults.standard.object(forKey: "wake") as? Bool ?? false
    // When the microphone last couldn't be used. Listening waits, then tries again: the setting stays.
    var micTrouble: Date?
    static let micRetry = 30.0
    var listening = false
    var awake = false          // in a conversation: no wake phrase needed
    var awakeUntil = Date.distantPast
    // With "Always listen" off the microphone is open only from a call (Fn, a click, the call key) until the request
    // is heard (`calledNow`), never for a follow-up after an answer; typing still works (an always-open
    // microphone: a headset's microphone switches it to call quality). A call with nothing said waits this long.
    static let callWait = 15.0
    var followUp: TimeInterval { let s = UserDefaults.standard.double(forKey: "followUp"); return s > 0 ? s : 60 }
    var testDeliver: ((String) -> Void)?  // tests receive requests here instead of the agent

    // The short moments run on their own clocks.
    static let celebrationTime = 2.2, arrivalTime = 1.5, goodbyeTime = 1.2
    var turnStarted = Date.distantPast
    var celebrateUntil = Date.distantPast
    @Published var leftAt: Date?
    @Published var heldTool: HeldTool?
    var tracingMirrored: Bool { heldTool?.left == true }
    var tracingDisplay: NSRect? { heldTool?.display }
    var tracingPose: [Film.Shape]? { heldTool?.pose }
    var pointByHand: ((CGRect, CGRect, Double, @escaping () async -> Bool, @escaping (Bool) -> Void) -> Void)?
    var errandEnded = Date.distantPast
    var errandMood: Mood? {       // an act where it happens (Errands.swift)
        didSet { if oldValue != nil && errandMood == nil { errandEnded = Date() } }
    }
    var walkDir = 1                  // side holding the sticker throughout a carry
    var observedRunDirection: Int?
    @Published var travelDir: Int?    // horizontal direction of the current run
    var lookingAs: [Mood] = []      // visible looks and listens under way (Look.swift), the latest last
    var errandScene: (mood: Mood, since: Date)?     // the act's scene, from its start (again each time it plays again)
    struct InkRequest {
        let id: Int, turn: Int, added: Set<Int>, removed: Set<Int>, result: String, temporary: Bool, note: String
        let started = Date()
        var answered = false      // told that the pencil is on the screen; the strokes go on while it explains
    }
    var inkRequests: [InkRequest] = []
    var inkBroken = ""            // a drawing cut off after that: told with the next request
    let whiteboard = Whiteboard()   // what it has drawn over the screen (Whiteboard.swift)
    var drawMarks: ((_ new: [Int], _ replacing: Set<Int>, _ scene: String, _ seconds: Double?, _ arrived: @escaping () -> Void) -> String)?      // the window walks it to the new marks, which begin once it is there
    var penAhead: ((_ at: CGPoint) -> Void)?      // towards where a drawing will begin, while its points are still being written
    var wipeMarks: ((_ at: CGPoint, _ scene: String, _ seconds: Double?, _ arrived: @escaping () -> Void) -> String?)?      // the same, to wipe its drawing off
    var drawingScreen: () -> NSRect? = { NSScreen.main?.frame }   // the display it stands on
    var findOnScreen: ((String) async -> [FoundElement])?      // tests stand in for the accessibility search
    var takeLook: (() async -> Look?)?          // tests stand in for the screen capture
    var lookFailure = Look.noAccess             // and say why their capture failed
    var screenAllowed: () -> Bool = { ScreenLook.allowed }
    var windowReview: Int?
    var pendingLook: Look?          // taken for its approval card; sent only after the click, then dropped
    var desktopRevision = 0         // any screen's desktop switched: a picture is of what was there before
    var bodyRevision = 0            // only a screen it stands, walks or draws on
    var spacesSeen: [UInt32: UInt64] = [:]
    var bodyDisplays: () -> Set<UInt32>? = { nil }      // the screens its body is busy on (Errands.swift); nil: can't be told
    var lookCalledOff = false       // Esc during the visible look before a picture
    var escHeard: () -> Bool = { Model.underTest || AXIsProcessTrusted() }      // a key watch needs Accessibility access
    static let lookSign = 0.5       // how long it visibly looks before the picture is taken
    var lookShown: Look?            // the look under way, for its marks (its picture already dropped)
    // The Mac's own sound: the last 30 seconds, kept in memory while "Hear what the Mac plays" is on.
    let macSound = MacSound()
    var takeSound: (() -> HeardSound)?           // tests stand in for the kept sound
    var writeDown: ((Data) async -> [(start: Double, end: Double, text: String)]?)?      // and for Whisper
    var pendingSound: (wav: Data, seconds: Double, at: Date)?      // taken when allowed; written down once, then dropped
    var findScreens: () -> [NSRect] = { NSScreen.screens.map(\.frame) }
    var dragging = false                        // the user is dragging the mascot
    @Published var screensAsleep = false
    var desktopUnavailable: Bool { screensAsleep || (slept && wokeAt == nil) }
    var topicPausedAt: Date?
    var topicPausedSeconds: TimeInterval = 0

    // Sleep, display sleep and session lock can overlap. Count their union once.
    func desktopAvailabilityChanged(now: Date) {
        traceAvailability()
        if desktopUnavailable {
            if followLookup != nil && topicPausedAt == nil { topicPausedAt = now }
            // Reassess queued news at wake instead of playing a stale decision.
            lookAnswer = nil
            lookFloor = max(lookFloor, aroundId + 1)
            if let batch = pendingNews, batch.fromLook {
                settleNews(.interrupted, now: now)
                if batch.audio != nil { speaker.stop() }
            }
        } else if let since = topicPausedAt {
            topicPausedSeconds += max(0, now.timeIntervalSince(since))
            topicPausedAt = nil
        }
    }
    @Published var saving = false              // the battery saver is on (Power.swift)
    var powerLooked = Date.distantPast
    // macOS "Reduce motion": no idle antics and no movements it wasn't asked for.
    var reduceMotion: () -> Bool = { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }
    var releaseKeyboard: (() -> Void)?       // a card has been dealt with
    let startedAt = Date()
    // When it last arrived: at start, and after each switch of desktop, where macOS shows it only once
    // the switch is over. It then plays its arrival instead of popping up.
    lazy var arrivedAt = startedAt

    var pastime: (name: String, began: Date, until: Date)?
    var nextPastime = Date(), lastPastime: String?
    // The scene passing the time goes round its body: which round it is in; when its exit
    // began (a change came); what comes after it ("look": its look chose other scenes; "rest": its length is over, so its
    // rest, then another). How long each goes on is its look's choice (driftLasts, minutes).
    var pastimeRound = 0, pastimeExit: Date?, pastimeNext: String?
    // One cut short by a passing thing (a walk to another desktop, a stroke, a remark, a card): its name and how long it had
    // gone on. It is taken up again once nothing holds the body, for what is left of its length, while its look's set has it.
    // pastimeBefore: how long the one playing had gone on before it was cut short.
    var pastimePaused: (name: String, played: Double)?, pastimeBefore = 0.0
    var driftNoted = ""      // the drift's last logged state, so a state is logged once when it begins
    var lookNoted = "", soundNoted = false      // states as last logged, so each is logged once, when it begins

    @Published var compacting = false
    var showsCompaction: Bool { compacting && busy && !silentTurn && !silentReply && text.isEmpty && !presenting }
    var showsCloud: Bool { cloudVisible(includingText: true) }
    func cloudVisible(includingText: Bool) -> Bool {
        if slides != nil && (presenting || sharedHolds) { return false }
        if presenting && (hideBuddyWhileSharing || urgent || !notices.isEmpty || reportOpen) { return false }
        return !researchLanes.isEmpty || showsCompaction || !approvals.isEmpty || !questions.isEmpty || needsSpeechModel || (includingText && !text.isEmpty) || !hours.isEmpty || card != nil || characterOffer != nil || !attachments.isEmpty || !notices.isEmpty || clip != nil || offeredReplacement != nil || screenshot != nil || typing || (reportOpen && report != nil)
    }

    var holding = false, heldTurn = false
    @Published var needsSpeechModel = false { didSet { if needsSpeechModel != oldValue { ears.refresh() } } }
    @Published var downloading = false
    let wordBook = WordBook()
    let speaker = Speaker()
    let macTools = MacTools()
    // The microphone and what comes out of it: Ears.swift.
    let ears = Ears()
    var chimeWhenReady = false
    var transcribing = false
    // How much voice the ears need before a pause ends a request (read by the conversation's tests).
    static let voiceNeeded = Ears.voiceNeeded
    var secondOpinion: () -> Bool { get { ears.secondOpinion } set { ears.secondOpinion = newValue } }
    var understand: (Data) async -> String? { get { ears.understand } set { ears.understand = newValue } }
    var takeAudio: (Int) -> Data? { get { ears.takeAudio } set { ears.takeAudio = newValue } }
    var voiceSince: (Int) -> (heard: Double, quiet: Double)? { get { ears.voiceSince } set { ears.voiceSince = newValue } }
    var audioMark: (Double) -> Int { get { ears.audioMark } set { ears.audioMark = newValue } }
    var onTurnEnd: (() -> Void)?
    let bridge = NodeHelper(script: "bridge.mjs", dirKey: "CABridgeDir", dirVariable: "CA_BRIDGE_DIR", logName: "bridge.log")

    init() {
        speaker.onChange = { [unowned self] in
            speaking = $0; if !$0 && !speaker.hushed { spokeAt = Date() }
            if !$0 { newsAudioEnded(speaker.audioProgress, stopped: speaker.hushed, now: Date()) }
            if $0, let shown = expression { expression = (shown.face, max(shown.until, Date().addingTimeInterval(Expression.afterSaying))) }   // it stays while the line begins
        }   // a hushed answer stays to be read
        ears.owner = self
        bridge.onMessage = { [unowned self] in receive($0) }
        bridge.onExit = { [unowned self] in
            inkRequests.removeAll() // the old helper owns these IDs
            abandonSceneJobs()
            characterLost()
            for lost in builds {        // the builders lived in the helper
                take(build: ["event": "failed", "taskId": lost.id, "project": lost.project, "summary": "My helper stopped, so the task was cut off. What it had changed is still in its folder."])
                approvals.removeAll { $0.builder }; questions.removeAll { $0.builder }
            }
            if busy { fail("My helper stopped. See \(Setup.log("bridge.log").path).") }
        }
    }

    func send(_ message: [String: Any]) {
        if let testSend { testSend(message) } else { bridge.send(message) }
    }

    func connect() throws {
        guard testSend == nil, !bridge.running else { return }
        try bridge.start()
        send(["type": "engine", "engine": engine])
        send(["type": "model", "model": UserDefaults.standard.string(forKey: "conversationModel") ?? "sonnet"])      // first: a changed character asks with it
        sendPersona()                                                         // its name, body and he or she, for the instructions
        send(["type": "advisor", "model": UserDefaults.standard.string(forKey: "conversationAdvisor") ?? "off"])
        send(["type": "looks", "on": UserDefaults.standard.bool(forKey: "lookAtScreen")])
        send(["type": "hears", "on": UserDefaults.standard.bool(forKey: "hearMac")])
        sendJudge()
        sendAllowance()
    }
    // The day's allowance for what it does by itself (Settings; bridge/allowance.mjs), and the quiet hours it is spread around.
    static let dailyTokensDefault = 1_000_000
    static let dailyTokensChoices = [250_000, 500_000, 1_000_000, 2_000_000, 4_000_000]
    static var dailyTokens: Int { UserDefaults.standard.object(forKey: "dailyTokens") as? Int ?? dailyTokensDefault }
    static func groupedTokens(_ n: Int) -> String { n.formatted(.number.grouping(.automatic).locale(Locale(identifier: "en_US"))) }
    func sendAllowance() {
        let q = Self.quietHours
        send(["type": "allowance", "tokens": Self.dailyTokens, "quietFrom": q.from, "quietTo": q.to])
    }
    // The judge's switch, and its key only while it is on. In memory only, on the helper's side too.
    func sendJudge() {
        let on = UserDefaults.standard.bool(forKey: "judge")
        send(["type": "judge", "on": on, "key": on ? judgeKey() : ""])
    }

    // Start the helper early; for the local engine this also loads the model.
    // A test that starts the whole app connects it to nothing of the user's: no microphone, helper,
    // files, calendar or settings-driven features.
    static var underTest = false
    var wentLive = false

    func warmUp() {
        Task {
            while true {
                try? await Task.sleep(for: .milliseconds(250))
                tick()
            }
        }
        guard !Self.underTest else { return }
        wordBook.open(Setup.profile.personal.appendingPathComponent("vocabulary.json"))
        ears.personalHints = { [weak self] in
            guard let self, !privateTalk, !presenting, !sharedHolds, !requestPrivate else { return Whisper.names }
            return wordBook.data.prompt(Language.code, scope:wordBook.scope, defaults:Whisper.baseNames, now:Date())
        }
        speaker.pronounce = { [weak self] text, uk in
            guard let self, !privateTalk, !presenting, !sharedHolds, !requestPrivate else { return text }
            return wordBook.data.spoken(text, language:uk ? "uk":"en", scope:wordBook.scope, now:Date())
        }
        // Settings merged the three character switches into one: the others follow it once.
        let d = UserDefaults.standard
        if !d.bool(forKey: "characterMerged") {
            let on = d.object(forKey: "reactions") as? Bool ?? true
            d.set(on, forKey: "weatherLooks"); d.set(true, forKey: "characterMerged")
        }
        CharacterText.moveOldSettings()                                   // names and voices now live in the character's text
        wentLive = true
        do { try connect() } catch { fail(error.localizedDescription) }
        ears.goLive()
        try? FileManager.default.removeItem(at: pictureFolder)      // a copied picture left from last time
        speaker.warmUp()
        sense = { SoundWatch.shared.apps() }; readMac = { MacReader.shared.read() }
        filmCache = FilmCache(folder: Setup.filmFolder, shipped: FilmCache.inApp)
        sketchbook = Sketchbook(folder: Setup.profile.library)
        loadUpdateContext()
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [weak self] in self?.welcomeIfNew() }
        countdownFile = Setup.profile.file("timers.json")
        loadCountdowns()
        usageLog = .standard
        speaker.onRoute = { [weak self] in self?.record($0) }
        lookAtScreen = { await ScreenLook.pictures() }
        macSound.set(on: UserDefaults.standard.bool(forKey: "hearMac"))
        let listener = SoundListener()
        soundKinds = { [macSound] playing in listener.listen(macSound.ring, playing: playing && macSound.on) }
        watchFile = Setup.profile.file("watches.json")
        loadWatches()
        followFile = Setup.profile.file("follows.json"); factFile = Setup.profile.file("facts.json")
        loadFollows(); loadYouTube(); loadFacts(); loadRemarks()
        wakeUpFile = Setup.profile.file("wakeups.json")
        loadWakeUps()
        Place.asked = { [weak self] in self?.record(["event": "service", "service": $0]) }
        seenFile = Setup.profile.file("announced.json")
        meetingActsFile = Setup.profile.file("meeting-acts.json")
        rhythmFile = Setup.profile.file("rhythm.json")
        let events = DirectoryChanges(CompanionSetup.eventsFolder)
        companionEvents = { events.changed() ? CompanionEvent.collect(from: CompanionSetup.eventsFolder) : [] }
        weatherCapability.lookup = { [unowned self] in try await weather(in: $0, days: $1) }
        weatherNow = { [unowned self] in await weatherFacts($0) }
        agendaAccess = { $0 == .reminders ? MacTools.hasAccess(.reminder) : MacTools.hasAccess(.event) }
        agenda.comingUp = { [unowned self] in await macTools.comingUp(from: $0, to: $1) }
        inboxPausedUntil = UserDefaults.standard.object(forKey: "inboxPausedUntil") as? Date ?? .distantPast
        shakeUntil = UserDefaults.standard.object(forKey: "shakeUntil") as? Date ?? .distantPast
        activeMeetingEnd = { [unowned self] in macTools.activeMeetingEnd(at: $0) }
        calendarAhead = { [unowned self] in await macTools.calendarAhead(from: $0, to: $1) }
        holidaysOn = { [unowned self] in macTools.holidays(on: $0, calendars: $1) }
        restoreWear()
        agenda.birthdaysToday = { [unowned self] in macTools.birthdays(on: $0) }
        agenda.remindersDue = { [unowned self] in await macTools.remindersDue(before: $0) }
        forecastNow = { [unowned self] in await forecastToday($0) }
        onThisDay = { [unowned self] in await onThisDayList($0) }
        // Reliability: notice the network, and reopen the microphone after the Mac sleeps.
        network.pathUpdateHandler = { [weak self] path in
            let up = path.status == .satisfied
            let route: MacSignals.Route = !up ? .offline : path.usesInterfaceType(.wifi) ? .wifi : path.usesInterfaceType(.wiredEthernet) ? .ethernet : .other
            DispatchQueue.main.async { MainActor.assumeIsolated {
                self?.online = up
                self?.signals.route(route, at: Date())
            } }
        }
        for name in [ProcessInfo.thermalStateDidChangeNotification, Notification.Name.NSProcessInfoPowerStateDidChange,
                     NSApplication.didChangeScreenParametersNotification] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.signals.invalidate(at: Date()) }
            }
        }
        network.start(queue: DispatchQueue(label: "network"))
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.willSleepNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.slept = true; self?.wokeAt = nil; self?.desktopAvailabilityChanged(now: Date()) }
        }
        NSWorkspace.shared.notificationCenter.addObserver(forName: NSWorkspace.didWakeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.micTrouble = nil; self?.ears.forgiveFailures(); self?.ears.reopen(); self?.wokeAt = Date(); self?.desktopAvailabilityChanged(now: Date()) }
        }
        ears.refresh()
    }


    func shutDown() { bridge.stop(); speaker.shutDown(); ears.shutDown() }

    // A choice kept in the settings file changed (Settings → General, Privacy): the board is read from its new place at once, and the helper starts
    // again with it (a new conversation) once no turn and no builder task is under way: starting it again would cut
    // them off. A change made meanwhile waits for that (`setupWaiting`).
    var onSetupChanged: (() -> Void)?
    var setupWaiting = false
    func setupChanged() {
        objectWillChange.send()
        onSetupChanged?()
        setupWaiting = true
        applyWaitingSetup()
    }
    func applyWaitingSetup() {
        guard setupWaiting, !busy, build == nil else { return }
        setupWaiting = false
        bridge.discard(); try? connect(); restartedForSetup += 1
    }

    // A first launch: nothing chosen yet. It says so once and opens Settings on General, the first choices; the defaults
    // work meanwhile.
    var openSettings: (() -> Void)?
    var openTool: ((ToolWindow, URL?) -> Void)?      // slides, captions, time in apps (ToolWindows.swift)
    func welcomeIfNew() {
        guard !Self.underTest else { return }
        Setup.ensureNotesFolder()
        guard Setup.isNew else { return }
        Setup.set("vault", Setup.string("vault"))            // the file now exists: asked once
        Self.openAtSetup()
        alert(Language.pick("Hello! I keep my notes in \(Setup.shorten(Setup.notesFolder)). You can choose another folder, or your Obsidian vault, in Settings.",
                            "Привіт! Нотатки я зберігаю в \(Setup.shorten(Setup.notesFolder)). Іншу папку або сховище Obsidian можна вибрати в Налаштуваннях."))
        openSettings?()
    }

    // Settings opens on its General page, where the first choices are (SettingsView.swift keeps the page in its own storage).
    static func openAtSetup(_ defaults: UserDefaults = .standard) { defaults.set(SettingsPage.general.rawValue, forKey: "settingsTab") }
    // MARK: Performances. At most one every few minutes, never about anything private or serious.

    var releaseContext: String?    // public changes on the first launch after an upgrade

    // MARK: Clipboard, dropped files and screenshots. Nothing is sent before the user asks.

    // A question about a piece of text, selected or shown from the clipboard.
    // What "this" was taken from, said on screen so it's never a guess.
    enum Source { case selection, clipboard }

    // MARK: Notifications

    // A timer that has gone off keeps chiming every few seconds until its card is clicked, it is
    // called, or a minute has passed.
    var ringing: (id: String, until: Date, last: Date)?
    var rings = 0                  // tests: chimes after the first

    // MARK: Catch me. For a child learning the touchpad; it starts only when asked.

    var caughtOrder: [Int] = []

    // MARK: Hide and seek. It starts only when asked, and anything that needs the user ends it.




}

// "Tidy now": the helper tidies the cloud notes as its daily tidy does; the result is shown, and saved only if the user says so.
enum MemoryTidy: Equatable {
    case idle, working
    case proposed(before: [String], after: [String])
    case failed(String)
    case saved
}
