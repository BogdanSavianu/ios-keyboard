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

    public init(
        layer: KeyboardLayer = .letters, kind: InputKind = .text, pad: Pad? = nil, showsGlobe: Bool = true,
        isSplit: Bool = false
    ) {
        self.layer = layer
        self.kind = kind
        self.pad = pad
        self.showsGlobe = showsGlobe
        self.isSplit = isSplit
    }
}

public enum KeyLayouts {
    public static func layout(_ request: KeyLayoutRequest) -> KeyboardLayout {
        if let pad = request.pad { return self.pad(pad, showsGlobe: request.showsGlobe) }
        let rows: [String] =
            switch request.layer {
            case .letters: ["qwertyuiop", "asdfghjkl", "zxcvbnm"]
            case .numbers: ["1234567890", "-/:;()$&@\"", ".,?!'"]
            case .symbols: ["[]{}#%^*+=", "_\\|~<>€£¥•", ".,?!'"]
            }
        return KeyboardLayout(
            rows: request.isSplit
                ? [
                    split(rows[0]), split(rows[1]), splitThird(rows[2], layer: request.layer),
                    splitBottom(request),
                ]
                : [centered(rows[0]), centered(rows[1]), third(rows[2], layer: request.layer), bottom(request)])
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
        return [.key(Key(side(layer), width: .pitch(1.3))), gap] + row.map { key($0, width) }
            + [gap, .key(Key(.delete, width: .pitch(1.3)))]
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
        let inset: [RowItem] = row.count < 10 ? [.spacer(.pitch(0.35))] : []
        return inset + left.map { key($0) } + [gap] + right.map { key($0) } + inset
    }

    private static func splitThird(_ row: String, layer: KeyboardLayer) -> [RowItem] {
        let (left, right) = halves(row)
        let width: KeyWidth = layer == .letters ? .input : .pitch(1.2)
        return [.key(Key(side(layer), width: .pitch(1.3)))] + left.map { key($0, width) } + [gap]
            + right.map { key($0, width) } + [.key(Key(.delete, width: .pitch(1.3)))]
    }

    private static func splitBottom(_ request: KeyLayoutRequest) -> [RowItem] {
        let field = fieldKeys(request.kind).prefix(2).map(fieldKey)
        let left = first(request)
        let span = left.compactMap(\.width.span).reduce(0, +)
        return left + [.key(Key(.space, width: .pitch(max(5.4 - span, 2)))), gap]
            + [.key(Key(.space, width: .pitch(3.6 - Double(field.count))))] + field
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
