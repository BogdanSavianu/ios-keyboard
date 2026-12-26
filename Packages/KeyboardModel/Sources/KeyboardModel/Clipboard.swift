import Foundation
import KeyboardCore

/// What somebody chose about the clipboard history.
public struct ClipboardChoice: Codable, Hashable, Sendable {
    public enum Keeping: String, Codable, CaseIterable, Sendable {
        case hour, day, week

        public var title: String {
            switch self {
            case .hour: "An hour"
            case .day: "A day"
            case .week: "A week"
            }
        }

        var seconds: Double {
            switch self {
            case .hour: 3600
            case .day: 86400
            case .week: 7 * 86400
            }
        }
    }

    public var isOn = false
    public var keeping = Keeping.day
    public var skipsSecrets = true
    /// Goes up each time everything is deleted in the app.
    public var clears = 0

    public init() {}

    public init(from decoder: any Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        let standard = ClipboardChoice()
        isOn = (try? values.decodeIfPresent(Bool.self, forKey: .isOn)) ?? standard.isOn
        keeping = (try? values.decodeIfPresent(Keeping.self, forKey: .keeping)) ?? standard.keeping
        skipsSecrets = (try? values.decodeIfPresent(Bool.self, forKey: .skipsSecrets)) ?? standard.skipsSecrets
        clears = (try? values.decodeIfPresent(Int.self, forKey: .clears)) ?? standard.clears
    }
}

/// The texts that were copied, kept on the phone until their time is over. Off until it is switched on.
public struct Clipboard: Codable, Sendable, Equatable {
    public private(set) var history = ClipboardHistory()
    /// The last change of the phone's clipboard that was looked at.
    public var seen: Int?
    /// Whether iOS let the last one be read without asking the person first. It doesn't say, so this is told by the time it took.
    public var isAllowed = false

    static let capacity = 200
    static let textLength = 5_000
    /// All of them together, so that the file is read in no time when the keyboard opens.
    static let allLength = 100_000

    public init() {}

    public var items: [ClipboardHistory.Item] { history.items }

    /// - Returns: whether it was kept.
    @discardableResult
    public mutating func keep(_ text: String, choice: ClipboardChoice, at time: Double = Date.now.timeIntervalSince1970) -> Bool {
        guard choice.isOn, text.count <= Self.textLength, text.contains(where: { !$0.isWhitespace }) else { return false }
        if choice.skipsSecrets, Self.isSecret(text) { return false }
        history.keep(.text(text), at: time)
        var room = Self.allLength
        for (place, item) in history.items.filter({ !$0.pinned }).enumerated() {
            room -= item.content.preview?.count ?? 0
            if place >= Self.capacity || room < 0 { history.remove(item.content) }
        }
        return true
    }

    /// What is older than was chosen goes, and stays if it is pinned.
    public mutating func expire(_ choice: ClipboardChoice, at time: Double = Date.now.timeIntervalSince1970) {
        for item in history.items where !item.pinned && time - item.found > choice.keeping.seconds { history.remove(item.content) }
    }

    public mutating func setPinned(_ pinned: Bool, _ item: ClipboardHistory.Item) { history.setPinned(pinned, item.content) }
    public mutating func remove(_ item: ClipboardHistory.Item) { history.remove(item.content) }
    public mutating func removeUnpinned() { _ = history.removeUnpinned() }

    /// Looks like a code, a card or a password: iOS doesn't say what was copied from a password manager. A password made of plain
    /// words can't be told from any other text.
    static func isSecret(_ text: String) -> Bool {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if text.allSatisfy({ $0.isNumber || $0 == "-" || $0 == " " }) {
            let digits = text.compactMap(\.wholeNumberValue)
            return (4...8).contains(digits.count) || (13...19).contains(digits.count) && isCard(digits)
        }
        guard !text.contains(where: \.isWhitespace), text.count >= 6, !isAccount(text),
            ClipboardHistory.Item.Content.text(text).kind == .text
        else { return false }
        let (digits, letters) = (text.contains(where: \.isNumber), text.contains(where: \.isLetter))
        // "wow!!!" is only loud.
        let end = text.lastIndex { !"!?".contains($0) } ?? text.startIndex
        let signs = text[...end].contains { "!@#$%^&*?+=~|<>{}[]_".contains($0) }
        return digits && letters || signs && (digits || letters)
    }

    /// A card's last digit is made from the others (Luhn).
    private static func isCard(_ digits: [Int]) -> Bool {
        digits.reversed().enumerated().reduce(0) { sum, digit in
            let value = digit.offset % 2 == 0 ? digit.element : digit.element * 2
            return sum + (value > 9 ? value - 9 : value)
        } % 10 == 0
    }

    /// The number of a bank account (IBAN), which people do send: `RO49AAAA…`.
    private static func isAccount(_ text: String) -> Bool {
        let signs = Array(text)
        return (15...34).contains(signs.count) && signs[..<2].allSatisfy { $0.isASCII && $0.isUppercase }
            && signs[2..<4].allSatisfy(\.isNumber) && signs[4...].allSatisfy { $0.isNumber || $0.isUppercase }
    }
}

extension Clipboard: Forgetting {
    /// By when it was found: what is deleted must not stay written in the list of what to delete.
    public static func part(_ item: ClipboardHistory.Item) -> String { String(item.found) }

    public mutating func forget(_ part: String) {
        for item in history.items where Self.part(item) == part { history.remove(item.content) }
    }
}

extension Kept {
    public static var clipboard: KeptFile<Clipboard> { KeptFile("clipboard.json") }
}
