import Foundation
import Darwin

@MainActor extension SelfTests {
    // Exercise the real idle heartbeat without connecting the user's services.
    // CPU and interrupt wakeups vary with the host. Only behavior gates the test.
    static func idleCost(_ args: [String]) {
        guard args.count == 2, args[1] == "--selftest-idle-cost" else { return }
        UserDefaults.standard.setVolatileDomain(["wake": false, "speak": false, "judge": false, "selectedText": false, "screenshotOffers": false], forName: UserDefaults.argumentDomain)
        let model = Model()
        var ticks = 0, requests = 0
        model.screenShared = { ticks += 1; return false }
        model.userPresent = { false }
        model.boardCapability.ready = { false }
        model.testDeliver = { _ in requests += 1 }
        model.testSend = { message in
            if let kind = message["type"] as? String, ["user", "around", "write_scene", "look", "event"].contains(kind) { requests += 1 }
        }
        func usage() -> rusage_info_v2 {
            var stats = rusage_info_v2()
            let result = withUnsafeMutablePointer(to: &stats) {
                proc_pid_rusage(getpid(), RUSAGE_INFO_V2, UnsafeMutableRawPointer($0).assumingMemoryBound(to: rusage_info_t?.self))
            }
            if result != 0 { print("FAIL resource counters unavailable"); exit(1) }
            return stats
        }
        model.warmUp()
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(1))
            let first = usage(), began = Date(), cpu = clock(), startTicks = ticks
            try? await Task.sleep(for: .seconds(5))
            let last = usage(), seconds = Date().timeIntervalSince(began)
            let percent = Double(clock() - cpu) * 100 / Double(CLOCKS_PER_SEC) / seconds
            let count = ticks - startTicks
            print("idle seconds", seconds, "ticks", count, "cpu_percent", percent,
                  "resident_bytes", last.ri_resident_size, "footprint_bytes", last.ri_phys_footprint,
                  "interrupt_wakeups", last.ri_interrupt_wkups - first.ri_interrupt_wkups, "model_requests", requests)
            exit(count > 0 && Double(count) <= seconds * 4 + 2 && requests == 0 ? 0 : 1)
        }
        RunLoop.main.run()
    }
}
