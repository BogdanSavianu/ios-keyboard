#if DEBUG || MEASURE
    import Foundation
    import os

    /// How long a touch takes us and how much memory we use, written to the log in builds made for measuring. Numbers only.
    final class Speed {
        private let log = Logger(subsystem: "dev.savianu.keyboard", category: "speed")
        private var times: [Double] = []

        /// - Returns: whether this was the time to say how it goes.
        func note(_ seconds: Double) -> Bool {
            times.append(seconds * 1000)
            if seconds > 0.008 { say("touch \(times.count) slow:", seconds) }
            guard times.count % 50 == 0 else { return false }
            let sorted = times.sorted()
            func share(_ value: Double) -> Double { sorted[min(Int(Double(sorted.count) * value), sorted.count - 1)] }
            let text = String(
                format: "SPEED touches %d, half %.2f ms, 95 %% %.2f ms, most %.2f ms, memory %.1f MB", times.count, share(0.5),
                share(0.95), sorted.last ?? 0, Self.memory)
            say(text)
            return true
        }

        func say(_ text: String) { log.notice("\(text, privacy: .public)") }

        func say(_ what: String, _ seconds: Double) {
            log.notice("SPEED \(what, privacy: .public) \(seconds * 1000, format: .fixed(precision: 1), privacy: .public) ms, memory \(Self.memory, format: .fixed(precision: 1), privacy: .public) MB")
        }

        static var memory: Double { HealthKeeper.memory }
    }
#endif
