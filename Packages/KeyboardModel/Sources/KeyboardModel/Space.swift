import KeyboardCore

/// How the phone is held, read from the room the keyboard is given and never from the device: the Duo folds while the
/// keyboard is open.
public enum Posture: String, Codable, CaseIterable, Sendable {
    case folded, foldedTurned, open, openTurned

    /// - Parameter isShort: the height class is compact, as on a phone turned sideways.
    public init(width: Double, isShort: Bool) {
        self =
            isShort ? .foldedTurned
            : width < 560 ? .folded
            : width < 740 ? .open
            : .openTurned
    }
}

/// The space around the keys and between them, each from 0, nearly none, to 1. The rows stay where they are.
public struct Spacing: Codable, Hashable, Sendable {
    public var margin = usual
    public var gaps = usual

    public static let usual = 0.75

    public init(margin: Double = usual, gaps: Double = usual) {
        self.margin = margin
        self.gaps = gaps
    }
}

/// The sizes of one posture's keys. Rows are as far apart as on Apple's keyboard, so thumbs land where they are used to.
public struct Metrics: Hashable, Sendable {
    public private(set) var barHeight: Double
    /// The height of the keys alone, without the bar above them. The same with any spacing.
    public private(set) var keysHeight: Double
    public private(set) var keyHeight: Double
    public private(set) var keyGap: Double
    public private(set) var rowGap: Double
    public private(set) var sideInset: Double
    public private(set) var topInset: Double
    public private(set) var bottomInset: Double
    public private(set) var columns = 10.0
    public private(set) var cornerRadius: Double
    public private(set) var letterSize: Double
    public private(set) var labelSize: Double

    /// Two sizes each: with the least space, and with the usual.
    private struct Sizes {
        var bar, row, edge: Double
        var side, keyGap, rowGap: (Double, Double)
        var corner, letter, label: Double
    }

    public init(_ posture: Posture, split: Bool, spacing: Spacing = Spacing()) {
        // iOS leaves a margin of its own beside our view: 7 points on the folded Duo, much more on the open one turned.
        let sizes =
            switch posture {
            case .folded:
                Sizes(bar: 44, row: 56, edge: 1.5, side: (3, 11.5), keyGap: (4.5, 6.25), rowGap: (5, 11.5), corner: 10, letter: 25, label: 16.5)
            case .foldedTurned:
                Sizes(bar: 34, row: 41.5, edge: 0.75, side: (3, 9), keyGap: (5, 7), rowGap: (4.5, 8), corner: 8.5, letter: 21, label: 15.5)
            case .open:
                Sizes(bar: 46, row: 59, edge: 1.5, side: (4, 14), keyGap: (5.5, 8), rowGap: (5, 11.5), corner: 11.5, letter: 27, label: 18)
            case .openTurned:
                Sizes(bar: 42, row: 51.5, edge: 1.5, side: (4, 9), keyGap: (5, 8), rowGap: (5, 10), corner: 10.5, letter: 25, label: 17)
            }
        func at(_ amount: Double, _ range: (Double, Double)) -> Double {
            range.0 + (range.1 - range.0) * min(max(amount, 0), 1) / Spacing.usual
        }
        barHeight = sizes.bar
        keysHeight = 2 * sizes.edge + Double(Self.rows) * sizes.row
        keyGap = at(spacing.gaps, sizes.keyGap)
        rowGap = at(spacing.gaps, sizes.rowGap)
        keyHeight = sizes.row - rowGap
        sideInset = at(spacing.margin, sizes.side)
        topInset = sizes.edge + rowGap / 2
        bottomInset = topInset
        cornerRadius = sizes.corner
        letterSize = sizes.letter
        labelSize = sizes.label
        if split { columns = posture == .openTurned ? 12.8 : 12 }
    }

    public static let rows = 4

    public var height: Double { barHeight + keysHeight }

    func grid(rowShare: Double = 0) -> GridMetrics {
        GridMetrics(
            columns: columns, sideInset: sideInset, keyGap: keyGap, rowGap: rowGap, keyHeight: keyHeight + rowShare,
            numberRowHeight: keyHeight, topInset: topInset)
    }
}
