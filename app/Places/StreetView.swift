// Google's Street View, a few places for a random jump, and the one Chrome tab maps are shown in.
import AppKit
import MapKit

extension Place {
    // Google's documented link to a panorama near a position.
    var streetViewLink: URL? {
        guard let latitude, let longitude, abs(latitude) <= 90, abs(longitude) <= 180 else { return nil }
        return URL(string: "https://www.google.com/maps/@?api=1&map_action=pano&viewpoint=\(latitude),\(longitude)")
    }

    // Where a named place is. Wikipedia first: it knows landmarks, also by a Ukrainian name in
    // another case ("Софії Київської"), where Apple's search found another town. An address with a
    // number, or anything Wikipedia has no position for, is asked of Apple. Only the name is sent.
    // Told which outside service a name went to, for the debug log.
    @MainActor static var asked: ((String) -> Void)?

    static func locate(_ name: String) async -> (latitude: Double, longitude: Double)? {
        // A house number in the place itself ("Volodymyrska 24") is an address: Apple's job.
        if !(name.split(separator: ",").first ?? "").contains(where: \.isNumber) {
            await asked?("Wikipedia")
            if let found = await wikipedia(name) { return found }
        }
        await asked?("Apple map search")
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = name
        guard let found = try? await MKLocalSearch(request: request).start(), let first = found.mapItems.first else { return nil }
        let at = first.location.coordinate
        return (at.latitude, at.longitude)
    }

    private static func wikipedia(_ name: String) async -> (latitude: Double, longitude: Double)? {
        let language = Language.isCyrillic(name) ? "uk" : "en"
        var parts = URLComponents(string: "https://\(language).wikipedia.org/w/api.php")!
        parts.queryItems = [("action", "query"), ("format", "json"), ("formatversion", "2"), ("generator", "search"), ("gsrsearch", name),
                            ("gsrlimit", "3"), ("prop", "coordinates"), ("colimit", "max")].map { URLQueryItem(name: $0.0, value: $0.1) }
        var request = URLRequest(url: parts.url!, timeoutInterval: 8)
        request.setValue("buddy/1.0 (personal desktop app)", forHTTPHeaderField: "User-Agent")
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return position(in: json, for: name)
    }

    // Words that name a kind of place, not which one: they can't show that a result is the right one.
    private static let kinds = ["вули", "площ", "прос", "бульв", "пров", "собо", "церк", "храм", "музе", "парк", "буди", "стан",
                                "stre", "squa", "aven", "road", "chur", "cath", "muse", "park", "the"]

    // The word that says which place is meant: the first telling one before any comma. Its beginning
    // only, because endings change with the case. Nil for a bare kind of place, such as "a church".
    static func telling(_ name: String) -> String? {
        let main = name.lowercased().split(separator: ",").first.map(String.init) ?? ""
        return main.split { !$0.isLetter && $0 != "'" && $0 != "’" }.map(String.init)
            .first { word in word.count >= 3 && !kinds.contains { word.hasPrefix($0) } }.map { String($0.prefix(4)) }
    }

    // The first result that has a position and whose own title, brackets aside, holds that word. (With
    // looser matching, any "... street (Kyiv)" passed for "Kyivska street".)
    static func position(in json: [String: Any], for name: String) -> (latitude: Double, longitude: Double)? {
        guard let stem = telling(name) else { return nil }
        let pages = ((json["query"] as? [String: Any])?["pages"] as? [[String: Any]] ?? []).sorted { ($0["index"] as? Int ?? 99) < ($1["index"] as? Int ?? 99) }
        for page in pages {
            let title = (page["title"] as? String ?? "").lowercased().replacingOccurrences(of: "\\([^)]*\\)", with: "", options: .regularExpression)
            guard title.contains(stem), let at = (page["coordinates"] as? [[String: Any]])?.first,
                  let latitude = at["lat"] as? Double, let longitude = at["lon"] as? Double else { continue }
            return (latitude, longitude)
        }
        return nil
    }

    // The spot itself, then rings round it at 80 and 250 metres.
    var nearby: [Place] {
        guard let latitude, let longitude else { return [] }
        var all = [self]
        for (metres, ways) in [(80.0, [0.0, 90, 180, 270]), (250.0, [45.0, 135, 225, 315])] {
            for way in ways {
                let north = metres * cos(way * .pi / 180) / 111_320, east = metres * sin(way * .pi / 180) / (111_320 * max(0.2, cos(latitude * .pi / 180)))
                all.append(Place(name: name, latitude: latitude + north, longitude: longitude + east))
            }
        }
        return all
    }

    // Where to look for a view, nearest first: the place, then the paths and roads nearest to it, then rings round it;
    // a point within 40 metres of one already in the list is left out (Google takes the view nearest a point, within
    // about 50 metres).
    func spots(roads: [Place]) -> [Place] {
        var all: [Place] = []
        for p in [self] + roads + nearby.dropFirst() {
            guard let a = p.latitude, let b = p.longitude else { continue }
            let here = CLLocation(latitude: a, longitude: b)
            if !all.contains(where: { here.distance(from: CLLocation(latitude: $0.latitude!, longitude: $0.longitude!)) < 40 }) { all.append(p) }
        }
        return all
    }
    // The paths and roads nearest to it: Apple's walking directions from it start with a straight step to the nearest
    // path, so every later point of the route lies on one; the first three at least 40 metres from it and from each
    // other. Only the position is sent. A landmark in a park, on a square or by a river is often further from a road
    // than Google looks.
    func roads() async -> [Place] {
        guard let latitude, let longitude else { return [] }
        await Place.asked?("Apple walking directions")
        let request = MKDirections.Request()
        request.source = MKMapItem(location: CLLocation(latitude: latitude, longitude: longitude), address: nil)
        request.destination = MKMapItem(location: CLLocation(latitude: latitude + 0.002, longitude: longitude + 0.002), address: nil)
        request.transportType = .walking
        guard let line = try? await MKDirections(request: request).calculate().routes.first?.polyline, line.pointCount > 1 else { return [] }
        var kept: [CLLocation] = [], start = CLLocation(latitude: latitude, longitude: longitude)
        for i in 1..<min(line.pointCount, 200) where kept.count < 3 {
            let at = line.points()[i].coordinate, here = CLLocation(latitude: at.latitude, longitude: at.longitude)
            if ([start] + kept).allSatisfy({ here.distance(from: $0) >= 40 }) { kept.append(here) }
        }
        return kept.map { Place(name: name, latitude: $0.coordinate.latitude, longitude: $0.coordinate.longitude) }
    }

    // Well-known spots on streets that Google has photographed, for a jump to somewhere.
    static var randomSpots: [Place] {
        let spots: [(String, String, Double, Double)] = [
            ("Times Square, New York", "Таймс-сквер, Нью-Йорк", 40.758000, -73.985500),
            ("Abbey Road, London", "Еббі-Роуд, Лондон", 51.532000, -0.177300),
            ("Tower Bridge, London", "Тауерський міст, Лондон", 51.505500, -0.075400),
            ("Champs-Élysées, Paris", "Єлисейські поля, Париж", 48.869800, 2.307800),
            ("the Colosseum, Rome", "Колізей, Рим", 41.890600, 12.490800),
            ("the Grand Canal, Venice", "Гранд-канал, Венеція", 45.438000, 12.335800),
            ("Shibuya Crossing, Tokyo", "перехрестя Сібуя, Токіо", 35.659500, 139.700500),
            ("the Sydney Opera House", "Сіднейська опера", -33.857600, 151.213500),
            ("Copacabana, Rio de Janeiro", "Копакабана, Ріо-де-Жанейро", -22.971100, -43.182200),
            ("Table Mountain Road, Cape Town", "дорога до Столової гори, Кейптаун", -33.948300, 18.402900),
            ("Lombard Street, San Francisco", "Ломбард-стріт, Сан-Франциско", 37.802100, -122.418700),
            ("the Golden Gate Bridge", "міст Золоті Ворота", 37.819900, -122.478600),
            ("the Strip, Las Vegas", "бульвар Лас-Вегас-Стрип", 36.112700, -115.172800),
            ("Reykjavík's Skólavörðustígur", "вулиця Скоулавьордюстігюр, Рейк'явік", 64.143600, -21.928900),
            ("Charles Bridge, Prague", "Карлів міст, Прага", 50.086500, 14.411400),
            ("La Rambla, Barcelona", "Ла-Рамбла, Барселона", 41.381700, 2.173000),
            ("the Brandenburg Gate, Berlin", "Бранденбурзькі ворота, Берлін", 52.516300, 13.378900),
            ("Dam Square, Amsterdam", "площа Дам, Амстердам", 52.373000, 4.892700),
            ("Orchard Road, Singapore", "Орчард-роуд, Сінгапур", 1.304800, 103.831800),
            ("the Plaza de Mayo, Buenos Aires", "Травнева площа, Буенос-Айрес", -34.608300, -58.372200),
            ("Zócalo, Mexico City", "площа Сокало, Мехіко", 19.432600, -99.133200),
            ("the Pyramids of Giza", "піраміди в Гізі", 29.975300, 31.137600),
            ("Khreshchatyk, Kyiv", "Хрещатик, Київ", 50.447000, 30.522000),
            ("Rynok Square, Lviv", "площа Ринок, Львів", 49.841900, 24.031600),
            ("Derybasivska Street, Odesa", "Дерибасівська, Одеса", 46.484600, 30.736200),
            ("the Old Town of Kraków", "Старе місто, Краків", 50.061600, 19.937300),
            ("Nyhavn, Copenhagen", "Нюгавн, Копенгаген", 55.679700, 12.590600),
            ("Gamla Stan, Stockholm", "Гамла-стан, Стокгольм", 59.325000, 18.070700),
        ]
        return spots.map { Place(name: Language.pick($0.0, $0.1), latitude: $0.2, longitude: $0.3) }
    }
}

// Shows Google Maps in one Chrome tab, the same one each time, instead of a new tab for every map.
// Only a tab the app opened itself is reused, and only while it still shows Maps, so nothing of the
// user's is overwritten. macOS asks once to let the app control Chrome; if refused, or with another
// browser, a new tab is opened the ordinary way. The script is fixed: the address is only an argument.
@MainActor enum MapBrowser {
    static let script = """
    on run argv
        set wanted to item 1 of argv
        set known to item 2 of argv
        set shown to my show(wanted, known)
        if wanted does not contain "map_action=pano" then return shown
        -- Google rewrites the address once the page has loaded; a view that exists gets a "!1s" in it.
        repeat 20 times
            delay 0.5
            set now to my addressOf(shown)
            if now does not contain "api=1" and now contains "!1e1" then
                if now contains "!1s" then return shown
                return shown & " none"
            end if
        end repeat
        return shown
    end run

    on addressOf(known)
        tell application id "com.google.Chrome"
            repeat with w in windows
                repeat with t in tabs of w
                    if ((id of t) as text) is known then return URL of t
                end repeat
            end repeat
        end tell
        return ""
    end addressOf

    on show(wanted, known)
        tell application id "com.google.Chrome"
            if known is not "" then
                repeat with w in windows
                    set n to 0
                    repeat with t in tabs of w
                        set n to n + 1
                        if ((id of t) as text) is known and URL of t starts with "https://www.google.com/maps" then
                            set URL of t to wanted
                            set active tab index of w to n
                            set index of w to 1
                            activate
                            return known
                        end if
                    end repeat
                end repeat
            end if
            if (count of windows) is 0 then
                make new window
                set t to active tab of window 1
                set URL of t to wanted
            else
                set t to make new tab at end of tabs of window 1 with properties {URL:wanted}
            end if
            activate
            return (id of t) as text
        end tell
    end show
    """

    static func isGoogleMaps(_ url: URL) -> Bool { url.scheme == "https" && url.host == "www.google.com" && url.path.hasPrefix("/maps") }

    static var chromeIsDefault: Bool {
        URL(string: "https://www.google.com/maps").flatMap { NSWorkspace.shared.urlForApplication(toOpen: $0) }
            .flatMap { Bundle(url: $0)?.bundleIdentifier } == "com.google.Chrome"
    }

    // What the script printed: the tab it used, and whether the spot had nothing to show.
    nonisolated static func read(_ printed: String) -> (tab: String, empty: Bool) {
        let parts = printed.split(whereSeparator: \.isWhitespace).map(String.init)
        return (parts.first ?? "", parts.dropFirst().first == "none")
    }

    // Runs the script; nil if it couldn't (refused, or Chrome didn't answer).
    private static func run(_ url: URL) async -> (tab: String, empty: Bool)? {
        let known = UserDefaults.standard.string(forKey: "mapTab") ?? ""
        let printed: String? = await withCheckedContinuation { done in
            let p = Process(), out = Pipe()
            p.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
            p.arguments = ["-e", script, url.absoluteString, known]
            p.standardOutput = out; p.standardError = FileHandle.nullDevice
            p.terminationHandler = { ended in
                let text = String(decoding: out.fileHandleForReading.readDataToEndOfFile(), as: UTF8.self)
                done.resume(returning: ended.terminationStatus == 0 ? text : nil)
            }
            do { try p.run() } catch { p.terminationHandler = nil; done.resume(returning: nil) }
        }
        guard let printed else { return nil }
        let result = read(printed)
        UserDefaults.standard.set(result.tab, forKey: "mapTab")
        return result
    }

    static func open(_ url: URL) -> Bool {
        guard isGoogleMaps(url), chromeIsDefault else { return NSWorkspace.shared.open(url) }
        Task { if await run(url) == nil { NSWorkspace.shared.open(url) } }
        return true
    }

    // Street View at a place, or at the nearest point round it that has a view (spots(roads:)): the paths and roads
    // near it are asked of Apple only when the place itself has none. Only with Chrome can the app see whether a view
    // loaded; otherwise the spot itself is opened as it is. "still" says whether the request is still wanted: after
    // Stop, nothing more is opened.
    static func street(_ place: Place, still: () -> Bool = { true }) async -> StreetResult {
        guard let first = place.streetViewLink else { return .failed }
        if let done = await streetHidden(place, still: still) { return done }      // out of sight first (HiddenStreet.swift)
        guard still() else { return .stopped }
        guard chromeIsDefault else { return NSWorkspace.shared.open(first) ? .shown : .failed }
        let result = await look(place, still: still, show: { await run($0).map { !$0.empty } }, roads: { await $0.roads() })
        return result == .failed && NSWorkspace.shared.open(first) ? .shown : result
    }
    // The search itself: "show" opens a link and says whether a view came (nil: it couldn't be opened).
    static func look(_ place: Place, still: () -> Bool, show: (URL) async -> Bool?, roads: (Place) async -> [Place]) async -> StreetResult {
        guard let first = place.streetViewLink, let seen = await show(first) else { return .failed }
        if seen { return .shown }
        guard still() else { return .stopped }
        let near = await roads(place)
        for spot in place.spots(roads: near).dropFirst() {
            guard still() else { return .stopped }
            guard let link = spot.streetViewLink, let seen = await show(link) else { return .failed }
            if seen { return .shown }
        }
        return .nothingNear
    }
}

enum StreetResult { case shown, nothingNear, failed, stopped }
