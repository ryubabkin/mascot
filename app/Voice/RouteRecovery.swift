import Foundation

// Only the latest route notification can restart the existing stream.
@MainActor final class RouteRecovery {
    private var pending: Task<Void,Never>?
    func cancel() {
        pending?.cancel()
        pending = nil
    }
    func schedule(after delay: Double, perform: @escaping @MainActor () -> Void) {
        cancel()
        pending = Task { [weak self] in
            do { try await Task.sleep(for:.seconds(delay)) } catch { return }
            guard let self, !Task.isCancelled else { return }
            self.pending = nil
            perform()
        }
    }
}
