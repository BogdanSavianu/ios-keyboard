import KeyboardCore

/// The letters a held key offers, laid out above it or beside it, and the one the finger is on.
public struct Choices: Equatable, Sendable {
    public let options: [String]
    /// One frame per option, in the keys' coordinates.
    public let frames: [Rect]
    public private(set) var selected = 0
    private let landed: Double

    /// The first option sits right above the finger, so lifting at once types it; the others go on toward the middle of
    /// the keyboard, where there is room. Nothing can be drawn above the keyboard, so without room above the key they begin
    /// beside it, where the thumb doesn't hide them.
    /// - Parameter room: how far above the keys can be drawn.
    init(_ options: [String], over key: Rect, width board: Double, room: Double, landedAt x: Double) {
        self.options = options
        let width = min(max(key.width * 0.92, 36), board / Double(options.count))
        let height = min(key.height, 46.0)
        let goesRight = key.midX < board / 2
        let fits = key.y - height - 6 >= -room
        let aside = fits ? 0 : key.width / 2 + width / 2 + 8
        var x0 = goesRight ? key.midX - width / 2 + aside : key.midX + width / 2 - aside - width * Double(options.count)
        x0 = min(max(x0, 0), board - width * Double(options.count))
        frames = options.indices.map { place in
            let column = goesRight ? place : options.count - 1 - place
            return Rect(x: x0 + Double(column) * width, y: fits ? key.y - height - 6 : key.y, width: width, height: height)
        }
        landed = x
    }

    /// The selection follows how far the finger moved, not where it is: it landed beside the first option's middle, and
    /// holding still must not change anything.
    mutating func move(to x: Double) {
        let at = frames[0].midX + (x - landed)
        selected = frames.indices.min { abs(frames[$0].midX - at) < abs(frames[$1].midX - at) } ?? 0
    }
}
