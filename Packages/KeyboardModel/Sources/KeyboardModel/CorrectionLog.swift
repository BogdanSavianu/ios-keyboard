import Foundation
import KeyboardCore

/// What autocorrect did, word by word, to learn from its mistakes. Off until it is turned on. Of all other words it knows only
/// how many there were.
public struct CorrectionLog: Codable, Sendable {
    public struct Entry: Codable, Hashable, Identifiable, Sendable {
        public var id = UUID()
        public var date: Date
        public var word: Outcome
        /// Which keys: how the phone was held.
        public var keys: String
    }

    public private(set) var started: Date
    public private(set) var entries: [Entry] = []
    public private(set) var words = 0
    public private(set) var corrected = 0
    public private(set) var takenBack = 0
    public private(set) var picked = 0

    static let capacity = 3000

    public init(started: Date = .now) { self.started = started }

    public mutating func add(_ outcomes: [Outcome], tally: TypingTally, keys: String, at date: Date = .now) {
        words += tally.words
        corrected += tally.corrected
        takenBack += tally.undone
        picked += tally.picked
        entries += outcomes.map { Entry(date: date, word: $0, keys: keys) }
        entries = entries.suffix(Self.capacity)
    }

    public mutating func delete(_ ids: Set<UUID>) { entries.removeAll { ids.contains($0.id) } }

    public var isEmpty: Bool { words == 0 && entries.isEmpty }
}
