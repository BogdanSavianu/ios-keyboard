import KeyboardCore

/// What a held key offers, laid out above it or beside it, and the one the finger is on.
public struct Choices: Equatable, Sendable {
    public let options: [Held]
    /// One frame per option, in the keys' coordinates.
    public let frames: [Rect]
    public private(set) var selected = 0
    private let landed: Double

    /// The first option sits right above the finger, so lifting at once types it; the others go on toward the middle of
    /// the keyboard, where there is room. Nothing can be drawn above the keyboard, so without room above the key they begin
    /// beside it, where the thumb doesn't hide them.
    /// - Parameter room: how far above the keys can be drawn.
    init(_ options: [Held], over key: Rect, width board: Double, room: Double, landedAt x: Double) {
        self.options = options
        let usual = max(key.width * 0.92, 36)
        var widths = options.map { option in
            // About how wide the words are: the view shortens what is longer.
            if case .phrase(let text) = option { min(max(Double(text.count) * 8.5 + 20, usual), 150) } else { usual }
        }
        let whole = widths.reduce(0, +)
        if whole > board { widths = widths.map { $0 * board / whole } }
        let (total, first) = (min(whole, board), widths[0])
        let height = min(key.height, 46.0)
        let goesRight = key.midX < board / 2
        let fits = key.y - height - 6 >= -room
        let aside = fits ? 0 : key.width / 2 + first / 2 + 8
        var x0 = goesRight ? key.midX - first / 2 + aside : key.midX + first / 2 - aside - total
        x0 = min(max(x0, 0), board - total)
        var frames: [Rect] = []
        for (place, width) in widths.enumerated() {
            let before = widths.prefix(place).reduce(0, +)
            frames.append(
                Rect(
                    x: goesRight ? x0 + before : x0 + total - before - width, y: fits ? key.y - height - 6 : key.y, width: width,
                    height: height))
        }
        self.frames = frames
        landed = x
    }

    /// The selection follows how far the finger moved, not where it is: it landed beside the first option's middle, and
    /// holding still must not change anything.
    mutating func move(to x: Double) {
        let at = frames[0].midX + (x - landed)
        selected = frames.indices.min { abs(frames[$0].midX - at) < abs(frames[$1].midX - at) } ?? 0
    }

    /// The one that is picked.
    public var picked: Held { options[selected] }
}
