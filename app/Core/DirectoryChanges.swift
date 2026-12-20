import Foundation

// Hooks publish by renaming files. Coalesce notifications until the next
// companion poll. Reopen a replaced directory and reconcile missed events.
@MainActor final class DirectoryChanges {
    private let folder: URL
    private var watch: DispatchSourceFileSystemObject?
    private var dirty = true
    private var checked = Date.distantPast

    init(_ folder: URL) {
        self.folder = folder
        observe()
    }
    private func observe() {
        let fd = open(folder.path, O_EVTONLY)
        guard fd >= 0 else { return }
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor:fd,eventMask:[.write,.rename,.delete,.revoke],queue:.main)
        source.setCancelHandler { close(fd) }
        source.setEventHandler { [weak self] in
            guard let self, let active = self.watch else { return }
            self.dirty = true
            if !active.data.intersection([.rename,.delete,.revoke]).isEmpty {
                active.cancel(); self.watch = nil
            }
        }
        watch = source; source.resume()
    }
    func changed(now: Date = Date()) -> Bool {
        if watch == nil { observe(); dirty = true }
        guard dirty || now.timeIntervalSince(checked) >= 60 else { return false }
        checked = now; dirty = false
        return true
    }
    deinit { watch?.cancel() }
}
