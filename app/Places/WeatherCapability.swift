import Foundation

// The registration lives on the model. Both ordinary calls and speculative
// reads arrive at the same handler. Only a separate host card can save a city.
@MainActor final class WeatherCapability {
    static let operation = "local_weather"
    static var saved: String { UserDefaults.standard.string(forKey: "city")?.trimmingCharacters(in: .whitespacesAndNewlines) ?? "" }
    static var enabled: Bool {
        get { UserDefaults.standard.bool(forKey: "weatherLooks") }
        set {
            guard newValue != enabled else { return }
            revision += 1
            UserDefaults.standard.set(newValue, forKey: "weatherLooks")
        }
    }
    private static var revision = 0
    struct Scope: Equatable {
        let city: String
        let revision: Int
    }
    static var background: Scope? {
        guard enabled, !saved.isEmpty else { return nil }
        return Scope(city: saved, revision: revision)
    }

    private var active: Scope?
    private var refresh: Task<Void, Never>?
    private var asked = Date.distantPast
    private var cardID = 0
    var lookup: ((String, Int) async throws -> (String, [Hour]))?
    var current: ((String) async -> Weather?)?
    var daily: ((String) async -> String?)?

    func poll(_ host: Model, now: Date) {
        let scope = Self.background
        if scope != active || scope == nil && host.weather != nil {
            refresh?.cancel()
            active = scope
            asked = .distantPast
            host.weather = nil
            host.weatherTold = nil
            host.weatherAheadTold = nil
        }
        guard let scope, let current, now.timeIntervalSince(asked) >= Weather.every else { return }
        asked = now
        refresh?.cancel()
        refresh = Task { [weak host] in
            guard !Task.isCancelled, scope == Self.background,
                  let value = await current(scope.city), !Task.isCancelled, scope == Self.background else { return }
            host?.weather = value
            host?.sensed = .distantPast
        }
    }

    func briefing(_ scope: Scope?) async -> String? {
        guard let scope, scope == Self.background, !Task.isCancelled else { return nil }
        let text = await daily?(scope.city)
        return scope == Self.background && !Task.isCancelled ? text : nil
    }

    func topic(_ name: String, text: String?, scope: Scope?) -> MorningPart? {
        guard let scope, let text, scope == Self.background else { return nil }
        return MorningPart(topic: name, text: "Weather today: \(text).", available: { scope == Self.background })
    }

    static func fits(_ city: String) -> Bool {
        city.count <= 100 && !city.unicodeScalars.contains(where: { CharacterSet.controlCharacters.contains($0) || $0.properties.isBidiControl })
    }
    // The city typed in Settings: kept once a forecast for it came.
    func choose(_ city: String, _ host: Model) async -> Bool {
        guard Self.fits(city), let lookup else { return false }
        host.record(["event": "service", "service": "Open-Meteo"])
        guard (try? await lookup(city, 1)) != nil else { return false }
        keep(city, host); return true
    }
    private func keep(_ city: String, _ host: Model) {
        Self.revision += 1
        UserDefaults.standard.set(city, forKey: "city")
        poll(host, now: Date())
    }

    func handle(_ host: Model, id: Int, args: [String: Any]) {
        let deadline = ContinuousClock.now + .seconds(110)
        let turn = host.turn, saved = Self.saved, revision = Self.revision
        let named = (args["city"] as? String ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let city = named.isEmpty ? saved : named
        let days = (args["days"] as? NSNumber)?.intValue ?? 1
        let propose = args["offerSaveCity"] as? Bool == true && !named.isEmpty && city != saved
        func reply(_ ok: Bool, _ text: String) {
            host.send(["type": "app_result", "id": id, "ok": ok, "text": text])
        }
        guard host.busy, let lookup else { reply(false, "Forecast unavailable."); return }
        guard !city.isEmpty else { reply(false, "No saved city. Ask which city to check."); return }
        guard Self.fits(city),
              (1...7).contains(days) else { reply(false, "Invalid forecast request."); return }
        host.record(["event": "service", "service": "Open-Meteo"])
        Task { [host] in
            do {
                let (said, chart) = try await lookup(city, days)
                guard host.busy, host.turn == turn, !named.isEmpty || saved == Self.saved else {
                    reply(false, "That request is over."); return
                }
                host.hours = chart
                let forecast = said + (chart.isEmpty ? "" : " (An hourly chart is on screen now.)")
                guard propose else { reply(true, forecast); return }
                guard !host.privateTalk, !host.requestPrivate, !host.overheardTurn, host.eventTurn == nil,
                      Self.saved == saved, Self.revision == revision, ContinuousClock.now < deadline else {
                    reply(true, forecast + " City not saved."); return
                }
                let detail = Language.pick(
                    "Save \(city) for weather? This replaces the default forecast city. When weather is enabled, briefings and scenes use Apple Maps and Open-Meteo for this city.",
                    "Зберегти \(city) як основне місто для погоди? Якщо погоду ввімкнено, огляди та сценки використовуватимуть Apple Maps і Open-Meteo для цього міста.")
                cardID -= 1
                host.approvals.append(Approval(id: cardID, tool: Language.pick("Save weather city", "Зберегти місто"), detail: detail,
                    sessionRule: "", subagent: false, unsandboxed: false, localDecision: { [weak host] allow in
                        guard let host, host.busy, host.turn == turn else { return }
                        let save = allow && !host.privateTalk && !host.requestPrivate && !host.overheardTurn &&
                            host.eventTurn == nil && ContinuousClock.now < deadline && Self.saved == saved && Self.revision == revision
                        if save { host.weatherCapability.keep(city, host) }
                        host.send(["type": "app_result", "id": id, "ok": true,
                                   "text": forecast + (save ? " Saved the forecast city." : " City not saved.")])
                    }))
            } catch { reply(false, "The weather couldn't be fetched: \(error.localizedDescription)") }
        }
    }
}
