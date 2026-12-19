import Foundation

extension SelfTests {
    static func plan(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-plan" else { return }
        var wrong = 0
        func check(_ name: String, _ ok: Bool) {
            print(ok ? "PASS" : "FAIL", name)
            if !ok { wrong += 1 }
        }
        let name = UUID().uuidString, store = UserDefaults(suiteName: name)!
        var m = PlanMonitor(storage: store), now = Date(), scope = "one", reset = now.timeIntervalSince1970 + 1800
        func sample(_ used: Double, wait: Double = 60) {
            now.addTimeInterval(wait)
            let id = m.poll(now)
            check("poll due", id != nil)
            m.receive(["id": id ?? "", "used": used, "reset": reset, "scope": scope], now: now)
        }
        func take() -> Notice? { m.take(now) }
        sample(49.99)
        check("no rounding into the first crossing and no early poll", take() == nil && m.poll(now.addingTimeInterval(59)) == nil)
        sample(50); check("half left", take()?.id == "plan|50")
        m = PlanMonitor(storage: store)
        sample(52); check("no repeat after restart", take() == nil)
        sample(75); check("quarter left", take()?.id == "plan|25")
        sample(74); check("jitter", take() == nil)
        sample(95); check("five percent left", take()?.id == "plan|5")
        scope = "two"
        sample(46); sample(96)
        let card = take()
        check("only the most urgent and the actual amount", card?.id == "plan|5" && card?.title.contains("4%") == true)
        sample(100); check("no repeat on exhaustion", take() == nil)
        reset += 1800
        sample(50); check("a held card waits", m.pending)
        sample(78); sample(52)
        check("a held crossing survives a stale rebound", take()?.id == "plan|25")
        sample(52); check("no second warning after a rebound", take() == nil)
        sample(95); now.addTimeInterval(61); check("stale sample", take() == nil)
        let id = m.poll(now)!
        m.receive(["id": "late", "used": 100.0, "reset": reset, "scope": scope], now: now)
        check("foreign reply", !m.pending)
        m.receive(["id": id, "used": 101.0, "reset": reset, "scope": scope], now: now)
        check("bad percentage and backoff", !m.pending && m.poll(now.addingTimeInterval(61)) == nil)
        reset = now.timeIntervalSince1970 + 121
        sample(95, wait: 120); now.addTimeInterval(2)
        check("expired while waiting", take() == nil)
        UserDefaults.standard.setVolatileDomain(["speak": false, "wake": false, "quietFrom": 0, "quietTo": 0], forName: UserDefaults.argumentDomain)
        now = Date()
        let model = Model()
        model.engine = "cloud"
        model.plan = PlanMonitor(storage: store)
        var sent = 0, alerts = 0
        model.testSend = { _ in sent += 1 }; model.onAlert = { _ in alerts += 1 }
        let ticket = model.plan.poll(now)!
        model.receive(["type": "plan_sample", "id": ticket, "scope": "new", "reset": now.timeIntervalSince1970 + 500, "used": 99.0])
        now.addTimeInterval(1)
        model.inCallNow = true; model.notify(now: now)
        check("no warning on a call", model.notices.isEmpty && alerts == 0 && model.plan.pending)
        model.inCallNow = false; model.notify(now: now)
        check("one local warning without a model event", model.notices.first?.id == "plan|5" && alerts == 1 && sent == 0)
        model.notify(now: now.addingTimeInterval(16))
        check("the card leaves the queue", model.notices.isEmpty && alerts == 1)
        store.removePersistentDomain(forName: name)
        let look: [String: Any] = ["event": "look", "tokens": 120]
        let other: [String: Any] = ["event": "spent", "kind": "scene", "tokens": 30]
        let rows = [look, other, ["event": "spent", "kind": "look", "tokens": 120]]
        let tokens = UsageLog.daySummary("day", rows)["tokens"] as? [String: Int]
        check("charge a look once in both summaries", tokens?["own"] == 150 && UsageLog.summary(rows).contains("150"))
        let partial = UsageLog.summary([
            ["event": "done", "by": "resume", "cost": 9.25, "sdk_total": 9.25],
            ["event": "done", "by": "reuse", "cost": 0.25, "sdk_total": 9.50]])
        check("historical resume totals stay out of the estimate",
              partial.contains("0.25") && !partial.contains("9.50") && UsageLog.clean(["sdk_total": 9.5])["sdk_total"] as? Double == 9.5)
        let timing = UsageLog.clean(["sdk_text_ms": 60, "visible_ms": 95, "judge_ms": 30, "prefetch_ms": 5, "created": 20, "request": "discard"])
        check("new diagnostics are numeric", timing.count == 5 && timing["created"] as? Int == 20 && timing["request"] == nil)
        check("legacy logs", UsageLog.backgroundUnits([look, other]) == 150)
        exit(wrong == 0 ? 0 : 1)
    }
}
