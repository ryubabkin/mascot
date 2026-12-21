import Foundation

extension SelfTests {
    @MainActor static func providerChecks(_ check: (String, Bool) -> Void) async {
        let now = Date()
        let defaults = UserDefaults.standard
        let old = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        defer { defaults.setVolatileDomain(old, forName: UserDefaults.argumentDomain) }
        let host = Model()
        let early: EarlyBriefing = (BoardMemory.dayKey(now), nil, nil, nil, [:])
        host.boardCapability.cards = { [BoardCard(id:"id", state:"active", title:"Private subject")] }
        host.agenda.remindersDue = { _ in 4 }
        host.agenda.comingUp = { _, _ in ([Meeting(id:"1", title:"Private subject", start:now.addingTimeInterval(60), place:"Secret")], []) }
        let selected = ["reminders","meetings","stickers"]
        let topics = selected.map { BriefingTopic(id:$0, name:"same display name") }
        guard let data = try? JSONEncoder().encode(topics) else { check("providers: encode fixture",false); return }
        for language in ["en","uk"] {
            defaults.setVolatileDomain(old.merging(["language":language, "boardReminders":"on", "briefingTopics":data]) { _, value in value },
                                       forName: UserDefaults.argumentDomain)
            let parts = await host.briefingFacts(now:now,early:early)
            let references: [TopicReference] = [.reminders,.calendar,.board]
            check("providers: ordered private counts and typed follow-ups in " + language,
                  parts.compactMap(\.providerID) == selected && parts.compactMap(\.reference) == references &&
                  !parts.contains { $0.text.contains("Private subject") || $0.text.contains("Secret") } &&
                  parts.first?.text.contains(language == "uk" ? "Нагадувань" : "Reminders") == true)
            host.recentTopic = nil
            for part in parts {
                host.finishMorningPart(part,outcome:.acknowledged,now:now)
                check("providers: actual delivered reference " + (part.providerID ?? ""),host.recentTopic?.reference == part.reference && host.recentTopic?.providerID == part.providerID)
            }
            host.agendaAccess = { _ in false }
            check("providers: lost permission blocks prepared evidence in " + language,
                  parts.filter { $0.available() }.compactMap(\.providerID) == ["stickers"])
            _ = await host.briefingFacts(now:now,early:early)
            check("providers: denied differs from empty",host.preparation["meetings"] == .unavailable)
            host.agendaAccess = { _ in true }
            host.agenda.remindersDue = { _ in 0 }
            _ = await host.briefingFacts(now:now,early:early)
            check("providers: zero is empty",host.preparation["reminders"] == .empty)
            host.agenda.remindersDue = { _ in 4 }
            host.briefingProviders.removeValue(forKey:"meetings")
            let remaining = await host.briefingFacts(now:now,early:early)
            check("providers: absent built-in never turns into an agent lookup",remaining.compactMap(\.providerID) == ["reminders","stickers"])
            host.briefingProviders["meetings"] = BriefingProvider.builtIns.first { $0.id == "meetings" }
        }
        host.connectors = [Connector(["name":"Local", "key":"Local", "status":"connected"])]
        let custom = BriefingTopic(id:"private",name:"Private",connector:"Local")
        var snapshot = early
        snapshot.counted[custom.id] = ConnectorCount(key:"Local",revision:0,value:23)
        let prepared = BriefingProvider.custom(host,custom,snapshot)
        host.connectorRevisions["Local"] = 1
        let replayed = BriefingProvider.custom(host,custom,snapshot)
        check("providers: old connector count cannot return after disable and re-enable",
              prepared.text.contains("23") && !prepared.available() && !replayed.text.contains("23"))
        let sample = Fact(n:42,category:"feed",source:"Test",text:"Private subject",added:now)
        host.facts = [sample]
        var part = host.newsPart([sample],topic:"Updates")
        part.markCoverage([1])
        host.finishMorningPart(part,outcome:.spoken,now:now)
        check("providers: exact delivered IDs, without spoken text",host.recentTopic?.reference == .news([42]) && host.recentTopic?.deliveredIDs == [42])
        let prior = host.recentTopic?.reference
        host.finishMorningPart(MorningPart(topic:"Other",text:"test"),outcome:.interrupted,now:now)
        check("providers: interruption preserves last heard topic",host.recentTopic?.reference == prior)
    }
}
