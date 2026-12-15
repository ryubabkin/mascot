// Street View found out of sight (prototype). Google's own page, loaded in invisible web views, rewrites its address
// to the view it shows: "…/maps/@<lat>,<lng>,3a,…!1e1…!1s<view id>!2e<kind>…" (kind 0: Google's own photo; others:
// someone's photosphere). Only the view found is then opened, once, facing the place. No key: the same page a
// browser loads. Only the position goes to Google, as with the link itself.
import AppKit
import WebKit
import CoreLocation

struct StreetFound: Equatable {
    var id: String, latitude: Double, longitude: Double, google: Bool

    // What a page's address says: nil while it isn't a view's page yet; .some(nil) when the page showed no view.
    static func read(_ address: String) -> StreetFound?? {
        guard !address.contains("api=1"), let pano = address.range(of: "!1e1") else { return nil }
        let rest = String(address[pano.upperBound...])
        guard let at = address.range(of: "/maps/@"), let id = value(after: "!1s", in: rest) else { return .some(nil) }
        let numbers = address[at.upperBound...].split(separator: ",").prefix(2).compactMap { Double($0) }
        guard numbers.count == 2, abs(numbers[0]) <= 90, abs(numbers[1]) <= 180 else { return .some(nil) }
        return .some(StreetFound(id: id, latitude: numbers[0], longitude: numbers[1], google: value(after: "!2e", in: rest) == "0"))
    }

    private static func value(after mark: String, in text: String) -> String? {
        guard let r = text.range(of: mark) else { return nil }
        let v = text[r.upperBound...].prefix { !"!?&/".contains($0) }
        return v.isEmpty ? nil : (String(v).removingPercentEncoding ?? String(v))
    }

    func metres(to place: Place) -> Double {
        guard let a = place.latitude, let b = place.longitude else { return 0 }
        return CLLocation(latitude: latitude, longitude: longitude).distance(from: CLLocation(latitude: a, longitude: b))
    }

    // The compass direction from the view to the place.
    func heading(to place: Place) -> Double {
        guard let a = place.latitude, let b = place.longitude else { return 0 }
        let f1 = latitude * .pi / 180, f2 = a * .pi / 180, dl = (b - longitude) * .pi / 180
        let y = sin(dl) * cos(f2), x = cos(f1) * sin(f2) - sin(f1) * cos(f2) * cos(dl)
        return (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }

    // Google's documented link to this very view, turned toward the place (unless the view stands on it).
    func link(facing place: Place) -> URL? {
        var parts = URLComponents(string: "https://www.google.com/maps/@")!
        parts.queryItems = [URLQueryItem(name: "api", value: "1"), URLQueryItem(name: "map_action", value: "pano"),
                            URLQueryItem(name: "pano", value: id), URLQueryItem(name: "viewpoint", value: "\(latitude),\(longitude)")]
        if metres(to: place) > 15 { parts.queryItems?.append(URLQueryItem(name: "heading", value: String(Int(heading(to: place).rounded())))) }
        return parts.url
    }

    // For the conversation: what was opened, in numbers; it decides what to say.
    func told(for place: Place) -> String {
        let m = Int(metres(to: place).rounded())
        return "The view is \(m <= 15 ? "at the place itself" : "\(m) metres from the place, turned toward it"); it is \(google ? "Google's own photo" : "a photosphere someone took")."
    }
}

// One invisible Google Maps page.
@MainActor final class HiddenPage: NSObject {
    static let longest = 10.0       // seconds Google's page gets to show a view: as long as the Chrome search waits
    static let settle = 2.0         // seconds a page that says "no view" gets to add one (it may write the id later)

    private let window: NSWindow, view: WKWebView
    private var watch: NSKeyValueObservation?, waiting: CheckedContinuation<StreetFound??, Never>?, sawNone = false

    override init() {
        window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 800, height: 600), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.ignoresMouseEvents = true
        let setup = WKWebViewConfiguration()
        setup.applicationNameForUserAgent = "Version/18.0 Safari/605.1.15"
        setup.mediaTypesRequiringUserActionForPlayback = .all
        setup.websiteDataStore = .nonPersistent()      // no cookies kept: Google can't tie the positions looked up together
        view = WKWebView(frame: NSRect(x: 0, y: 0, width: 800, height: 600), configuration: setup)
        super.init()
        window.contentView?.addSubview(view)
        window.orderBack(nil)
    }

    // nil: no answer in time.
    func look(_ url: URL) async -> StreetFound?? {
        await withCheckedContinuation { done in
            waiting = done
            watch = view.observe(\.url, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in
                    guard let self, let address = self.view.url else { return }
                    // Somewhere else than Google Maps (a consent page): no answer will come.
                    if address.host != "www.google.com" && address.scheme != "about" { return self.finish(nil) }
                    guard let read = StreetFound.read(address.absoluteString) else { return }
                    if read != nil { return self.finish(read) }
                    guard !self.sawNone else { return }
                    self.sawNone = true
                    Task { @MainActor [weak self] in try? await Task.sleep(for: .seconds(Self.settle)); self?.finish(.some(nil)) }
                }
            }
            view.load(URLRequest(url: url))
            Task { @MainActor [weak self] in try? await Task.sleep(for: .seconds(Self.longest)); self?.finish(nil) }
        }
    }

    private func finish(_ result: StreetFound??) {
        guard let done = waiting else { return }
        waiting = nil; watch = nil
        view.stopLoading(); view.loadHTMLString("", baseURL: nil)
        window.orderOut(nil); window.close()
        done.resume(returning: result)
    }
}

// Views found before, so asking again is instant: only positions and view ids, kept a month.
enum StreetMemory {
    static let kept = 200, days = 30.0
    private static let key = "streetViews"

    private static func spot(_ place: Place) -> String? {
        guard let a = place.latitude, let b = place.longitude else { return nil }
        return String(format: "%.4f,%.4f", a, b)
    }

    static func recall(_ place: Place) -> StreetFound?? {
        guard let spot = spot(place), let e = (UserDefaults.standard.dictionary(forKey: key) ?? [:])[spot] as? [String: Any],
              let at = e["at"] as? Double, Date().timeIntervalSince1970 - at < days * 86_400 else { return nil }
        guard let id = e["id"] as? String, let a = e["lat"] as? Double, let b = e["lng"] as? Double else { return .some(nil) }
        return .some(StreetFound(id: id, latitude: a, longitude: b, google: e["google"] as? Bool ?? false))
    }

    static func keep(_ found: StreetFound?, for place: Place) {
        guard let spot = spot(place) else { return }
        var all = UserDefaults.standard.dictionary(forKey: key) ?? [:]
        var e: [String: Any] = ["at": Date().timeIntervalSince1970]
        if let found { e["id"] = found.id; e["lat"] = found.latitude; e["lng"] = found.longitude; e["google"] = found.google }
        all[spot] = e
        let now = Date().timeIntervalSince1970
        all = all.filter { now - ((($0.value as? [String: Any])?["at"] as? Double) ?? 0) < days * 86_400 }
        if all.count > kept {
            let oldest = all.sorted { (($0.value as? [String: Any])?["at"] as? Double ?? 0) < (($1.value as? [String: Any])?["at"] as? Double ?? 0) }
            for (k, _) in oldest.prefix(all.count - kept) { all[k] = nil }
        }
        UserDefaults.standard.set(all, forKey: key)
    }
}

extension MapBrowser {
    static let atOnce = 4           // Google pages loaded at the same time: each is a whole Google Maps
    static var found: StreetFound?  // the view the last search opened, for the answer

    // The search out of sight: the place itself, then the spots round it (spots(roads:)), a few at once. Google's own
    // photo nearest the place wins; a photosphere only when there is none. nil: Google's page didn't answer at the
    // place itself. "every": each spot answered (and the search wasn't stopped), so "none" can be trusted.
    // "look" loads one page and reads it (a stand-in in the self-tests); "roads" asks Apple for the paths nearest it.
    typealias Looker = @MainActor (URL) async -> StreetFound??
    static func hidden(_ place: Place, still: () -> Bool, look: @escaping Looker = { await HiddenPage().look($0) },
                       roads: (Place) async -> [Place] = { await $0.roads() }) async -> (view: StreetFound?, every: Bool)? {
        guard let first = place.streetViewLink, let atPlace = await look(first) else { return nil }
        if let view = atPlace, view.google { return (view, true) }
        guard still() else { return (atPlace, false) }
        var every = true, best: StreetFound? = atPlace
        let rest = place.spots(roads: await roads(place)).dropFirst().compactMap(\.streetViewLink)
        for start in stride(from: 0, to: rest.count, by: atOnce) {
            guard still() else { every = false; break }
            let batch = Array(rest[start..<min(start + atOnce, rest.count)])
            let seen: [StreetFound??] = await withTaskGroup(of: StreetFound??.self) { group in
                for url in batch { group.addTask { @MainActor in await look(url) } }
                var all: [StreetFound??] = []
                for await one in group { all.append(one) }
                return all
            }
            for one in seen {
                guard let one else { every = false; continue }
                guard let view = one else { continue }
                if best == nil || (view.google && !best!.google) || (view.google == best!.google && view.metres(to: place) < best!.metres(to: place)) { best = view }
            }
            if best?.google == true { break }
        }
        return (best, every)
    }

    // Street View the new way, falling back to the visible search when Google's page doesn't answer out of sight.
    static func streetHidden(_ place: Place, still: () -> Bool, look: @escaping Looker = { await HiddenPage().look($0) },
                             roads: (Place) async -> [Place] = { await $0.roads() }, show: @MainActor (URL) -> Bool = { open($0) }) async -> StreetResult? {
        found = nil
        var result = StreetMemory.recall(place)
        if result == nil {
            guard let searched = await hidden(place, still: still, look: look, roads: roads) else { return nil }
            guard still() else { return .stopped }
            if searched.view != nil || searched.every { StreetMemory.keep(searched.view, for: place) }
            result = .some(searched.view)
        }
        guard let view = result ?? nil else { return .nothingNear }
        guard let link = view.link(facing: place), show(link) else { return .failed }
        found = view
        return .shown
    }
}
