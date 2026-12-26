import KeyboardCore

/// What the field wants under the thumbs, beyond what the engine knows about it.
public enum Pad: Hashable, Sendable {
    /// Digits only, or digits with the region's decimal mark.
    case digits
    case decimal(mark: String)
}

/// The keys of one moment: which layer, for which field, for which hands.
public struct KeyLayoutRequest: Hashable, Sendable {
    public var layer: KeyboardLayer
    public var kind: InputKind
    public var pad: Pad?
    public var showsGlobe: Bool
    public var isSplit: Bool
    /// The row above the letters.
    public var tools: [KeyTool]
    public var hasNumberRow: Bool
    /// The numbers small on the top letters, which give them when they are pulled down.
    public var hasNumbersOnLetters: Bool
    public var panel: ToolPanel?
    /// Before a number's fraction, on the calculator.
    public var mark: Character

    public init(
        layer: KeyboardLayer = .letters, kind: InputKind = .text, pad: Pad? = nil, showsGlobe: Bool = true,
        isSplit: Bool = false, tools: [KeyTool] = [], hasNumberRow: Bool = false, hasNumbersOnLetters: Bool = false,
        panel: ToolPanel? = nil, mark: Character = "."
    ) {
        (self.tools, self.hasNumberRow, self.hasNumbersOnLetters) = (tools, hasNumberRow, hasNumbersOnLetters)
        (self.panel, self.mark) = (panel, mark)
        self.layer = layer
        self.kind = kind
        self.pad = pad
        self.showsGlobe = showsGlobe
        self.isSplit = isSplit
    }

    public var upperRows: UpperRows {
        guard pad == nil else { return [] }
        return UpperRows(hasTools: !tools.isEmpty, hasNumbers: hasNumberRow)
    }
    /// How many lower rows there are above the four usual ones.
    public var shortRows: Int { upperRows.count }
}

/// Which rows are above the letters. With each arrangement the thumbs learn to aim another way.
public struct UpperRows: OptionSet, Hashable, Sendable {
    public let rawValue: Int
    public init(rawValue: Int) { self.rawValue = rawValue }
    public static let tools = UpperRows(rawValue: 1)
    public static let numbers = UpperRows(rawValue: 2)
    public static let all: [UpperRows] = [[], .tools, .numbers, [.tools, .numbers]]

    init(hasTools: Bool, hasNumbers: Bool) {
        self = []
        if hasTools { insert(.tools) }
        if hasNumbers { insert(.numbers) }
    }

    var count: Int { (contains(.tools) ? 1 : 0) + (contains(.numbers) ? 1 : 0) }
    /// In the name taps are learned under.
    var name: String { (contains(.tools) ? "+tools" : "") + (contains(.numbers) ? "+numbers" : "") }
}

public enum KeyLayouts {
    public static func layout(_ request: KeyLayoutRequest) -> KeyboardLayout {
        if let pad = request.pad { return self.pad(pad, showsGlobe: request.showsGlobe) }
        var above: [[RowItem]] = request.tools.isEmpty ? [] : [request.tools.map { .key($0.key) }]
        switch request.panel {
        case .calculator:
            // The place of the number row stays free, so that nothing jumps.
            if request.hasNumberRow { above.append([gap]) }
            return KeyboardLayout(rows: above + calculator(request.mark), shortRows: request.shortRows)
        case .clipboard:
            if request.hasNumberRow { above.append([gap]) }
            return KeyboardLayout(rows: above + Array(repeating: [gap], count: Metrics.rows), shortRows: request.shortRows)
        case nil: break
        }
        let digits = "1234567890"
        if request.hasNumberRow { above.append(request.isSplit ? split(digits) : centered(digits)) }
        let rows: [String] =
            switch request.layer {
            case .letters: ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
            // With the numbers in a row of their own, their place is for more signs.
            case .numbers: [request.hasNumberRow ? "[]{}#%^*+=" : digits, "-/:;()$&@\"", ".,?!'"]
            case .symbols: ["[]{}#%^*+=", "_\\|~<>€£¥•", ".,?!'"]
            }
        var keys =
            request.isSplit
            ? [split(rows[0]), split(rows[1]), splitThird(rows[2], layer: request.layer), splitBottom(request)]
            : [centered(rows[0]), centered(rows[1]), third(rows[2], layer: request.layer), bottom(request)]
        if request.layer == .letters, request.hasNumbersOnLetters, !request.hasNumberRow {
            var digits = digits.map(String.init)[...]
            keys[0] = keys[0].map { item in
                guard case .key(var key) = item else { return item }
                key.secondary = digits.popFirst()
                return .key(key)
            }
        }
        return KeyboardLayout(rows: above + keys, shortRows: request.shortRows)
    }

    /// Delete is where it is above the letters' return, and the way back to the letters where 123 is.
    private static func calculator(_ mark: Character) -> [[RowItem]] {
        var rows = Calculator.rows(mark: mark).map { $0.map { RowItem.key(Key(.character($0), width: .fill)) } }
        rows[0].append(.key(Key(.delete, width: .fill)))
        rows[3].insert(.key(Key(.layer(.letters), width: .fill)), at: 0)
        return rows
    }

    private static func key(_ character: Character, _ width: KeyWidth = .input) -> RowItem {
        let value = String(character)
        return .key(Key(.character(value), width: width, alternates: Accents.held(by: value)))
    }

    private static let gap = RowItem.spacer(.fill)

    private static func centered(_ row: String) -> [RowItem] {
        let keys = row.map { key($0) }
        return keys.count < 10 ? [gap] + keys + [gap] : keys
    }

    /// Shift, or the key to the other page of symbols.
    private static func side(_ layer: KeyboardLayer) -> KeyAction {
        switch layer {
        case .letters: .shift
        case .numbers: .layer(.symbols)
        case .symbols: .layer(.numbers)
        }
    }

    private static func third(_ row: String, layer: KeyboardLayer) -> [RowItem] {
        let width: KeyWidth = layer == .letters ? .input : .pitch(1.4)
        return [.key(Key(side(layer), width: .pitch(1.5)))] + row.map { key($0, width) }
            + [.key(Key(.delete, width: .pitch(1.5)))]
    }

    private static func first(_ request: KeyLayoutRequest) -> [RowItem] {
        let other: KeyboardLayer = request.layer == .letters ? .numbers : .letters
        let globe: [RowItem] = request.showsGlobe ? [.key(Key(.nextKeyboard))] : []
        return [.key(Key(.layer(other), width: .pitch(1.2)))] + globe + [.key(Key(.emoji))]
    }

    /// The keys a field needs beside the space bar: @ and . in an address, / and .com in a link.
    private static func fieldKeys(_ kind: InputKind) -> [String] {
        switch kind {
        case .email: ["@", "."]
        case .url: [".", "/", ".com"]
        case .twitter: ["@", "#"]
        case .webSearch: ["."]
        default: []
        }
    }

    private static func fieldKey(_ value: String) -> RowItem {
        if value == ".com" {
            return .key(Key(.character(value), width: .pitch(1.4), alternates: urlAlternates(value)))
        }
        return .key(Key(.character(value), alternates: value == "." ? [value, ".com", ".ro"] : Accents.held(by: value)))
    }

    private static func bottom(_ request: KeyLayoutRequest) -> [RowItem] {
        let space: [RowItem] = request.kind == .url ? [] : [.key(Key(.space, width: .fill))]
        let field: [RowItem] =
            request.kind == .url
            ? fieldKeys(.url).map { .key(Key(.character($0), width: .fill, alternates: urlAlternates($0))) }
            : fieldKeys(request.kind).map(fieldKey)
        return first(request) + space + field + [.key(Key(.return, width: .pitch(field.isEmpty ? 2 : 1.6)))]
    }

    private static func urlAlternates(_ value: String) -> [String] {
        [value] + (value == ".com" ? [".ro", ".net", ".org", ".eu"] : value == "/" ? ["-", "_", ":"] : ["-", "_"])
    }

    /// Half of each row under each thumb. The middle key of a row of nine or seven is on both halves, as Apple's split
    /// keyboard has it, so either thumb finds it.
    private static func halves(_ row: String) -> (Substring, Substring) {
        let half = (row.count + 1) / 2
        return (row.prefix(half), row.suffix(half))
    }

    private static func split(_ row: String) -> [RowItem] {
        let (left, right) = halves(row)
        let inset: [RowItem] = row.count < 10 ? [.spacer(.pitch(0.5))] : []
        return inset + left.map { key($0) } + [gap] + right.map { key($0) } + inset
    }

    private static func splitThird(_ row: String, layer: KeyboardLayer) -> [RowItem] {
        let (left, right) = halves(row)
        let width: KeyWidth = layer == .letters ? .input : .pitch(1.2)
        return [.key(Key(side(layer), width: .pitch(1.5)))] + left.map { key($0, width) } + [gap]
            + right.map { key($0, width) } + [.key(Key(.delete, width: .pitch(1.5)))]
    }

    private static func splitBottom(_ request: KeyLayoutRequest) -> [RowItem] {
        let field = fieldKeys(request.kind).prefix(2).map(fieldKey)
        let left = first(request)
        let span = left.compactMap(\.width.span).reduce(0, +)
        return left + [.key(Key(.space, width: .pitch(max(5.5 - span, 2)))), gap]
            + [.key(Key(.space, width: .pitch(3.7 - Double(field.count))))] + field
            + [.key(Key(.return, width: .pitch(1.8)))]
    }

    private static func pad(_ pad: Pad, showsGlobe: Bool) -> KeyboardLayout {
        let wide = KeyWidth.pitch(2.5)
        func digits(_ row: String) -> [RowItem] { row.map { .key(Key(.character(String($0)), width: wide)) } }
        let mark: RowItem =
            switch pad {
            case .digits: .key(Key(.character("-"), width: wide, alternates: ["-", "+", "(", ")", "/"]))
            case .decimal(let mark): .key(Key(.character(mark), width: wide, alternates: [mark, "-"]))
            }
        let corner: RowItem = showsGlobe ? .key(Key(.nextKeyboard, width: wide)) : .spacer(wide)
        return KeyboardLayout(rows: [
            digits("123") + [.key(Key(.delete, width: wide))],
            digits("456") + [.key(Key(.space, width: wide))],
            digits("789") + [mark],
            [corner] + digits("0") + [.key(Key(.return, width: .pitch(5)))],
        ])
    }
}
