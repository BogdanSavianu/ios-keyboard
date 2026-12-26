import KeyboardCore

/// What a key of the row above the letters does, or a letter that is held.
public enum KeyTool: String, Codable, CaseIterable, Sendable {
    case calculator, clipboard, emoji, undo, redo, left, right, paste, split, close

    public var title: String {
        switch self {
        case .calculator: "Calculator"
        case .clipboard: "Clipboard history"
        case .emoji: "Emoji"
        case .undo: "Undo"
        case .redo: "Redo"
        case .left: "Cursor left"
        case .right: "Cursor right"
        case .paste: "Paste"
        case .split: "Split the keys"
        case .close: "Close the keyboard"
        }
    }

    public var symbol: String {
        switch self {
        case .calculator: "plus.forwardslash.minus"
        case .clipboard: "list.clipboard"
        case .emoji: "face.smiling"
        case .undo: "arrow.uturn.backward"
        case .redo: "arrow.uturn.forward"
        case .left: "arrow.left"
        case .right: "arrow.right"
        case .paste: "doc.on.clipboard"
        case .split: "rectangle.split.2x1"
        case .close: "keyboard.chevron.compact.down"
        }
    }

    public static let usual: [KeyTool] = [.calculator, .clipboard, .undo, .left, .right, .close]
    /// More would be too narrow to hit.
    public static let most = 8

    /// Held, it goes on.
    var repeats: Bool { [.undo, .redo, .left, .right].contains(self) }

    var key: Key { Key(.tool(rawValue), width: .fill) }

    public init?(_ key: Key) {
        guard case .tool(let name) = key.action else { return nil }
        self.init(rawValue: name)
    }
}

/// What a letter does when it is held: it comes first among what the key offers.
public enum Hotkey: Codable, Hashable, Sendable {
    case tool(KeyTool)
    /// A text of one's own, typed whole.
    case phrase(String)

    public var title: String {
        switch self {
        case .tool(let tool): tool.title
        case .phrase(let text): text
        }
    }

    /// Nothing was written for it yet.
    var isEmpty: Bool { self == .phrase("") }
    var held: Held {
        switch self {
        case .tool(let tool): .tool(tool)
        case .phrase(let text): .phrase(text)
        }
    }

    public static let keys = "qwertyuiopasdfghjklzxcvbnm".map(String.init)
    public static let phraseLength = 500
}

/// One thing a held key offers.
public enum Held: Hashable, Sendable {
    case letter(String)
    case tool(KeyTool)
    case phrase(String)

    /// For what is not a letter.
    public var symbol: String? {
        switch self {
        case .letter: nil
        case .tool(let tool): tool.symbol
        case .phrase: "text.quote"
        }
    }

    /// The letter, when it is one.
    public var letter: String? { if case .letter(let letter) = self { letter } else { nil } }
}

/// What lies where the letters were. The row of tools stays above it.
public enum ToolPanel: Hashable, Sendable {
    case calculator, clipboard
}
