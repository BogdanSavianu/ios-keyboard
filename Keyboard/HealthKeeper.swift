import Foundation
import KeyboardCore
import KeyboardModel
import KeyboardViews
import os

/// Keeps `Health` for this process: how long the start took, and whether iOS ended a keyboard that was open.
final class HealthKeeper {
    static let shared = HealthKeeper()

    private let process = UUID().uuidString
    private let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
    private var isStarted = false
    private var clock = Health.Clock(process: HealthKeeper.begin)
    private var hasLooked = false
    /// Not written down yet.
    private var warnings = 0
    private var isCounting = false

    private func change(last: Bool = false, _ change: @escaping @Sendable (inout Health) -> Void) {
        Kept.later(last: last) { [build] in
            var health = Kept.health.copy() ?? .init(Health())
            health.value.use(build: build)
            change(&health.value)
            Kept.health.write(health)
        }
    }

    func starting() {
        guard !isStarted else { return }
        clock.waited(until: Self.now)
        mark()
        look()
    }

    /// It can be shown. iOS may never do that, and end it: that is no failed start.
    func ready() {
        guard !isStarted else { return }
        clock.worked(until: Self.now)
        change { [process] in $0.unmark(process: process) }
    }

    func appearing() {
        guard !isStarted else { return }
        clock.waited(until: Self.now)
        mark()
    }

    private func mark() { change { [process] in $0.mark(Health.Mark(process: process, isOpen: false)) } }

    /// - Parameter again: it was never closed, only the app was away.
    func opened(again: Bool = false, showsGlobe: Bool) {
        clock.worked(until: Self.now)
        let start = isStarted ? nil : Health.Start(
            seconds: clock.seconds, megabytes: Self.memory, megabytesLeft: Double(os_proc_available_memory()) / 1_048_576)
        isStarted = true
        change { [process, now = Self.used, alive = KeyboardView.alive] in
            if !again {
                $0.open()
                $0.opened(with: now, isNew: start != nil, keyboards: alive)
            }
            $0.showsGlobe = showsGlobe
            if let start { $0.started(start) }
            $0.mark(Health.Mark(process: process, isOpen: true))
        }
    }

    func left() { change(last: true) { [process] in $0.unmark(process: process) } }

    /// Reads the memory now, and writes it down later.
    func note(_ moment: Health.Moment) {
        let now = Self.used
        change(last: moment == .typed) { $0.note(now, at: moment) }
    }

    func drew(_ pictures: Int, late: Int, quick: Int, quickTime: Double, passed: Int) {
        guard pictures > 0 else { return }
        change(last: true) { $0.drew(pictures, late: late, quick: quick, quickTime: quickTime, passed: passed) }
    }

    func typed(_ tally: TypingTally, last: Bool) {
        guard tally.reread > 0 || tally.revisedUndone > 0 else { return }
        change(last: last) { $0.typed(tally) }
    }

    /// iOS can warn a hundred times a second. Writing that down each time would take memory too.
    func warned() {
        warnings += 1
        guard !isCounting else { return }
        isCounting = true
        Task {
            // The first at once: iOS may end us within the second.
            while warnings > 0 {
                change { [warnings] in $0.warned(warnings) }
                warnings = 0
                try? await Task.sleep(for: .seconds(1))
            }
            isCounting = false
        }
    }

    nonisolated static func haptics(_ problem: String?) {
        Kept.later {
            var health = Kept.health.copy() ?? .init(Health())
            guard health.value.hapticsProblem != problem else { return }
            health.value.hapticsProblem = problem
            Kept.health.write(health)
        }
    }

    /// Another keyboard of ours may only be slow to leave, so what is found now counts if it is still there later.
    private func look() {
        guard !hasLooked else { return }
        hasLooked = true
        Task { [process] in
            let found = (Kept.health.read()?.marks ?? []).filter { $0.process != process }
            guard !found.isEmpty, (try? await Task.sleep(for: .seconds(5))) != nil else { return }
            change { $0.settle(found) }
        }
    }

    private static var now: Double { Date.now.timeIntervalSince1970 }

    /// When iOS started this process: also what happens before any code of ours runs.
    private static var begin: Double {
        var info = kinfo_proc()
        var size = MemoryLayout<kinfo_proc>.stride
        var name = [CTL_KERN, KERN_PROC, KERN_PROC_PID, getpid()]
        guard sysctl(&name, 4, &info, &size, nil, 0) == 0 else { return now }
        let start = info.kp_proc.p_starttime
        return Double(start.tv_sec) + Double(start.tv_usec) / 1_000_000
    }

    static var memory: Double { used.megabytes }

    static var used: Health.Memory {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        _ = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), $0, &count)
            }
        }
        return Health.Memory(
            megabytes: Double(info.phys_footprint) / 1_048_576,
            graphics: Double(info.ledger_tag_graphics_footprint + info.ledger_tag_graphics_footprint_compressed) / 1_048_576)
    }
}
