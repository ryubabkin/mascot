// Tools with a window of their own, opened from Settings → Features, by asking (open_tool, bridge/mac-tools.mjs) or by dropping a PDF or a clip on
// the mascot: slides, captions for a clip on this Mac, and the time in apps. They were in Settings until 1.7.1.
import SwiftUI
import UniformTypeIdentifiers

enum ToolWindow: String, CaseIterable {
    case slides, captions, time
    var title: String {
        switch self {
        case .slides: Language.pick("Presentation", "Презентація")
        case .captions: Language.pick("Captions on this Mac", "Субтитри на цьому Mac")
        case .time: Language.pick("Time in apps", "Час у програмах")
        }
    }
    var about: String {
        switch self {
        case .slides: Language.pick("Show and rehearse a PDF, with a timer.", "Показ і репетиція PDF, з таймером.")
        case .captions: Language.pick("Play a clip with captions made on this Mac.", "Відтворення запису із субтитрами, створеними на цьому Mac.")
        case .time: Language.pick("How long each app was in front. Off until you turn it on there.", "Скільки часу ви були в кожній програмі. Вимкнено, доки не ввімкнете там.")
        }
    }
    // What a dropped file can be opened in, beside asking about it.
    static func opens(_ path: String) -> Self? {
        guard let type = UTType(filenameExtension: (path as NSString).pathExtension.lowercased()) else { return nil }
        return type.conforms(to: .pdf) ? .slides : ClipCaptions.reads(path) ? .captions : nil
    }
    var offer: String {
        switch self {
        case .slides: Language.pick("Show as slides", "Показати як слайди")
        case .captions: Language.pick("Play with captions", "Відтворити із субтитрами")
        case .time: title
        }
    }
}

@MainActor final class ToolWindows: NSObject, NSWindowDelegate {
    private(set) var open: [ToolWindow: NSWindow] = [:]

    // False while the screen is shared: it would be seen.
    @discardableResult func show(_ tool: ToolWindow, _ model: Model, file: URL? = nil) -> Bool {
        guard !model.presenting, !model.sharedHolds else { return false }
        SettingsWindow.ensureMenu()
        if file != nil { open[tool]?.close() }      // made again for the file given
        if open[tool] == nil {
            let w = NSWindow(contentRect: .zero, styleMask: [.titled, .closable, .resizable], backing: .buffered, defer: false)
            w.title = tool.title
            w.isReleasedWhenClosed = false
            let host = NSHostingController(rootView: ToolView(tool: tool, file: file, model: model))
            host.sizingOptions = []
            w.contentViewController = host
            w.contentMinSize = NSSize(width: 420, height: 260)
            w.setContentSize(tool == .time ? NSSize(width: 480, height: 520) : tool == .captions ? NSSize(width: 520, height: 420) : NSSize(width: 480, height: 300))
            w.delegate = self
            w.center()
            open[tool] = w
        }
        NSApp.activate(ignoringOtherApps: true)
        open[tool]?.makeKeyAndOrderFront(nil)
        return true
    }
    // Closed, its view goes too: a clip stops playing, and the next opening starts clean.
    func windowWillClose(_ note: Notification) {
        guard let w = note.object as? NSWindow, let tool = open.first(where: { $0.value === w })?.key else { return }
        open[tool] = nil
        w.contentViewController = nil
    }
}

private struct ToolView: View {
    let tool: ToolWindow, file: URL?
    @ObservedObject var model: Model
    var body: some View {
        SwiftUI.Form {
            if model.presenting || model.sharedHolds {
                Text(Language.pick("Hidden while the screen is shared.", "Приховано під час показу екрана."))
            } else {
                switch tool {
                case .slides: SlideSettings(model: model, file: file)
                case .captions: CaptionSettings(model: model, file: file)
                case .time: TimeSettings(model: model)
                }
            }
        }
        .formStyle(.grouped)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

extension NSOpenPanel {
    // One folder, or one file of these kinds, chosen by the user; nil when they change their mind.
    static func folder(prompt: String? = nil) -> URL? {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true; panel.canChooseFiles = false; panel.canCreateDirectories = true
        if let prompt { panel.prompt = prompt }
        return panel.runModal() == .OK ? panel.url : nil
    }
    static func file(_ kinds: [UTType]) -> URL? {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = kinds
        return panel.runModal() == .OK ? panel.url : nil
    }
}
