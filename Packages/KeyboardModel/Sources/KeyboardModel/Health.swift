import Foundation
import KeyboardCore

/// How the keyboard itself is doing: how fast it opens, and whether iOS closed it while it was open. Numbers and times only.
public struct Health: Codable, Hashable, Sendable {
    public struct Start: Codable, Hashable, Sendable {
        public var date: Date
        /// From the moment iOS started the keyboard to its first picture, without the time it was ready and nobody asked for it.
        public var seconds: Double
        public var megabytes: Double
        /// What iOS still allowed it.
        public var megabytesLeft: Double

        public init(date: Date = .now, seconds: Double, megabytes: Double, megabytesLeft: Double) {
            (self.date, self.seconds, self.megabytes, self.megabytesLeft) = (date, seconds, megabytes, megabytesLeft)
        }
    }

    /// How long a start took. iOS may get a keyboard ready minutes before anybody wants to type, as after an install: that wait doesn't count.
    /// What our own code takes always does, however long.
    public struct Clock: Sendable {
        public private(set) var seconds = 0.0
        private var last: Double
        /// Nobody waits this long for iOS.
        private static let idle = 5.0

        public init(process begin: Double) { last = begin }

        public mutating func worked(until now: Double) {
            seconds += max(now - last, 0)
            last = now
        }

        /// It was iOS's turn.
        public mutating func waited(until now: Double) {
            if now - last > Self.idle { last = now }
            worked(until: now)
        }
    }

    /// The keyboard is starting or open. Taken away when it leaves, so one that stays belongs to a keyboard that iOS ended.
    public struct Mark: Codable, Hashable, Sendable {
        public var process: String
        public var date: Date
        public var isOpen: Bool

        public init(process: String, date: Date = .now, isOpen: Bool) {
            (self.process, self.date, self.isOpen) = (process, date, isOpen)
        }
    }

    /// The moments at which the memory is read, in their order.
    public enum Moment: String, CaseIterable, Sendable {
        /// Before any of our own work: what iOS gives every keyboard.
        case begun
        case shown, words, typed

        public var title: String {
            switch self {
            case .begun: "Before our keys"
            case .shown: "Keys shown"
            case .words: "Words loaded"
            case .typed: "After typing"
            }
        }
    }

    public struct Memory: Codable, Hashable, Sendable {
        public var megabytes: Double
        /// The part that iOS counts as graphics. The simulator counts none.
        public var graphics: Double
        /// What it is used for, in megabytes, by the names in `Health.kind(_:)`.
        public var kinds: [String: Double]?

        public init(megabytes: Double, graphics: Double, kinds: [String: Double]? = nil) {
            (self.megabytes, self.graphics, self.kinds) = (megabytes, graphics, kinds)
        }

        /// The largest kinds here, with how much each had before.
        public func growth(since before: Memory, most: Int = 5) -> [(kind: String, from: Double, to: Double)] {
            let old = before.kinds ?? [:]
            return (kinds ?? [:]).map { ($0.key, old[$0.key] ?? 0, $0.value) }.sorted { ($0.2 - $0.1, $0.0) > ($1.2 - $1.1, $1.0) }
                .prefix(most).filter { $0.2 - $0.1 >= 1 }
        }
    }

    /// What can be open besides the keys.
    public enum Part: String, Codable, CaseIterable, Sendable {
        case light, emoji, clipboard, calculator, volume
    }

    /// iOS warned that memory is short. It writes nothing down when it ends a keyboard for that, so this is ours to do.
    public struct Shortage: Codable, Hashable, Sendable {
        public var process: String
        public var date: Date
        /// At the first warning, and the most since.
        public var first, most: Memory
        /// What iOS still allowed, in megabytes, at the most.
        public var left: Double
        public var warnings: Int
        public var open: Set<Part>
        /// Keyboards that iOS kept, and those of them that had their pictures.
        public var keyboards, awake: Int
        /// How often something for the light to be drawn on was made.
        public var lights: Int

        public init(
            process: String, date: Date = .now, now: Memory, left: Double, warnings: Int, open: Set<Part>, keyboards: Int, awake: Int, lights: Int = 0
        ) {
            self.lights = lights
            (self.process, self.date, first, most, self.left, self.warnings) = (process, date, now, now, left, warnings)
            (self.open, self.keyboards, self.awake) = (open, keyboards, awake)
        }

        fileprivate mutating func add(_ next: Shortage) {
            warnings += next.warnings
            guard next.most.megabytes > most.megabytes else { return }
            (date, most, left, open, keyboards, awake, lights) = (next.date, next.most, next.left, next.open, next.keyboards, next.awake, next.lights)
        }
    }

    /// The worst one. The phone itself can be short of memory while the keyboard has little: that says nothing about us.
    public private(set) var shortage: Shortage?

    public mutating func ranShort(_ now: Shortage) {
        memoryWarnings += now.warnings
        if shortage?.process == now.process {
            shortage?.add(now)
        } else if now.most.megabytes >= shortage?.most.megabytes ?? 0 {
            shortage = now
        }
    }

    /// - Parameter process: whose note it is. The worst one may be another's.
    public mutating func explainShortage(of process: String, _ kinds: [String: Double]) {
        guard shortage?.process == process, shortage?.most.kinds == nil else { return }
        shortage?.most.kinds = kinds
    }

    /// What iOS counts and lists nowhere.
    public static let unlisted = "Not listed"

    /// iOS marks each piece of memory with a number for what it is used for (`VM_MEMORY_…`).
    public static func kind(_ tag: UInt32) -> String {
        switch tag {
        case 1, 2, 6, 7, 10...13: "Small pieces"
        case 3, 4, 8, 9: "Large pieces"
        case 21, 100: "Metal"
        case 30: "Threads"
        case 33, 34, 60, 61, 73, 82, 83: "Code"
        case 42, 52, 54...58, 70: "Pictures"
        case 51: "Layers"
        case 88: "Surfaces"
        case 90, 94: "Sound"
        case 109: "Neural engine"
        case 0: "Unnamed"
        default: "Kind \(tag)"
        }
    }

    /// The memory of one keyboard each time it came up. iOS keeps it running between fields, so what isn't let go adds up.
    public struct Openings: Codable, Hashable, Sendable {
        public var count = 1
        public var first, last: Memory
        /// How many keyboards iOS kept at the last: one for each app somebody typed in.
        public var keyboards = 1
    }

    /// Pictures of the light that were drawn, and those that came late.
    public struct Light: Codable, Hashable, Sendable {
        public var pictures = 0
        public var late = 0
        /// Those within a second of a press, when the light moves fast, and the seconds they took.
        public var quick: Int?
        public var quickTime: Double?

        /// How many pictures a second the screen gave the light while it moved fast.
        public var rate: Double? { quickTime.flatMap { $0 > 0 ? Double(quick ?? 0) / $0 : nil } }
    }

    /// What the sentence model did when it read words again with the one that follows. Counts only, never a word.
    public struct Rereading: Codable, Hashable, Sendable {
        public var words = 0
        public var changed = 0
        public var takenBack = 0
        public var seconds = 0.0
        public var slow = 0
        /// Answered before the space was pressed.
        public var ahead: Int?

        /// The time for one word.
        public var usual: Double { words > 0 ? seconds / Double(words) : 0 }
    }

    // These came later. They are optional, so that what was saved before can still be read.
    private var memory: [String: Memory]?
    private var light: [String: Light]?
    public private(set) var rereading: Rereading?
    /// Of the keyboard that runs now, and of the one before it.
    public private(set) var openings: Openings?
    public private(set) var openingsBefore: Openings?

    /// - Parameter isNew: iOS has just started this keyboard.
    public mutating func opened(with now: Memory, isNew: Bool, keyboards: Int = 1) {
        if isNew || openings == nil {
            (openingsBefore, openings) = (openings, Openings(first: now, last: now, keyboards: keyboards))
        } else {
            openings?.count += 1
            openings?.last = now
            openings?.keyboards = keyboards
        }
    }

    public mutating func typed(_ tally: TypingTally) {
        guard tally.reread > 0 || tally.revisedUndone > 0 else { return }
        var sum = rereading ?? Rereading()
        sum.words += tally.reread
        sum.changed += tally.revised
        sum.takenBack += tally.revisedUndone
        sum.seconds += Double(tally.rereadTime) / 1_000_000
        sum.slow += tally.rereadSlowly
        sum.ahead = (sum.ahead ?? 0) + tally.rereadAhead
        rereading = sum
    }

    public func memory(at moment: Moment) -> Memory? { memory?[moment.rawValue] }

    public mutating func note(_ now: Memory, at moment: Moment) { memory = (memory ?? [:]).merging([moment.rawValue: now]) { $1 } }

    /// - Parameter passed: how many pictures the screen and we pass to each other.
    public func light(passed: Int) -> Light? { light?[String(passed)] }

    public mutating func drew(_ pictures: Int, late: Int, quick: Int = 0, quickTime: Double = 0, passed: Int) {
        guard pictures > 0 else { return }
        var sum = light(passed: passed) ?? Light()
        sum.pictures += pictures
        sum.late += late
        (sum.quick, sum.quickTime) = ((sum.quick ?? 0) + quick, (sum.quickTime ?? 0) + quickTime)
        light = (light ?? [:]).merging([String(passed): sum]) { $1 }
    }

    /// The keyboard these numbers are about.
    public private(set) var build: String?

    /// A new one starts from nothing: numbers of two mixed say nothing about either.
    public mutating func use(build: String) {
        guard build != self.build else { return }
        self = Health()
        self.build = build
    }

    public private(set) var opened = 0
    public private(set) var starts: [Start] = []
    /// It was starting, or open, and came to an end.
    public private(set) var failedToStart: [Date] = []
    public private(set) var ended: [Date] = []
    public private(set) var memoryWarnings = 0
    public private(set) var marks: [Mark] = []

    /// Why no haptics were felt the last time, nil when they were. A few words of ours and iOS's number.
    public var hapticsProblem: String?

    /// Whether iOS wanted a globe key of ours: with it the keys beside it are elsewhere.
    public var showsGlobe: Bool?

    static let capacity = 50

    public init() {}

    public mutating func open() { opened += 1 }

    public mutating func started(_ start: Start) { starts = (starts + [start]).suffix(Self.capacity) }

    public mutating func mark(_ mark: Mark) {
        marks.removeAll { $0.process == mark.process }
        marks.append(mark)
    }

    public mutating func unmark(process: String) { marks.removeAll { $0.process == process } }

    /// - Parameter found: the marks of other processes when this one started. Those still there a while later were left behind.
    public mutating func settle(_ found: [Mark]) {
        for mark in found where marks.contains(mark) {
            unmark(process: mark.process)
            if mark.isOpen {
                ended = (ended + [mark.date]).suffix(Self.capacity)
            } else {
                failedToStart = (failedToStart + [mark.date]).suffix(Self.capacity)
            }
        }
    }

    /// The middle one, and the slowest of the last fifty.
    public var usualStart: Double? { starts.isEmpty ? nil : starts.map(\.seconds).sorted()[starts.count / 2] }
    public var slowestStart: Double? { starts.map(\.seconds).max() }
}
