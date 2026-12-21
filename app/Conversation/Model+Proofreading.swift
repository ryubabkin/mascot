import AppKit

extension Model {
    func proofread(_ source: String) {
        guard !busy, !presenting, !sharedHolds else { return }
        let count = clipboardCount(), selected = clipSelected, mine = turn
        let review = Proofreading.review(source)
        let alert = NSAlert()
        alert.window.sharingType = .none
        alert.messageText = Language.pick("Review local suggestions", "Перевірте локальні пропозиції")
        alert.informativeText = (review.edits.isEmpty ? ["No spelling changes suggested."] : ["Choose individual changes. Check names and technical terms."]) .joined() + "\n" + review.hints.joined(separator: "\n")
        let buttons = review.edits.map { NSButton(checkboxWithTitle: "\($0.original) → \($0.suggestion)", target: nil, action: nil) }
        let rows = NSStackView(views: buttons)
        rows.orientation = .vertical; rows.alignment = .leading
        rows.frame.size = rows.fittingSize
        if !buttons.isEmpty { alert.accessoryView = rows }
        alert.addButton(withTitle: Language.pick("Close", "Закрити"))
        let canReplace = selected && replaceTarget?.text == source && replaceTarget?.uniformFormatting == true
        if !buttons.isEmpty {
            alert.addButton(withTitle: canReplace ? Language.pick("Replace selected text", "Замінити виділене") : Language.pick("Copy corrected text", "Копіювати виправлений текст"))
        }
        guard alert.runModal() == .alertSecondButtonReturn, !presenting, !sharedHolds, !busy, turn == mine, clip == source else { return }
        let changed = review.applying(Set(buttons.indices.filter { buttons[$0].state == .on }))
        guard changed != source else { return }
        if canReplace {
            guard replaceTarget?.text == source, replaceTarget?.uniformFormatting == true else { return }
            if replaceSelection(with: changed).ok { clip = nil; text = changed }
        } else if count == clipboardCount() {
            writeClipboard(changed); copied = true; clip = nil; text = changed
        } else { replaceNote = "The clipboard changed. Nothing copied." }
    }
}

extension Selection.Target {
    @MainActor var uniformFormatting: Bool {
        guard let location else { return false }
        var span = CFRange(location: location, length: text.utf16.count)
        guard let range = AXValueCreate(.cfRange, &span),
              let attributed = field.parameterized(kAXAttributedStringForRangeParameterizedAttribute as CFString, range) as? NSAttributedString,
              attributed.string == text, attributed.length > 0 else { return false }
        var effective = NSRange()
        _ = attributed.attributes(at: 0, effectiveRange: &effective)
        return effective.length == attributed.length
    }
}
