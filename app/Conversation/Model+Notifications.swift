import SwiftUI
import AVFoundation
import Network
import ServiceManagement

// Part of the Model (Model.swift), kept with the rest of its area.
@MainActor extension Model {
    // MARK: Notifications
    func loadSeen() {
        guard let seenFile, let saved = Store.load([String: Date].self, from: seenFile) else { return }
        seenNotices = saved.filter { Date().timeIntervalSince($0.value) < 2 * 86_400 }
    }
    func saveSeen() {
        if let seenFile { Store.save(seenNotices, to: seenFile) }
    }
    func preference(_ key: String, _ otherwise: Bool) -> Bool { UserDefaults.standard.object(forKey: key) as? Bool ?? otherwise }
    func alert(_ line: String, silent: Bool = false, ukrainian: Bool? = nil) {
        onAlert?(silent ? "silent: " + line : line)
        if inCallNow || silent { return }       // in a call, or urgent within the user's borders: the card shows, silently
        if testSend == nil && testDeliver == nil { NSSound(named: "Glass")?.play() }
        speaker.say(line, always: true, ukrainian: ukrainian)
    }
    // A slow answer may arrive while the user is looking elsewhere: say it's there and keep it on screen, unless the
    // reply's own stage line said it needn't wait (keep="no": its judgement).
    func keepIfSlow(_ slow: Bool) {
        guard slow, keepMarked != false, preference("taskAlerts", true), !text.isEmpty || card != nil else { return }
        unread = true; keptAt = Date()
        if holdingAlerts || urgent { return }      // it stays on screen, without a sound
        if testSend == nil && testDeliver == nil { NSSound(named: "Glass")?.play() }
        onAlert?("done")
    }
    // An ordinary answer asks for no click: kept while the user is away, it goes by itself once they have been at the
    // Mac long enough to read it (a click closes it sooner). Only a decision waits for them.
    func closeSeen(now: Date) {
        guard unread, !busy, !speaking, !urgent, !typing, !holding, !listening, !transcribing, !buddyHidden, !screensAsleep,
              approvals.isEmpty, questions.isEmpty, notices.isEmpty, offeredReplacement == nil, clip == nil, screenshot == nil,
              partsWaiting.isEmpty, attachments.isEmpty, characterOffer == nil, morningOffer?.state != .asked, userPresent() else { seenSince = nil; return }
        let since = seenSince ?? now; seenSince = since
        let length = text.count + (card.map { $0.title.count + $0.note.count + $0.items.reduce(0) { $0 + $1.text.count + $1.detail.count + $1.when.count } } ?? 0)
        guard now.timeIntervalSince(since) >= max(Self.readingTime, Double(length) / 12) else { return }
        let news = pendingNews != nil      // its links stay in the inbox
        acknowledgeNews(now: now); unread = false
        // Something to open or go through stays, as under a quick answer; so do a silent briefing part's words, which the next one needs.
        if morningActive == nil, news || link == nil && place == nil && hours.isEmpty && (card == nil || card?.kind == "list") { clearAnswer() }
    }
    func testTurnStarted(_ date: Date) { turnStarted = date }
    static let ringFor = 60.0, ringEvery = 4.0
    func ring(now: Date) {
        guard let r = ringing else { return }
        guard now < r.until, notices.contains(where: { $0.id == r.id }) else { ringing = nil; return }
        guard now.timeIntervalSince(r.last) >= Self.ringEvery, !speaking, !inCallNow else { return }
        ringing?.last = now; rings += 1
        onAlert?("timer sound")
        if testSend == nil && testDeliver == nil { NSSound(named: "Glass")?.play() }
    }
    func acknowledge() {
        guard !notices.isEmpty else { return }
        let seen = notices.removeFirst(); speaker.stop(); releaseKeyboard?()
        // A meeting's card clicked: how long before its start it was said, and how soon it was clicked, for the looks.
        if seen.id.hasPrefix("meeting|"), let starts = seen.starts, let shown = noticeShownAt[seen.id] { tookMeeting(said: shown, starts: starts, clicked: Date()) }
        // A Claude Code session's card: its app comes forward, where the session waits.
        if seen.id.hasPrefix("companion|"), !seen.app.isEmpty, testSend == nil,
           let app = NSRunningApplication.runningApplications(withBundleIdentifier: seen.app).first { app.activate() }
        if seen.id.hasPrefix("build|") { openBuildReport(String(seen.id.dropFirst(6))) }
    }
    // No answer after the reminder: what waits is settled the safe way. An action isn't done, a question
    // is left unanswered (Claude is told), an offer is "not now".
    func settleWaitingCards(now: Date = Date()) {
        if let since = waitingSince { cardTaken("not answered in \(Model.minutes(now.timeIntervalSince(since))), after a reminder: cancelled") }
        settleAt = nil; nudges = 0; waitingSince = nil; wasAway = false; cardTold = false; cardBackTold = false; cardJudged = false; cardHeld = ""
        let what = approvals.count + questions.count
        for a in approvals { decide(a, allow: false) }
        for q in questions { answer(q, nil) }
        record(["event": "settled", "cards": what])
    }
    // A Claude Code session that merely finished needs no click: its card goes after 15 seconds.
    // One that waits for an answer stays.
    static let finishedCardFor = 15.0
    func notify(now: Date) {
        let gone = notices.filter { ($0.id.hasPrefix("companion|done") || $0.id.hasPrefix("plan|")) && now.timeIntervalSince(noticeShownAt[$0.id] ?? now) >= Self.finishedCardFor }.map(\.id)
        if !gone.isEmpty {
            notices.removeAll { gone.contains($0.id) }; gone.forEach { noticeShownAt[$0] = nil }
            if notices.isEmpty { releaseKeyboard?() }
        }
        // A card waits for the user's click. Whether and when to remind them is its looks' choice (remind=);
        // with no look to be had (the local engine, offline), once they are at the Mac and it
        // has waited a minute or they were away, as before. Two minutes after a reminder with still no answer, the card
        // is settled: an action is cancelled, an offer is "not now".
        if approvals.isEmpty && questions.isEmpty {
            if let since = waitingSince { cardTaken("answered after \(Model.minutes(now.timeIntervalSince(since)))\(nudges > 0 ? ", after a reminder" : "")") }
            waitingSince = nil; nudges = 0; wasAway = false; settleAt = nil; cardTold = false; cardBackTold = false; cardJudged = false; cardHeld = ""
        } else if let since = waitingSince {
            if !userPresent() { wasAway = true }
            // By the app itself when no look has judged it (none can be had, the day's allowance is spent, a look failed),
            // and past the longest wait (a border) when its looks never chose to.
            let byApp = !cardJudged ? wasAway || now.timeIntervalSince(since) >= Notices.nudgeAfter[0] : now.timeIntervalSince(since) >= Notices.cardLongest
            if nudges == 0 && userPresent() && byApp && !speaking { remindOfCard(now: now) }
            if let at = settleAt, now >= at, !speaking { settleWaitingCards(now: now) }
        } else { waitingSince = now }

        if preference("dueAlerts", true), let comingUp = agenda.comingUp, !checkingAgenda, now.timeIntervalSince(lastAgendaCheck) >= 20 {
            lastAgendaCheck = now; checkingAgenda = true; let choice = calendarChoice
            Task {
                let found = await comingUp(now.addingTimeInterval(-Notices.lateReminder), now.addingTimeInterval(Notices.meetingHorizon + 60))
                if choice == calendarChoice { take(found.meetings, found.reminders, now: now, lead: Notices.meetingLead) }
                checkingAgenda = false
            }
        }
        // What is new in the calendar, for its looks (Queue.swift): since the last read, kept across restarts.
        // Off with "tell me what's coming up" (dueAlerts), as the meetings themselves are.
        if preference("dueAlerts", true), let calendarAhead, !checkingCalendar, now.timeIntervalSince(lastCalendarCheck) >= Self.calendarEvery {
            lastCalendarCheck = now; checkingCalendar = true; let choice = calendarChoice
            let kept = UserDefaults.standard.double(forKey: "calendarRead"), since = kept > 0 ? Date(timeIntervalSince1970: kept) : now
            Task {
                if let found = await calendarAhead(now, now.addingTimeInterval(Self.calendarDays * 86_400)), choice == calendarChoice {
                    calendarFound(found, since: since, now: now)
                    UserDefaults.standard.set(now.timeIntervalSince1970, forKey: "calendarRead")
                }
                checkingCalendar = false
            }
        }
        // Announced only at a quiet moment.
        guard !presenting, !sharedHolds, !busy, !speaking, !ears.capturing, hiding == nil, chase == nil, leftAt == nil, approvals.isEmpty, questions.isEmpty else { return }
        if engine == "cloud", online, !screensAsleep, waitingNotices.isEmpty, notices.isEmpty,
           plan.pending, !holdingAlerts, urgentBorder(now: now) == nil, userPresent(),
           let card = plan.take(now) {
            pausePastime(now: now)
            notices.append(card); noticeShownAt[card.id] = now
            alert(card.title, ukrainian: Language.isUkrainian)
            return
        }
        // During focus reminders wait; meetings don't.
        // A session waiting for you gets through focus; one that merely finished waits for the break.
        // What the user asked to be told is urgent: with "Appear if urgent" on, a reminder gets through focus too,
        // and within quiet hours, a call or focus it shows under a "!", not spoken.
        // Keep collecting notices while paused. User-set alarms still ring.
        guard let first = waitingNotices.firstIndex(where: { (now >= shakeUntil || $0.id.hasPrefix("timer|")) && !($0.id.hasPrefix("build|") && (reportOpen || notices.contains { $0.id.hasPrefix("build|") })) && !(holdingAlerts && (($0.id.hasPrefix("reminder|") && !urgentAppears) || $0.id.hasPrefix("companion|done"))) }) else { return }
        var next = waitingNotices.remove(at: first).current(at: now)
        next.urgent = Self.askedFor.contains(where: next.id.hasPrefix) && urgentAppears && urgentBorder(now: now) != nil
        pausePastime(now: now)
        notices.append(next); noticeShownAt[next.id] = now
        if next.id.hasPrefix("reminder|") || next.id.hasPrefix("meeting|") {
            seenNotices[next.id] = now; seenNotices = seenNotices.filter { now.timeIntervalSince($0.value) < 2 * 86_400 }; saveSeen()
        }
        alert(next.spoken(titles: preference("sayTitles", true)), silent: next.urgent, ukrainian: next.alertLanguage(ukrainian: Language.isUkrainian))
        if next.id.hasPrefix("timer|") { ringing = (next.id, now.addingTimeInterval(Self.ringFor), now); actOut("timer", now: now) }
        // Its kind only, not its title: the app has said it aloud already.
        let what = next.id.hasPrefix("timer|") ? "A timer has ended" : next.id.hasPrefix("reminder|") ? "A reminder is due" : next.id.hasPrefix("meeting|") ? "A meeting starts soon" : ""
        if !what.isEmpty { notice("due", what + "; the app has already announced it.", now: now) }
    }
    func remindOfCard(now: Date) {
        guard now >= shakeUntil else { return }
        nudges = 1; settleAt = now.addingTimeInterval(Notices.settleAfter)
        if preference("nudges", true) { alert(Language.pick("I'm still waiting for your answer.", "Я все ще чекаю на вашу відповідь."), silent: urgent && silentTurn) }
    }
    func cardTaken(_ how: String) { cardWaits = Array((cardWaits + [how]).suffix(5)) }
    // What the user asked to be told, and a look's words it marked urgent: the cards that may be urgent. A
    // timer is not among them: it is an alarm the user set to ring, and rings as before (not in a call).
    static let askedFor = ["reminder|", "meeting|", "watch|", "look|"]
    func take(_ meetings: [Meeting], _ reminders: [DueReminder], now: Date, lead: Double) {
        // The meetings still ahead are kept for the looks, with the times they chose for those only.
        meetingsAhead = meetings.filter { $0.start > now }.sorted { $0.start < $1.start }
        let ahead = Set(meetingsAhead.map(Notices.noticeId))
        meetingLeads = meetingLeads.filter { ahead.contains($0.key) }; meetingsTold.formIntersection(ahead)
        // One left unsaid stays so past its start, when it would still be due (lateMeeting); a moved one has a new id.
        // Marked seen once shown, not when it starts waiting: one held (focus, a busy turn) is still told after a relaunch.
        let due = Notices.due(meetings: meetings, reminders: reminders, now: now, lead: lead, leads: meetingLeads, seen: Set(seenNotices.keys).union(waitingNotices.map(\.id)).union(meetingsUnsaid))
        waitingNotices += due
    }
    // The next meeting not yet said, within the hour. One its looks chose not to say gives way to another they have not
    // been asked about, so two at the same time are each their choice.
    func nextMeeting(now: Date) -> Meeting? {
        let said = Set(seenNotices.keys).union(waitingNotices.map(\.id)).union(notices.map(\.id))
        let near = meetingsAhead.filter { $0.start > now && $0.start.timeIntervalSince(now) <= Notices.meetingHorizon && !said.contains(Notices.noticeId($0)) }
        return near.first { !meetingsUnsaid.contains(Notices.noticeId($0)) } ?? near.first
    }
    static let meetingActsKept = 5
    func tookMeeting(said: Date, starts: Date, clicked: Date) {
        meetingActs = Array((meetingActs + [MeetingAct(before: max(0, Int((starts.timeIntervalSince(said) / 60).rounded())), clicked: max(0, Int(clicked.timeIntervalSince(said))))]).suffix(Self.meetingActsKept))
        if let meetingActsFile { Store.save(meetingActs, to: meetingActsFile) }
    }

    func loadUpdateContext(changelog: String = AppVersion.changelog, version: String = AppVersion.short) {
        releaseContext = nil
        let d = UserDefaults.standard, last = d.string(forKey: "lastVersion")
        d.set(version, forKey: "lastVersion")
        guard let last, AppVersion.isNewer(version, than: last) else { return }
        let points = AppVersion.news(changelog, after: last, upTo: version)
        guard !points.isEmpty else { return }
        releaseContext = "Buddy updated from \(last) to \(version). " + points.prefix(8).joined(separator: " ")
    }
}
