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
    private var heard = -Double.infinity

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
                var now = now
                now.kinds = Self.kinds()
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
        // The keyboards of all apps hear of the same warning.
        let now = ProcessInfo.processInfo.systemUptime
        defer { heard = now }
        if now - heard > 0.002 { warnings += 1 }
        guard !isCounting else { return }
        isCounting = true
        // The first at once: iOS may end us within the second. And before anything is let go.
        noteShortage()
        Task {
            while (try? await Task.sleep(for: .seconds(1))) != nil, warnings > 0 { noteShortage() }
            isCounting = false
        }
    }

    private func noteShortage() {
        let shortage = Health.Shortage(
            process: process, now: Self.used, left: Double(os_proc_available_memory()) / 1_048_576, warnings: warnings, open: KeyboardView.openNow,
            keyboards: KeyboardView.alive, awake: KeyboardView.awake, lights: KeyboardView.lightsMade)
        warnings = 0
        change(last: true) { $0.ranShort(shortage) }
        // What it was used for takes longer to find out, so it is written after the rest.
        change { $0.explainShortage(of: shortage.process, Self.kinds()) }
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

    /// What the memory is used for, in megabytes: iOS lists every piece. Not on the main thread. Pictures that only the graphics chip sees are in no
    /// list, but they count: they are what is missing from the sum.
    nonisolated static func kinds() -> [String: Double] {
        var (address, depth) = (vm_address_t(0), natural_t(0))
        var kinds: [String: Double] = [:]
        while true {
            var (size, info) = (vm_size_t(0), vm_region_submap_info_64())
            var count = mach_msg_type_number_t(MemoryLayout<vm_region_submap_info_64>.size / MemoryLayout<natural_t>.size)
            let result = withUnsafeMutablePointer(to: &info) {
                $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { vm_region_recurse_64(mach_task_self_, &address, &size, &depth, $0, &count) }
            }
            guard result == KERN_SUCCESS else { break }
            if info.is_submap != 0 {
                depth += 1
                continue
            }
            // What the graphics chip shares with us is never marked as changed.
            let isShared = [21, 88, 100].contains(info.user_tag)
            let mine = info.pages_dirtied - min(info.pages_reusable, info.pages_dirtied)
            let pages = (isShared ? info.pages_resident : mine) + info.pages_swapped_out
            if pages > 0 { kinds[Health.kind(info.user_tag), default: 0] += Double(pages) * Double(getpagesize()) / 1_048_576 }
            address += size
        }
        kinds[Health.unlisted] = used.megabytes - kinds.values.reduce(0, +)
        return kinds.filter { $0.value >= 0.5 }.mapValues { ($0 * 10).rounded() / 10 }
    }

    nonisolated static var used: Health.Memory {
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
