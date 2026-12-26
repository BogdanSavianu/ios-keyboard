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

    /// What iOS gives a keyboard on the Duo.
    public var usualWidth: Double {
        switch self {
        case .folded: 452
        case .foldedTurned: 528
        case .open: 669
        case .openTurned: 801
        }
    }
}

/// The space around the keys and between them, from 0, nearly none. The rows stay where they are.
public struct Spacing: Codable, Hashable, Sendable {
    public var margin: Double
    public var gaps: Double

    public static let margins = 0.0...2.0
    public static let allGaps = 0.0...1.0
    public static let usualMargin = 1.0
    public static let usualGaps = 0.75

    public init(margin: Double = usualMargin, gaps: Double = usualGaps) {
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
    /// How wide a letter's key is, once the keyboard's width is known.
    public private(set) var letterWidth: Double
    public private(set) var cornerRadius: Double
    public private(set) var letterSize: Double
    public private(set) var labelSize: Double

    /// Two sizes each: with the least space, and with the usual.
    private struct Sizes {
        var bar, row, edge: Double
        var side, keyGap, rowGap: (Double, Double)
        var corner, letter, label: Double
    }

    /// How large the print is on a key of this height, beside that of the others.
    public func share(_ height: Double) -> Double { min(height / keyHeight, 1) }

    /// How high the keys of a lower row are: the tools and the numbers.
    public private(set) var shortHeight: Double
    /// How much the lower rows take above the four usual ones.
    public private(set) var shortRowsHeight: Double

    /// How far apart the middles of two letters are at least, in the halves of a split keyboard. On the folded Duo it is 43.
    static let leastPitch = 44.0

    /// - Parameter compact: how close together the letters of a split keyboard are, from 0, as wide as there is room for, to 1.
    /// - Parameter width: on a narrow phone, the widest margin leaves room for the keys.
    /// - Parameter shortRows: how many lower rows there are above the usual ones.
    public init(
        _ posture: Posture, split: Bool, compact: Double = 0, spacing: Spacing = Spacing(), width: Double = .infinity, shortRows: Int = 0
    ) {
        // iOS leaves a margin of its own beside our view: 7 points on the folded Duo, much more on the open one turned.
        let sizes =
            switch posture {
            case .folded:
                Sizes(bar: 44, row: 56, edge: 1.5, side: (3, 14.3), keyGap: (4.5, 6.25), rowGap: (5, 11.5), corner: 10, letter: 25, label: 16.5)
            case .foldedTurned:
                Sizes(bar: 34, row: 41.5, edge: 0.75, side: (3, 11), keyGap: (5, 7), rowGap: (4.5, 8), corner: 8.5, letter: 21, label: 15.5)
            case .open:
                Sizes(bar: 46, row: 59, edge: 1.5, side: (4, 17.3), keyGap: (5.5, 8), rowGap: (5, 11.5), corner: 11.5, letter: 27, label: 18)
            case .openTurned:
                Sizes(bar: 42, row: 51.5, edge: 1.5, side: (4, 10.7), keyGap: (5, 8), rowGap: (5, 10), corner: 10.5, letter: 25, label: 17)
            }
        func at(_ amount: Double, in range: ClosedRange<Double>, usual: Double, _ size: (Double, Double)) -> Double {
            size.0 + (size.1 - size.0) * min(max(amount, range.lowerBound), range.upperBound) / usual
        }
        func gap(_ size: (Double, Double)) -> Double {
            at(spacing.gaps, in: Spacing.allGaps, usual: Spacing.usualGaps, size)
        }
        barHeight = sizes.bar
        shortRowsHeight = Double(shortRows) * (sizes.row * 0.8).rounded()
        keysHeight = 2 * sizes.edge + Double(Self.rows) * sizes.row + shortRowsHeight
        keyGap = gap(sizes.keyGap)
        rowGap = gap(sizes.rowGap)
        keyHeight = sizes.row - rowGap
        shortHeight = (sizes.row * 0.8).rounded() - rowGap
        sideInset = min(at(spacing.margin, in: Spacing.margins, usual: Spacing.usualMargin, sizes.side), width * 0.06)
        topInset = sizes.edge + rowGap / 2
        bottomInset = topInset
        cornerRadius = sizes.corner
        letterSize = sizes.letter
        labelSize = sizes.label
        let available = width - 2 * sideInset + keyGap
        if split {
            columns = posture == .openTurned ? 12.8 : 12
            // More of them between the edges makes each narrower, and the halves draw back from the middle.
            if width < .infinity { columns += max(available / Self.leastPitch - columns, 0) * min(max(compact, 0), 1) }
        }
        letterWidth = available / columns - keyGap
    }

    public static let rows = 4

    public var height: Double { barHeight + keysHeight }

    func grid(rowShare: Double = 0) -> GridMetrics {
        GridMetrics(
            columns: columns, sideInset: sideInset, keyGap: keyGap, rowGap: rowGap, keyHeight: keyHeight + rowShare,
            numberRowHeight: shortHeight, topInset: topInset)
    }
}
