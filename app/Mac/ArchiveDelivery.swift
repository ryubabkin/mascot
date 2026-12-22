import AppKit

extension Model {
    // The icon follows the same hand anchor as stickers. A cancelled walk never calls drop.
    func carryFile(_ move: ArchiveMove, drop: @escaping () -> Void) async -> Bool {
        guard let walker = archiveWalker, let screen = NSScreen.main else { return false }
        let area = screen.visibleFrame
        let start = NSPoint(x: area.midX - 145, y: area.midY)
        let end = NSPoint(x: area.midX + 145, y: area.midY)
        func icon(_ image: NSImage, _ at: NSPoint) -> NSPanel {
            let frame = NSRect(x: at.x + 14, y: at.y + 30, width: 40, height: 40)
            let panel = NSPanel(contentRect: frame, styleMask: [.borderless, .nonactivatingPanel], backing: .buffered, defer: false)
            panel.backgroundColor = .clear
            panel.isOpaque = false
            panel.ignoresMouseEvents = true
            panel.level = .floating
            panel.contentView = NSImageView(image: image)
            panel.orderFrontRegardless()
            return panel
        }
        let file = icon(NSWorkspace.shared.icon(forFile: move.source), start)
        let folder = icon(NSWorkspace.shared.icon(forFile: (move.destination as NSString).deletingLastPathComponent), end)
        defer { file.orderOut(nil); folder.orderOut(nil) }
        return await withCheckedContinuation { continuation in
            var picked = false, delivered = false
            let pick = Errands.Act(at: start, scene: "", seconds: 0, arrived: { picked = true }, linger: 0.12)
            let carry = Errands.Act(at: end, scene: "", seconds: 0, carrying: { point, dir in
                guard picked else { return }
                let hand = StickerCarry.held(at: point, facing: dir)
                file.setFrameOrigin(NSPoint(x: hand.midX - 20, y: hand.minY))
            }, arrived: {
                guard picked, !delivered else { return }
                delivered = true
                drop()
            })
            walker.go([pick, carry], asked: true, change: true) { continuation.resume(returning: delivered) }
        }
    }

    // A card like any other approval: nothing else waits for it, Stop included, and it goes with its request.
    func confirmArchive(_ title: String, _ detail: String, valid: () -> Bool) async -> Bool {
        Self.archiveCard -= 1
        let id = Self.archiveCard
        var decided: Bool?
        approvals.append(Approval(id: id, tool: title, detail: detail, sessionRule: "", subagent: false, unsandboxed: false,
                                  localDecision: { decided = $0 }))
        while decided == nil, valid(), approvals.contains(where: { $0.id == id }) { try? await Task.sleep(for: .milliseconds(100)) }
        approvals.removeAll { $0.id == id }
        return decided == true && valid()
    }

    func organizeArchive(_ proposals: [[String: String]], undo: Bool, scope: ArchiveScope,
                         valid: @escaping () -> Bool) async throws -> String {
        let access = ArchiveAccess.shared
        guard !access.moving else { throw ArchiveError("Another preview is active.") }
        access.moving = true
        defer { access.moving = false }
        let plans: [ArchiveMove]
        if undo {
            plans = access.undo.reversed()
        } else {
            guard (1...8).contains(proposals.count) else { throw ArchiveError("Preview one to eight documents.") }
            plans = try await Task.detached {
                try proposals.map { item in
                    try ArchiveMove(item["source"] ?? "", to: item["destination"] ?? "", reason: item["reason"] ?? "", scope: scope)
                }
            }.value
        }
        guard !plans.isEmpty, valid() else { throw ArchiveError("No current changes to preview.") }
        guard Set(plans.map { $0.destination.lowercased() }).count == plans.count,
              Set(plans.map { $0.source.lowercased() }).count == plans.count,
              Set(plans.map { $0.grant.path }).count == 1 else { throw ArchiveError("Conflicting paths or multiple folders. Nothing moved.") }
        var changes = [ArchiveMove](), lines = [String]()
        for plan in plans {
            do {
                try plan.validate(scope)
                changes.append(plan)
                lines.append("\(plan.source)\n→ \(plan.destination)\n\(plan.reason)")
            } catch { lines.append("Skipped · \(plan.source) · conflict or changed") }
        }
        guard !changes.isEmpty else { throw ArchiveError("All files changed, inaccessible or in conflict. Nothing moved.") }
        let title = undo ? Language.pick("Undo \(changes.count) moves?", "Скасувати переміщення (\(changes.count))?")
            : Language.pick("Move \(changes.count) documents?", "Перемістити документи (\(changes.count))?")
        let detail = lines.joined(separator: "\n\n") + "\n\n" + Language.pick("Nothing is overwritten. You can ask to undo until \(Persona.name) quits.", "Нічого не буде перезаписано. Скасувати можна, доки \(Persona.nameUk) працює.")
        guard await confirmArchive(title, detail, valid: valid) else { return "Cancelled. Nothing moved." }
        var receipts = [String]()
        for plan in changes {
            guard valid() else { break }
            var completed = false
            let first = receipts.isEmpty
            let reached = await carryFile(plan) {
                guard valid() else { return }
                do {
                    let reverse = try plan.apply(scope)
                    if undo { access.undo.removeAll { $0.source == plan.source } }
                    else {
                        if first { access.undo.removeAll() }
                        access.undo.append(reverse)
                    }
                    completed = true
                } catch { return }
            }
            guard reached && completed else { break }
            receipts.append(plan.destination)
        }
        return "Moved \(receipts.count) of \(plans.count). Remaining files untouched.\n" + receipts.joined(separator: "\n")
    }
}
