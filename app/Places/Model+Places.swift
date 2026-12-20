import SwiftUI
import AVFoundation
import MapKit
import Network
import ServiceManagement

// Part of the Model (Model.swift), kept with the rest of its area.
@MainActor extension Model {
    // A random spot, none twice until all have been seen.
    // A random spot from the list, each once before any comes again; "there" then means it.
    func randomSpot() -> Place {
        if spotsLeft.isEmpty { spotsLeft = Place.randomSpots.shuffled() }
        let spot = spotsLeft.removeLast()
        lastPlace = spot
        return spot
    }
    func open(_ wanted: Place) -> String {
        lastPlace = wanted
        record(["event": "service", "service": Place.Service.chosen == .google ? "Google Maps" : "Apple Maps"])
        guard let link = wanted.link(), openMap(link) else { return Language.pick("I couldn't open the map.", "Не вдалося відкрити карту.") }
        return Language.pick("Here it is on the map.", "Ось на карті.")
    }
    // The button under an answer about a place.
    func showPlaceOnMap() {
        guard let wanted = place else { return }
        place = nil; placeAskedUntil = .distantPast; speaker.stop()
        _ = open(wanted)
        releaseKeyboard?()
    }
    // The button under an answer about a web page (show_link): its site's name, and the page in the browser.
    static func siteName(_ url: URL) -> String {
        // Its end, where the site is decided: "login.bank.com.evil.io" shows as "…bank.com.evil.io", never as "login.bank.com".
        let host = url.host?.lowercased() ?? "", name = host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
        return name.count > 32 ? "…" + name.suffix(31) : name
    }
    func openShownLink(now: Date = Date()) {
        guard let wanted = link else { return }
        if !buddyHidden { attention.react(.opened, now: now) }
        acknowledgeNews(now: now)
        link = nil; speaker.stop()
        if let last = remarks.last, !last.link.isEmpty, last.link == wanted.absoluteString { reacted("opened its link", now: now) }
        record(["event": "service", "service": "link opened"])
        openLink(wanted)
        releaseKeyboard?()
    }
    func json(_ url: URL) async throws -> [String: Any] {
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 30))
        let code = (response as? HTTPURLResponse)?.statusCode ?? 0
        guard code == 200, let obj = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { throw Failure("HTTP \(code) from \(url.host ?? "server")") }
        return obj
    }
    // Where the city is: Apple's map search first, which knows a village with its region ("Obukhiv, Kyiv
    // oblast"), where Open-Meteo's name search finds nothing or the wrong place;
    // Open-Meteo's search when Apple finds nothing. The city is all that is sent, to Apple and then Open-Meteo.
    // Found once a run for each name: its looks ask for the weather every half hour.
    func findPlace(_ city: String) async throws -> (lat: Double, lon: Double, name: String?)? {
        if let known = placesFound[city] { return known }
        var found = await applePlace(city)
        if found == nil { found = try await place(of: city) }
        guard let found else { return nil }
        placesFound[city] = found
        return found
    }
    func applePlace(_ city: String) async -> (lat: Double, lon: Double, name: String?)? {
        if let own = applePlaceOverride { return await own(city) }
        record(["event": "service", "service": "Apple map search"])
        let request = MKLocalSearch.Request()
        request.naturalLanguageQuery = city
        request.resultTypes = .address
        guard let found = try? await MKLocalSearch(request: request).start(), let first = found.mapItems.first else { return nil }
        let at = first.location.coordinate
        return (at.latitude, at.longitude, first.name)
    }
    // Where the city is, by Open-Meteo.
    func place(of city: String) async throws -> (lat: Double, lon: Double, name: String?)? {
        var geo = URLComponents(string: "https://geocoding-api.open-meteo.com/v1/search")!
        geo.queryItems = [.init(name: "name", value: city), .init(name: "count", value: "1")]
        let found = try await json(geo.url!)
        guard let first = (found["results"] as? [[String: Any]])?.first,
              let lat = first["latitude"] as? Double, let lon = first["longitude"] as? Double else { return nil }
        return (lat, lon, first["name"] as? String)
    }
    static let aheadHours = 6
    // The weather for its looks and scenes; only when switched on: the city goes to Open-Meteo, as for a forecast.
    func weatherFacts(_ city: String) async -> Weather? {
        guard let place = try? await findPlace(city) else { return nil }
        var f = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        f.queryItems = [.init(name: "latitude", value: "\(place.lat)"), .init(name: "longitude", value: "\(place.lon)"),
                        .init(name: "current", value: "temperature_2m,weather_code,is_day"), .init(name: "timezone", value: "auto"),
                        .init(name: "hourly", value: "weather_code"), .init(name: "forecast_hours", value: "\(Self.aheadHours)")]
        guard let data = try? await json(f.url!), let now = data["current"] as? [String: Any],
              let temperature = now["temperature_2m"] as? Double, let code = now["weather_code"] as? Int else { return nil }
        var w = Weather.from(code: code, temperature: temperature, daytime: now["is_day"] as? Int != 0)
        // The next hours, for a sharp change coming: whether it is one, and worth saying, is its looks' judgement.
        if let h = data["hourly"] as? [String: Any], let times = h["time"] as? [String], let codes = h["weather_code"] as? [Int] {
            w.ahead = Weather.ahead(now: w.sky, hours: zip(times, codes).map { ($0, $1) })
        }
        return w
    }
    // Today's forecast for the morning briefing, in words (Model.forecastWords); the city goes to Open-Meteo, as above.
    // Wikipedia's "on this day" for today's date, in Ukrainian when the app speaks it, else English; nil when it can't be read.
    func onThisDayList(_ now: Date) async -> (days: [String], events: [String])? {
        let c = Calendar.current.dateComponents([.month, .day], from: now), language = Language.pick("en", "uk")
        guard let month = c.month, let day = c.day else { return nil }
        // The two parts it uses, side by side (the whole day, with births and deaths, is about 780 KB).
        @Sendable func part(_ kind: String) async -> [String: Any] {
            guard let url = URL(string: String(format: "https://api.wikimedia.org/feed/v1/wikipedia/%@/onthisday/%@/%02d/%02d", language, kind, month, day)) else { return [:] }
            return (try? await json(url)) ?? [:]
        }
        async let holidays = part("holidays"), selected = part("selected")
        return Self.thisDay(from: await holidays.merging(await selected) { a, _ in a })
    }
    func forecastToday(_ city: String) async -> String? {
        guard let place = try? await findPlace(city) else { return nil }
        var f = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        f.queryItems = [.init(name: "latitude", value: "\(place.lat)"), .init(name: "longitude", value: "\(place.lon)"),
                        .init(name: "hourly", value: "temperature_2m,weather_code"), .init(name: "forecast_days", value: "1"), .init(name: "timezone", value: "auto"),
                        .init(name: "current", value: "temperature_2m")]
        guard let data = try? await json(f.url!), let h = data["hourly"] as? [String: Any], let times = h["time"] as? [String],
              let temps = h["temperature_2m"] as? [Double], let codes = h["weather_code"] as? [Int],
              let now = (data["current"] as? [String: Any])?["time"] as? String, let hourNow = Int(now.dropFirst(11).prefix(2)) else { return nil }
        let hours = zip(times, zip(temps, codes)).compactMap { t, v in Int(t.dropFirst(11).prefix(2)).map { (hour: $0, temperature: v.0, code: v.1) } }
        return Self.forecastWords(hours: hours, from: hourNow)
    }
    // The city comes from the conversation, which knows it from its notes or asks (no
    // field in Settings). The last one found is kept for the weather its looks are given.
    func weather(in asked: String, days: Int = 1) async throws -> (String, [Hour]) {
        let city = asked.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? UserDefaults.standard.string(forKey: "city") ?? "" : asked.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !city.isEmpty else { throw Failure("No city is known yet: ask the user which city, then call it again with that city.") }
        guard let place = try await findPlace(city) else { throw Failure("I can't find \(city): ask the user for the city's name as on a map.") }
        UserDefaults.standard.set(city, forKey: "city")
        var f = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        f.queryItems = [.init(name: "latitude", value: "\(place.lat)"), .init(name: "longitude", value: "\(place.lon)"),
                        .init(name: "current", value: "temperature_2m,wind_speed_10m"),
                        .init(name: "hourly", value: "temperature_2m"), .init(name: "forecast_hours", value: "24"),
                        .init(name: "daily", value: "temperature_2m_min,temperature_2m_max,weather_code,precipitation_probability_max"),
                        .init(name: "forecast_days", value: "\(max(1, min(7, days)))"), .init(name: "timezone", value: "auto")]
        let data = try await json(f.url!)
        guard let now = data["current"] as? [String: Any], let t = now["temperature_2m"] as? Double,
              let wind = now["wind_speed_10m"] as? Double, let h = data["hourly"] as? [String: Any],
              let times = h["time"] as? [String], let temps = h["temperature_2m"] as? [Double]
        else { throw Failure("unexpected weather reply") }
        let chart = zip(times, temps).enumerated().map { Hour(id: $0.offset, label: String($0.element.0.suffix(5)), temp: $0.element.1) }
        let name = place.name ?? city
        let later = days > 1 ? (data["daily"] as? [String: Any]).flatMap(Self.dayForecasts).map { " Day by day: " + $0 } ?? "" : ""
        return (Language.pick("\(name): \(t) °C, wind \(wind) km/h.\(later) Next 24 hours:", "\(name): \(t) °C, вітер \(wind) км/год.\(later) Наступні 24 години:"), chart)
    }
    // Open-Meteo's days in words, for the conversation: "Fri 11 Dec: -2 to 3 °C, snow, 70% chance of rain or snow".
    static func dayForecasts(_ daily: [String: Any]) -> String? {
        guard let dates = daily["time"] as? [String], let lows = daily["temperature_2m_min"] as? [Double], let highs = daily["temperature_2m_max"] as? [Double],
              let codes = daily["weather_code"] as? [Int], dates.count == lows.count, dates.count == highs.count, dates.count == codes.count, !dates.isEmpty else { return nil }
        let chances = daily["precipitation_probability_max"] as? [Any] ?? []
        let read = DateFormatter(); read.dateFormat = "yyyy-MM-dd"; read.locale = Locale(identifier: "en_US_POSIX")
        let say = DateFormatter(); say.dateFormat = "EEE d MMM"; say.locale = Locale(identifier: "en_US_POSIX")
        return dates.indices.map { i in
            let day = read.date(from: dates[i]).map(say.string) ?? dates[i]
            let range = "\(Int(lows[i].rounded())) to \(Int(highs[i].rounded())) °C"
            let chance = (i < chances.count ? chances[i] as? Int : nil).map { ", \($0)% chance of rain or snow" } ?? ""
            return "\(day): \(range), \(Weather.sky(codes[i]))\(chance)"
        }.joined(separator: "; ")
    }

}
