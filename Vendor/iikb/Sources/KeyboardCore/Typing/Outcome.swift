/// Ours: a word that was changed, by the keyboard or by hand, as the correction log keeps it.
public struct Outcome: Codable, Hashable, Sendable {
    public enum Kind: String, Codable, Sendable {
        /// Changed when it ended, or once the next word was known.
        case corrected, revised
        /// Delete brought back what was typed.
        case takenBack
        case picked
        /// Deleted and typed again, differently.
        case byHand
    }

    public var kind: Kind
    public var typed: String
    public var became: String
    /// What the keyboard had made of it, when another word was picked in its place later.
    public var instead: String?
    /// The one word before it.
    public var before: String?
    public var taps: [Tap]

    public init(_ kind: Kind, typed: String, became: String, instead: String? = nil, before: String?, taps: [Tap] = []) {
        self.kind = kind
        self.typed = typed
        self.became = became
        self.instead = instead
        self.before = before
        self.taps = taps
    }
}

extension TypingEngine {
    /// Nothing from a private field, and nothing at all unless it was asked for.
    mutating func note(_ kind: Outcome.Kind, typed: String, became: String, instead: String? = nil, before: String?, taps: [Tap] = []) {
        guard keepsOutcomes, !traits.isPrivate, typed != became, TypingMemory.mayKeep(typed), TypingMemory.mayKeep(became), instead.map(TypingMemory.mayKeep) != false else { return }
        outcomes.append(
            Outcome(
                kind, typed: typed, became: became, instead: instead, before: before.flatMap { TypingMemory.mayKeep($0) ? $0 : nil }, taps: taps))
    }

    /// What was changed since the last time this was asked.
    public mutating func takeOutcomes() -> [Outcome] {
        defer { outcomes = [] }
        return outcomes
    }
}
